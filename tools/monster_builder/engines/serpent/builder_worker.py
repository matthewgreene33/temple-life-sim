"""Isolated Serpent SDF worker. Avoids the older engines' top-level module names.

All options and random looks come from the approved SDF catalog. The worker uses
only local files/stdin; previews and sheets use the same geometry and paint.
"""
import argparse
import json
import os
from pathlib import Path
import sys
from concurrent.futures import ProcessPoolExecutor
from concurrent.futures.process import BrokenProcessPool
import multiprocessing
import traceback

# Do not let BLAS workers multiply each frame-render process.
for name in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS', 'MKL_NUM_THREADS'):
    os.environ[name] = '1'

import numpy as np
import serpent_catalog as S
import serpent_randomizer as R
import serpent_random_quality as Q

FACINGS = ('down', 'left', 'right', 'up', 'battle')

def options():
    def choices(ids, names=None):
        return [{'id': k, 'label': (names or {}).get(k, str(k).replace('_', ' ').title())} for k in ids]
    def part(key, label, ids, names=None):
        return {'key': key, 'label': label, 'options': choices(ids, names)}
    # Retired effects remain in the authors' source but not in the active catalog.
    mats = Q.random_aspects(S.ASPECTS, S.MATERIALS)
    same = ('inherit', *mats)
    return {
        'parts': [
            part('head', 'Head', S.HEADS, S.SH.NAMES),
            part('neck', 'Neck', S.NECKS, {'hooded':'Cobra hood', 'plain':'Plain neck'}),
            part('eye_style', 'Eyes', S.STYLES, S.U.NAMES),
            part('horns', 'Horns', ('none', 'horn', 'horns'), {'horn':'One horn','horns':'Two horns'}),
            part('spines', 'Spines', ('none', 'spines')),
            part('body_accessory', 'Body silhouette', S.BA.TYPES, S.BA.NAMES),
            part('tail_tip', 'Tail tip', S.TT.TYPES, S.TT.NAMES),
            *[part(k, k.title(), ('none', *v)) for k,v in S.PATTERNS.items()],
        ],
        'materials': [
            part('material', 'Body and head', mats),
            part('body_accessory_material', 'Body accessory', same),
            part('tail_material', 'Tail tip', same),
            *[part('mat_'+k,k.title(),same) for k in S.PATTERNS],
        ],
        'multi': [part('marks','Other materials on it',tuple(m for m in mats if m!='neutral'))],
        'whole': choices(mats),
        'defaults': dict(head='blunt',neck='plain',eye_style='slit',material='natural',horns='none',
                         spines='none',body_accessory='none',tail_tip='none',belly='belly_plates',
                         stripes='none',spots='none',body_accessory_material='inherit',tail_material='inherit',
                         mat_belly='inherit',mat_stripes='inherit',mat_spots='inherit',marks=[]),
        'anims': list(S.ANIMS),
        'randomizer': 'serpent_sdf',
        'hood_probability': R.HOODED_NECK_CHANCE,
    }

def to_look(spec):
    # Older saved Builder snakes had different layer names/counts. Accept their
    # compatible values; a missing neck uses the historic cobra hood default.
    default = options()['defaults']
    s = dict(default, **spec)
    if 'neck' not in spec:
        s['neck'] = 'hooded' if s['head']=='cobra' else 'plain'
    if s['head'] not in S.HEADS: s['head'] = default['head']
    if s['neck'] not in S.NECKS: s['neck'] = 'plain'
    if s['eye_style'] not in S.STYLES: s['eye_style'] = 'slit'
    # Preserve older manually authored retired materials only if explicitly loaded.
    def material(m, fallback):
        return m if m in S.ASPECTS else fallback
    body = material(s.get('mat_body') if s.get('per_part') and s.get('mat_body') else s.get('material'), 'natural')
    def override(key):
        v = s.get(key)
        return material(v,'inherit') if s.get('per_part') else 'inherit'
    pts = [s['horns']] if s['horns'] in ('horn','horns') else []
    if s['spines']=='spines': pts.append('spines')
    pats = {}
    for k,v in S.PATTERNS.items():
        if s.get(k) in v:
            m = override('mat_'+k)
            pats[k]=[s[k],body if m=='inherit' else m]
    look = dict(head=s['head'],neck=s['neck'],eye_style=s['eye_style'],material=body,
                marks=[m for m in s.get('marks',[]) if m in S.ASPECTS and m not in ('neutral',body)],
                parts=pts,patterns=pats,mouth=True,body_accessory=s['body_accessory'] if s['body_accessory'] in S.BA.TYPES else 'none',
                tail_tip=s['tail_tip'] if s['tail_tip'] in S.TT.TYPES else 'none',
                body_accessory_material=override('body_accessory_material'),tail_material=override('tail_material'))
    # Prevent actual occupied-slot collisions in manual builder compositions too.
    return Q.cohere(look)[0]

def random_spec(seed):
    l=R.generate(seed,1)[0]['look']
    s=dict(options()['defaults'], **{k:l[k] for k in ('head','neck','eye_style','material','marks','tail_tip','tail_material','body_accessory','body_accessory_material')})
    s['per_part']=True
    s['horns']=next((k for k in l['parts'] if k in ('horn','horns')),'none')
    s['spines']='spines' if 'spines' in l['parts'] else 'none'
    for k in S.PATTERNS:
        s[k],s['mat_'+k]=l['patterns'].get(k,('none','inherit'))
    assert to_look(s)==l
    return s

# chimera_parts lives with the Builder, two folders up (app/ in the packaged build).
sys.path.append(str(Path(__file__).resolve().parents[2]))
from chimera_parts import serpent_filter


