"""Severed-limb layers for Great Cats, Great Apes, Mantises and Tortoises, from their own SDF
models (no painted masks; the normal art is untouched).

Every pose is rendered once without any removable limb, and once per limb on its own. Sorted by
depth per pixel, those make a stack the game redraws without the severed ones
(scripts/custom_monsters.gd), so what was behind a lost limb really shows. The flat / diorama
sheet goes to injuries/layers.json, the battle view's depth frames to injuries/battle3d.json.

    python render_injuries.py                        # every bundled monster that can have them
    python render_injuries.py path/to/monsters/<id>  [--workers 4]

Limb keys are the game's (beast.gd parts, counted per kind): leg1, arm2, tail1. The serpent's
tail is not covered; the tortoise-mantis chimera keeps render_injury_atlas.py.
"""
import argparse
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

for _k in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS', 'MKL_NUM_THREADS'):
    os.environ.setdefault(_k, '1')

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import animals as AN
from add_battle_depth import PITCH

BUNDLED = HERE / '..' / '..' / 'assets' / 'generated' / 'monsters'
KINDS = ('cat', 'ape', 'mantis', 'tortoise')

# Which limbs each body has, in the order the layers are numbered. The game counts a beast's parts
# per kind, so "leg1" is the first leg it was given, "leg3" the third.
KEYS = {
    'cat': ('leg1', 'leg2', 'leg3', 'leg4', 'tail1'),
    'ape': ('arm1', 'arm2', 'leg1', 'leg2'),
    'mantis': ('arm1', 'arm2', 'leg1', 'leg2'),
    'tortoise': ('leg1', 'leg2', 'leg3', 'leg4', 'tail1'),
}


# ------------------------------------------------------------------ cat and ape
_limb_filter = None      # None: draw everything; else a predicate on a primitive's limb tag
_hooked = set()


def _tag(module, name, tag_of):
    """Wraps an anatomy builder so the primitives it adds are marked as one limb."""
    real = getattr(module, name)

    def wrapped(S, st, *args, **kwargs):
        start = len(S.prims)
        out = real(S, st, *args, **kwargs)
        for p in S.prims[start:]:
            p['limb'] = tag_of(*args)
        return out
    setattr(module, name, wrapped)


def _hook_creature(kind, paint):
    """Tags limbs as the body is built, and moves filtered ones out of the picture."""
    if kind in _hooked:
        return
    _hooked.add(kind)
    anatomy = sys.modules[paint.__name__.rsplit('.', 1)[0] + '.anatomy']
    if kind == 'cat':
        # leg(S, st, side, B, front): the two front legs are leg1/leg2, the hind ones leg3/leg4
        _tag(anatomy, 'leg', lambda i, B, front: 'leg%d' % (i + 1 if front else i + 3))
        _tag(anatomy, 'tail', lambda *a: 'tail1')
    else:
        _tag(anatomy, 'arm', lambda i, *a: 'arm%d' % (i + 1))
        _tag(anatomy, 'leg', lambda i, *a: 'leg%d' % (i + 1))
    builder = 'model_of' if hasattr(paint, 'model_of') else 'build'
    real = getattr(paint, builder)

    def build(*args, **kwargs):
        model = real(*args, **kwargs)
        if _limb_filter is None:
            return model
        keep = [i for i, p in enumerate(model['prims']) if _limb_filter(p.get('limb'))]
        model = dict(model, prims=[dict(model['prims'][i]) for i in keep], owner=[model['owner'][i] for i in keep])
        return model
    setattr(paint, builder, build)


def _creature_pose(kind, spec, anim, facing, i, pitch, keep):
    global _limb_filter
    a = AN.animals()[kind]
    _hook_creature(kind, a.P)
    _limb_filter = keep
    try:
        engine_anim, frames, _ = a.anims[anim]
        s = a.P.spec(anim=engine_anim, frame=frames[i], **a.kwargs(spec))
        rgba, d = a.P.render(s, facing, pitch=pitch, with_depth=True)
    finally:
        _limb_filter = None
    from creatures import _fill_depth
    if np.isfinite(d).any():
        d = _fill_depth(rgba, d)
    else:
        d = np.where(rgba[..., 3] > 0, 0.0, np.inf)
    return a.cell_of(rgba), a.cell_of(d)


# ------------------------------------------------------------------ mantis
_mantis_hooked = False
_mantis_feet = []


def _hook_mantis(a):
    """The walking legs are part of the body model: split them out, left (leg1) and right (leg2)."""
    global _mantis_hooked
    if _mantis_hooked:
        return
    _mantis_hooked = True
    A = a.G.A if hasattr(a.G, 'A') else a.A
    neutral = sys.modules['beast_mantis']
    real_leg = neutral.leg

    def leg(sign, *args):
        out = real_leg(sign, *args)
        _mantis_feet.append((sign, out))
        return out
    neutral.leg = leg
    real_build = A.build

    def build(*args, **kwargs):
        _mantis_feet.clear()
        parts = real_build(*args, **kwargs)
        body, left, right = [], [], []
        for p in parts['body']:
            side = 0
            ends = [np.asarray(x, float) for x in getattr(p, 'args', ())[:2] if np.ndim(x) == 1]
            for sign, joints in _mantis_feet:
                if ends and any(np.allclose(ends[0], j, atol=1e-6) for j in joints):
                    side = sign
            (left if side > 0 else right if side < 0 else body).append(p)
        out = {}
        for k, v in parts.items():
            if k == 'body':
                out[k] = body
                if left:
                    out['walkleft'] = left
                if right:
                    out['walkright'] = right
            else:
                out[k] = v
        return out
    A.build = build


