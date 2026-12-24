"""SDF-derived damage layers for the tortoise-bodied, mantis-headed chimera.

No hand drawn masks, no changes to the normal sheet. Each pose is rendered once
intact, once with removable geometry excluded, and each removable limb as its
own depth-bearing SDF. The per-pixel depth order is baked into sparse RGBA layers.
The game's compositor skips layers for severed anatomical IDs, revealing actual
underlying geometry rather than punching a hole through the creature.

Usage: python render_injury_atlas.py path/to/monster/folder [--workers 4]
"""
import argparse
import contextlib
import copy
import json
import os
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

import animals as AN
import chimera as CH

LEG_OWNERS = ('fl_leg', 'fr_leg', 'hl_leg', 'hr_leg')
KEYS = ('body', 'leg1', 'leg2', 'leg3', 'leg4', 'tail1', 'eye1', 'eye2')
REMOVABLE = LEG_OWNERS + ('tail',)


def group(owner):
    for i, prefix in enumerate(REMOVABLE, 1):
        if owner == prefix or owner.startswith(prefix + '_'):
            return i
    return 0


FAR = np.array([0., -5000., 0.])
HEAD_OWNERS = ('head', 'eyes', 'jaw', 'beak')


def head_size(m):
    return float(m['chimera'].get('head_size') or 2.2)


def place(yaw, anchor, donor_point, k, scale=1.4, piv=(120, 138)):
    """Pivot for the donor render, and the depth map transform, so donor_point lands on anchor at size k."""
    import sdf3d as S
    cam = S.Camera(240, 192, piv, yaw=yaw, pitch=24, scale=scale, ss=1)
    r, u, f = cam.right, cam.up, cam.fwd
    a, q = np.asarray(anchor, float), np.asarray(donor_point, float)
    px = piv[0] + scale * (a @ r) - k * scale * (q @ r)
    py = piv[1] - scale * (a @ u) + k * scale * (q @ u)
    da, dq = a @ f, q @ f
    return (px, py), (lambda d: 400 + da + k * (d - 400 - dq))


@contextlib.contextmanager
def mantis_scale(scale):
    import mantis.engine as ME
    import mantis_material_gallery as MG
    old = (ME.SCALE, MG.SCALE)
    ME.SCALE = MG.SCALE = scale
    try:
        yield
    finally:
        ME.SCALE, MG.SCALE = old


def filtered(model, keep, accessories=True):
    out = dict(model)
    out['prims'] = copy.deepcopy(model['prims'])
    for p, owner in zip(out['prims'], model['owner']):
        if not keep(owner):
            for key in ('a', 'b', 'o'):
                if key in p:
                    p[key] = np.asarray(p[key], float) + FAR
    if not accessories:
        out['shell_center_accessory'] = None
        out['minor_shell_accessory'] = None
    return out


def tortilla(T, model, yaw, shell=True):
    r = T.P.render(model, yaw, shell=shell)
    d = np.where(r['alpha'] > 0, r['cap']['depth'], np.inf)
    ids = np.zeros(d.shape, np.uint8)
    for name in np.unique(r['owner']):
        ids[r['owner'] == name] = group(str(name))
    return r['rgba'], d, ids


def mantis_head(m, M, yaw, facing, model, k, no_eyes=False):
    anchor = np.asarray(model['frames']['head'].c, float)
    q = np.asarray(M.A._frames('idle', 0)[0], float)
    piv, depth_of = place(yaw, anchor, q, k)
    s = dict(CH._spec(m, 'mantis'))
    s['remove'] = ['body','arm'] + (['eyes'] if no_eyes else [])
    with mantis_scale(1.4*k):
        spec = M.spec_of(s, 'idle', 0, yaw)
        f = M.G.render(spec, pivot=piv, anatomical_eyes=True)
    ids = np.zeros(f.depth.shape, np.uint8)
    for n in ('eye1', 'eye2'):
        ids[f.owner == f.names.index(n)] = KEYS.index(n)
    return M.G.rgba(f), depth_of(np.where(f.alpha > 0, f.depth, np.inf)), ids


def merge(a, b):
    ra, da, ia = a
    rb, db, ib = b
    take = (db < da) & (rb[...,3] > 0)
    return np.where(take[...,None], rb, ra), np.where(take, db, da), np.where(take, ib, ia)