ROOM = 96


def layer_job(job):
    """The chosen parts of one frame, with their depth and where every part is, for chimeras."""
    look, j, path = job
    S.F.PITCH = j['pitch'] or 24
    saved = S.F.SCALE, S.PIVOT, S.F.capture, S.CANVAS
    m = ROOM if j['facing'].startswith('@') else 0     # as animals.room, in the Builder's process
    S.F.SCALE = saved[0] * j['zoom']
    S.PIVOT = tuple(int(round(v)) + m for v in (j['pivot'] or saved[1]))
    S.CANVAS = (saved[3][0] + 2 * m, saved[3][1] + 2 * m)
    if j['facing'].startswith('@'):          # the Builder's free camera: the facing is its yaw
        S.FACINGS[j['facing']] = float(j['facing'][1:])
    info = {'_cam': (S.FACINGS[j['facing']], S.F.PITCH, saved[0])}

    def capture(m, yaw):
        prims, found = serpent_filter(m['owners'], m['pr'], j['keep'], j['drop'])
        info.update(found)
        return saved[2](dict(m, pr=prims), yaw)
    S.F.capture = capture
    try:
        spec, plan = S.from_game_look(look, j['anim'], j['i'], j['facing'])
        im, _, _, cap = S.render(spec, plan_override=plan)
        d = np.where(np.isfinite(cap['depth']), (cap['depth'] - 400.) * S.F.SCALE, np.inf)
        np.savez(path, rgba=np.asarray(im), d=d, pivot=np.array(S.PIVOT), info=json.dumps(info))
    finally:
        S.F.SCALE, S.PIVOT, S.F.capture, S.CANVAS = saved


def frame_job(job):
    look, anim, facing, i, out, mode = job
    S.F.PITCH=18 if mode=='depth' else 24
    spec,plan=S.from_game_look(look,anim,i,facing)
    im,em,model,cap=S.render(spec,plan_override=plan)
    bbox=im.getbbox()
    if not bbox or bbox[0]<=0 or bbox[1]<=0 or bbox[2]>=S.CANVAS[0] or bbox[3]>=S.CANVAS[1]:
        raise ValueError(f'Clipped or empty Serpent frame: {anim} {facing} {i} {bbox}')
    path=Path(out)/f'{anim}_{facing}_{i:02d}.png'
    im.save(path)
    if mode=='depth':
        np.save(path.with_suffix('.npy'),np.where(np.isfinite(cap['depth']), (cap['depth']-400.)*S.F.SCALE, np.inf))
    return str(path)

_POOL = None
MOST = 4


def side_by_side(fn, jobs, workers):
    """Runs the jobs in processes that stay running: starting them, and the graphics card in
    each, for every picture took longer than drawing it."""
    global _POOL
    workers = min(workers, MOST)
    if len(jobs) < 2 or workers < 2:
        for job in jobs: fn(job)
        return
    try:
        if _POOL is None:
            _POOL = ProcessPoolExecutor(max_workers=workers, mp_context=multiprocessing.get_context('spawn'))
        list(_POOL.map(fn, jobs))
    except BrokenProcessPool:
        _POOL = None
        for job in jobs: fn(job)

def run(mode, req, out, workers):
    """One job; returns what it has to say (options and random; the rest write files into out)."""
    if mode=='options': return json.dumps(options())
    if mode=='random': return json.dumps(random_spec(int(req['seed'])))
    out.mkdir(parents=True,exist_ok=True)
    look=to_look(req['spec'])
    if mode=='layers':
        jobs=[(look,j,out/f'{n}.npz') for n,j in enumerate(req['jobs'])]
        side_by_side(layer_job, jobs, workers)
        return ''
    if mode=='previews':
        side_by_side(frame_job, [(look,'idle',f,0,out,'sheet') for f in req['facings']], workers); return ''
    if mode=='preview':
        frame_job((look,'idle',req['facing'],0,out,'sheet')); return ''
    # 'all' is a sheet and its battle depth frames in one pool (written to out/ and out/depth/),
    # so a send starts the worker processes once and keeps every core busy to the end.
    jobs=[]
    if mode in ('sheet','all'):
        jobs+=[(look,a,f,i,out,'sheet') for a,(n,_) in S.ANIMS.items() for f in FACINGS for i in range(n)]
    if mode in ('depth','all'):
        d=out/'depth' if mode=='all' else out; d.mkdir(exist_ok=True)
        jobs+=[(look,a,'battle',i,d,'depth') for a,(n,_) in S.ANIMS.items() for i in range(n)]
    with ProcessPoolExecutor(max_workers=workers, mp_context=multiprocessing.get_context('spawn')) as pool:
        for path in pool.map(frame_job,jobs): print(path,flush=True)
    return ''

def serve(workers):
    """Jobs as JSON lines on stdin, until it closes: the Builder keeps one of these running, so
    Python and the graphics card are set up once and not for every picture."""
    for line in sys.stdin:
        try:
            j=json.loads(line)
            reply={'out':run(j['mode'],j['request'],j['out'] and Path(j['out']),workers)}
        except Exception as e:
            traceback.print_exc()
            reply={'error':f'{type(e).__name__}: {e}'}
        print('\x1ereply '+json.dumps(reply),flush=True)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('mode',choices=('options','random','preview','sheet','depth','all','layers','serve'))
    parser.add_argument('--out',type=Path)
    parser.add_argument('--workers',type=int,default=os.cpu_count() or 1)
    args=parser.parse_args()
    if args.mode=='serve': serve(args.workers);return
    req=json.load(sys.stdin)
    said=run(args.mode,req,args.out,args.workers)
    if said: print(said)

if __name__=='__main__':
    main()
