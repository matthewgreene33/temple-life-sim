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

HEAD_PARTS = {'head', 'jaw', 'eye', 'horn', 'horns', 'fang', 'tongue', 'mouth_inside'}


def with_limbs(look, spec):
    """Chimera limbs: the Mantis's scythe arms on the Serpent (chimera_rig sockets)."""
    if spec.get('arms') == 'mantis_scythes':
        look = dict(look, chimera_attachments=[{'socket': s, 'donor': 'mantis_classic_scythe', 'material': 'inherit', 'scale': 1.0}
                                               for s in ('arms_left', 'arms_right')])
    return look


def layer_job(job):
    """One whole / head-only / body-only frame with its depth, for chimeras."""
    look, j, path = job
    S.F.PITCH = j['pitch'] or 24
    saved = S.F.SCALE, S.PIVOT, S.F.capture
    S.F.SCALE = saved[0] * j['zoom']
    S.PIVOT = tuple(int(round(v)) for v in (j['pivot'] or saved[1]))

    def capture(m, yaw):
        if j['cut'] != 'whole':                       # move the unwanted half far below the canvas
            prims = []
            for p, owner in zip(m['pr'], m['owners']):
                if (owner in HEAD_PARTS) != (j['cut'] == 'head'):
                    p = dict(p)
                    for key in ('a',) + (('c',) if p.get('kind') == 0 else ('b',)):
                        if key in p:
                            p[key] = np.asarray(p[key], float) + (0.0, -5000.0, 0.0)
                prims.append(p)
            m = dict(m, pr=prims)
        return saved[2](m, yaw)
    S.F.capture = capture
    try:
        spec, plan = S.from_game_look(look, j['anim'], j['i'], j['facing'])
        im, _, _, cap = S.render(spec, plan_override=plan)
        d = np.where(np.isfinite(cap['depth']), (cap['depth'] - 400.) * S.F.SCALE, np.inf)
        np.savez(path, rgba=np.asarray(im), d=d, pivot=np.array(S.PIVOT))
    finally:
        S.F.SCALE, S.PIVOT, S.F.capture = saved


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

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('mode',choices=('options','random','preview','sheet','depth','all','layers'))
    parser.add_argument('--out',type=Path)
    parser.add_argument('--workers',type=int,default=os.cpu_count() or 1)
    args=parser.parse_args()
    req=json.load(sys.stdin)
    if args.mode=='options': print(json.dumps(options()));return
    if args.mode=='random': print(json.dumps(random_spec(int(req['seed']))));return
    args.out.mkdir(parents=True,exist_ok=True)
    look=with_limbs(to_look(req['spec']),req['spec'])
    if args.mode=='layers':
        jobs=[(look,j,args.out/f'{n}.npz') for n,j in enumerate(req['jobs'])]
        if len(jobs)<4 or args.workers<2:
            for job in jobs: layer_job(job)
        else:
            with ProcessPoolExecutor(max_workers=args.workers) as pool: list(pool.map(layer_job,jobs))
        return
    if args.mode=='preview':
        frame_job((look,'idle',req['facing'],0,args.out,'sheet')); return
    # 'all' is a sheet and its battle depth frames in one pool (written to out/ and out/depth/),
    # so a send starts the worker processes once and keeps every core busy to the end.
    jobs=[]
    if args.mode in ('sheet','all'):
        jobs+=[(look,a,f,i,args.out,'sheet') for a,(n,_) in S.ANIMS.items() for f in FACINGS for i in range(n)]
    if args.mode in ('depth','all'):
        d=args.out/'depth' if args.mode=='all' else args.out; d.mkdir(exist_ok=True)
        jobs+=[(look,a,'battle',i,d,'depth') for a,(n,_) in S.ANIMS.items() for i in range(n)]
    with ProcessPoolExecutor(max_workers=args.workers) as pool:
        for path in pool.map(frame_job,jobs): print(path,flush=True)

if __name__=='__main__':
    main()