def render_pose(task):
    m, row, col, facing, anim = task
    T, M = AN.animals()['tortoise'], AN.animals()['mantis']
    k = head_size(m)
    model = T.model(CH._spec(m, 'tortoise'))
    if anim == 'move':
        model = T.W.model_at(model, col/8, T.W.fit_gait(model['spec']))
    yaw = T.yaw[facing]
    no_head = lambda o: o not in HEAD_OWNERS
    full = tortilla(T, filtered(model, no_head), yaw)
    donor = mantis_head(m, M, yaw, facing, model, k)
    intact = merge(full, donor)
    body = tortilla(T, filtered(model, lambda o: no_head(o) and group(o)==0), yaw)
    head = mantis_head(m, M, yaw, facing, model, k, True)
    body = merge(body, head)
    # A removable part with its true geometry and depth. Shell absent here;
    # normal shell/body/other limbs will occlude the isolated part in the stack.
    surfaces = [(body[0], body[1])]
    for i in range(1, 6):
        rgba, d, ids = tortilla(T, filtered(model, lambda o: group(o)==i, False), yaw, False)
        hit = (ids==i) & (rgba[...,3]>0)
        rgba = np.where(hit[...,None], rgba, 0)
        surfaces.append((rgba, np.where(hit,d,np.inf)))
    for i in (6,7):
        hit = (donor[2]==i) & (donor[0][...,3]>0)
        surfaces.append((np.where(hit[...,None],donor[0],0),np.where(hit,donor[1],np.inf)))
    # Preserve every intact pixel exactly until its own owner is removed.
    # Independent SDF surfaces below that pixel supply the revealed geometry.
    colours = np.stack([a for a,_ in surfaces])
    depths = np.stack([d for _,d in surfaces])
    rank = np.argsort(depths, axis=0)[::-1]
    layers = {}
    for r, ids in enumerate(rank):
        for i,key in enumerate(KEYS):
            visible = (ids==i) & np.isfinite(depths[i]) & (colours[i,...,3]>0)
            if np.any(visible):
                layers[(r,key)] = np.where(visible[...,None],colours[i],0)
    for i,key in enumerate(KEYS):
        visible = (intact[2]==i)&(intact[0][...,3]>0)
        if np.any(visible):
            layers[(len(KEYS),key)] = np.where(visible[...,None], intact[0], 0)
    return row,col,layers


def generate(folder, workers):
    folder = Path(folder)
    m = json.loads((folder/'monster.json').read_text())['builder']
    if CH._cfg(m)[:2] != ('tortoise','mantis') or not m.get('chimera'):
        raise ValueError('This first damage adaptor supports tortoise/mantis chimeras only')
    info = json.loads((folder/'sheet.json').read_text())
    w,h = info['cell']; cols = info['cols']; rows = info['rows']
    tasks = [(m,r,c,v['facing'],v['anim']) for r,v in enumerate(rows) for c in range(v['frames'])]
    out = folder/'injuries'
    out.mkdir(exist_ok=True)
    atlases = {}
    with ProcessPoolExecutor(max_workers=workers) as pool:
        for n,(row,col,layers) in enumerate(pool.map(render_pose,tasks),1):
            for k,a in layers.items():
                if k not in atlases:
                    atlases[k] = np.zeros((h*len(rows),w*cols,4),np.uint8)
                atlases[k][row*h:(row+1)*h,col*w:(col+1)*w] = a
            print(f'Pose {n}/{len(tasks)}',flush=True)
    manifest = []
    zones = {}
    for (rank,key),atlas in sorted(atlases.items()):
        if rank == len(KEYS) and key != 'body':
            for row, v in enumerate(rows):
                for col in range(v['frames']):
                    mask = Image.fromarray(atlas[row*h:(row+1)*h,col*w:(col+1)*w])
                    rect = mask.getbbox()
                    if rect:
                        zones.setdefault(f'{row}:{col}',{})[key] = list(rect)
        img = Image.fromarray(atlas)
        box = img.getbbox()
        if not box:
            continue
        file = f'{rank}_{key}.png'
        img.crop(box).save(out/file)
        manifest.append({'part':key,'file':file,'offset':list(box[:2])})
    (out/'layers.json').write_text(json.dumps({'size':[w*cols,h*len(rows)],'parts':list(KEYS[1:]),'layers':manifest,'zones':zones},indent=2)+'\n')
    print(f'{len(manifest)} sparse anatomical layers from {len(tasks)} SDF poses',flush=True)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('folder')
    p.add_argument('--workers',type=int,default=min(6,os.cpu_count() or 1))
    a=p.parse_args()
    generate(a.folder,a.workers)