MANTIS_OWNERS = {'arm1': 'arm_left', 'arm2': 'arm_right', 'leg1': 'walkleft', 'leg2': 'walkright'}


def _mantis_pose(spec, anim, facing, i, pitch, only):
    """only: None for the body without limbs, else the one limb to draw."""
    a = AN.animals()['mantis']
    _hook_mantis(a)
    N = sys.modules['mantis.engine']
    saved = N.PITCH
    if pitch is not None:
        N.PITCH = pitch
    try:
        s = dict(spec)
        if only is None:
            s['remove'] = list(MANTIS_OWNERS.values())
        elif only != '*':
            keep = MANTIS_OWNERS[only]
            names = ['body', 'head', 'eyes', 'mandibles', 'antennae', 'environment'] + list(MANTIS_OWNERS.values())
            s["remove"] = [n for n in names if n != keep]
        fr = a.frame(s, facing, anim, i)
        rgba = a.G.rgba(fr)
        d = np.where(np.isfinite(fr.depth), (fr.depth - 400.0) * N.SCALE, np.inf)
        d = np.where((rgba[..., 3] > 0) & ~np.isfinite(d), 1000.0, d)
        return rgba, d
    finally:
        N.PITCH = saved


# ------------------------------------------------------------------ tortoise
TORTOISE_OWNERS = {'leg1': 'fl_leg', 'leg2': 'fr_leg', 'leg3': 'hl_leg', 'leg4': 'hr_leg', 'tail1': 'tail'}


def _tortoise_pose(spec, anim, facing, i, pitch, only):
    import chimera as CH
    import render_injury_atlas as RA
    T = AN.animals()['tortoise']
    model = T.model(spec)
    if anim == 'move':
        model = T.W.model_at(model, i / 8, T.W.fit_gait(model['spec']))
    limb = lambda o: next((k for k, v in TORTOISE_OWNERS.items() if o == v or o.startswith(v + '_')), None)
    if only != '*':
        model = RA.filtered(model, lambda o: limb(o) == only, only is None)
    r = T.P.render(model, T.yaw[facing] if pitch is None else AN.BATTLE_YAW, shell=only is None or only == '*', **({} if pitch is None else {'pitch': pitch}))
    cap = r['cap']
    d = np.where(r['alpha'] > 0, cap['depth'], np.inf) if 'alpha' in r else cap['depth']
    return r['rgba'], np.where(np.isfinite(d), (d - 400.0) * cap['cam'].scale, np.inf)


# ------------------------------------------------------------------ one pose, every limb
def render_surfaces(kind, spec, anim, facing, i, pitch):
    """[(rgba, depth)] for the bare body and then each limb of KEYS[kind] on its own, plus the
    intact pose."""
    keys = KEYS[kind]
    if kind in ('cat', 'ape'):
        bare = _creature_pose(kind, spec, anim, facing, i, pitch, lambda t: t is None)
        alone = [_creature_pose(kind, spec, anim, facing, i, pitch, lambda t, k=k: t == k) for k in keys]
        intact = _creature_pose(kind, spec, anim, facing, i, pitch, None)
    else:
        fn = _mantis_pose if kind == 'mantis' else _tortoise_pose
        bare = fn(spec, anim, facing, i, pitch, None)
        alone = [fn(spec, anim, facing, i, pitch, k) for k in keys]
        intact = fn(spec, anim, facing, i, pitch, '*')
    return [bare] + alone, intact


def stack(surfaces, intact):
    """{(rank, id): (rgba, depth)} to draw in key order; id 0 is the body, k is KEYS[k - 1]."""
    colours = np.stack([c for c, _ in surfaces])
    depths = np.stack([np.where(c[..., 3] > 0, d, np.inf) for c, d in surfaces])
    rgba, depth = intact
    on = rgba[..., 3] > 0
    ids = np.zeros(on.shape, np.uint8)
    best = np.abs(np.where(np.isfinite(depths[0]), depths[0], 1e9) - np.where(on, depth, 0))
    for k in range(1, len(surfaces)):
        gap = np.abs(np.where(np.isfinite(depths[k]), depths[k], 1e9) - np.where(on, depth, 0))
        take = on & (gap < best - 0.25)
        ids[take] = k
        best = np.where(take, gap, best)
    out = {}
    order = np.argsort(depths, axis=0, kind='stable')[::-1]      # farthest first
    for rank, who in enumerate(order):
        for k in range(len(surfaces)):
            seen = (who == k) & np.isfinite(depths[k])
            if seen.any():
                out[(rank, k)] = (np.where(seen[..., None], colours[k], 0), np.where(seen, depths[k], np.inf))
    for k in range(len(surfaces)):
        seen = on & (ids == k)
        if seen.any():
            out[(len(surfaces), k)] = (np.where(seen[..., None], rgba, 0), np.where(seen, depth, np.inf))
    return out


def _job(task):
    kind, spec, atlas, row, col, anim, facing, i, pitch = task
    surfaces, intact = render_surfaces(kind, spec, anim, facing, i, pitch)
    return atlas, row, col, stack(surfaces, intact)


def pack_depth(d):
    """The battle view's 16-bit depth (add_battle_depth.save_depth), as an array."""
    ok = np.isfinite(d)
    v = np.clip(np.round((np.where(ok, d, 0) + 1024.0) * 16.0), 0, 65535).astype(np.uint16)
    img = np.zeros(d.shape + (4,), np.uint8)
    img[..., 0] = v >> 8
    img[..., 1] = v & 255
    img[..., 3] = np.where(ok, 255, 0)
    return img


def generate(folder, workers):
    folder = Path(folder)
    builder = json.loads((folder / 'monster.json').read_text())['builder']
    kind = builder.get('animal')
    if builder.get('chimera') or kind not in KINDS:
        print('  no limb layers for this kind:', folder.name)
        return False
    spec = builder.get('spec', {})
    keys = ('body',) + KEYS[kind]
    atlases = {}
    for atlas_name, info_file in (('sheet', 'sheet.json'), ('battle3d', 'battle3d.json')):
        path = folder / info_file
        if path.exists():
            atlases[atlas_name] = json.loads(path.read_text())
    tasks = []
    for name, info in atlases.items():
        for r, row in enumerate(info['rows']):
            facing = row.get('facing', 'battle')
            pitch = PITCH if name == 'battle3d' else None
            for c in range(row['frames']):
                tasks.append((kind, spec, name, r, c, row['anim'], facing, c, pitch))
    pages = {name: {} for name in atlases}
    with ProcessPoolExecutor(max_workers=workers) as pool:
        for n, (name, r, c, layers) in enumerate(pool.map(_job, tasks, chunksize=1), 1):
            info = atlases[name]
            w, h = info['cell']
            size = (h * len(info['rows']), w * info['cols'])
            for k, (rgba, d) in layers.items():
                if k not in pages[name]:
                    # depth is only saved for the battle view; a sheet-sized page of it is large
                    depth = np.full(size, np.inf, np.float32) if name == 'battle3d' else None
                    pages[name][k] = (np.zeros(size + (4,), np.uint8), depth)
                fh, fw = min(h, rgba.shape[0]), min(w, rgba.shape[1])
                pages[name][k][0][r * h:r * h + fh, c * w:c * w + fw] = rgba[:fh, :fw]
                if name == 'battle3d':
                    pages[name][k][1][r * h:r * h + fh, c * w:c * w + fw] = d[:fh, :fw]
            if n % 20 == 0 or n == len(tasks):
                print('  %s pose %d/%d' % (folder.name, n, len(tasks)), flush=True)
    out = folder / 'injuries'
    out.mkdir(exist_ok=True)
    for name, info in atlases.items():
        w, h = info['cell']
        size = [w * info['cols'], h * len(info['rows'])]
        manifest, zones = [], {}
        top = len(keys)
        for (rank, k), (rgba, d) in sorted(pages[name].items()):
            key = keys[k]
            if name == 'sheet' and rank == top and k:
                for r, row in enumerate(info['rows']):
                    for c in range(row['frames']):
                        box = Image.fromarray(rgba[r * h:(r + 1) * h, c * w:(c + 1) * w]).getbbox()
                        if box:
                            zones.setdefault('%d:%d' % (r, c), {})[key] = list(box)
            img = Image.fromarray(rgba)
            box = img.getbbox()
            if not box:
                continue
            stem = ('' if name == 'sheet' else 'b_') + '%d_%s' % (rank, key)
            img.crop(box).save(out / (stem + '.png'))
            entry = {'part': key, 'file': stem + '.png', 'offset': list(box[:2])}
            if name == 'battle3d':
                Image.fromarray(pack_depth(d)).crop(box).save(out / (stem + '_d.png'))
                entry['depth'] = stem + '_d.png'
            manifest.append(entry)
        data = {'size': size, 'parts': list(keys[1:]), 'layers': manifest}
        if name == 'sheet':
            data['zones'] = zones
        (out / ('layers.json' if name == 'sheet' else 'battle3d.json')).write_text(json.dumps(data, separators=(',', ':')) + '\n')
    print('  limb layers: %s' % folder.name, flush=True)
    return True


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('folder', nargs='*')
    p.add_argument('--workers', type=int, default=min(6, os.cpu_count() or 1))
    a = p.parse_args()
    for folder in a.folder or sorted(str(d) for d in BUNDLED.iterdir() if (d / 'monster.json').exists()):
        generate(folder, a.workers)
