"""Battle-angle sheets for the in-game battle view (docs/battle-presentation-notes.md).

The same skeleton poses and the same layer variants as build_attacks.py, rendered by the same
renderer from the two diagonal battle angles instead of side-on:
  ally  -- yaw 155, turned away toward the upper right (the player's side, lower left of screen)
  enemy -- yaw -25, turned toward the lower left (the far side, upper right of screen)
at the battle camera's pitch (18 degrees, see diorama_view.gd battle_pitch).

Every layer gets three sheets in <body>/battle/: <key>.png (grey palette index, as everywhere),
<key>_n.png (normal map) and <key>_d.png (depth: how far each pixel lies behind the sprite's plane,
in sprite pixels, 16-bit in red/green; see battle_view_preview.save_depth). The game stands each
layer up as a depth sprite, so the fighters meet the temple floor instead of cutting into it.
The overworld and side-on attack sheets are not touched.

  python3 build_battle.py              # all 12 bodies (4 processes)
  python3 build_battle.py average_m    # one body
  python3 build_battle.py --add [body] # only the rows a sheet doesn't have yet, appended below
"""
import json, os, sys, time
import numpy as np
from PIL import Image
import sdf3d
from sdf3d import index_to_grey, normal_to_rgb
import disciple as D
import disciple_extras as X
import build_disciples as BD
import build_extras as BX
from battle_view_preview import save_depth

W, H, PIVOT, PITCH = 64, 64, (32, 60), 18
SIDES = {'ally': 155, 'enemy': -25}
ANIMS = ['guard', 'fist_guard', 'slash', 'thrust', 'punch', 'kick']
# stances, strikes and answers the contextual kung fu draws its techniques from (docs/kungfu.md)
ANIMS += D.BATTLE_STANCES + D.BATTLE_BARE + D.BATTLE_BLADE + D.BATTLE_ANSWERS
NF = 5
ROWS = [(a, s) for a in ANIMS for s in SIDES]

for _m in (BD, BX):
    _m.W, _m.H, _m.PIVOT, _m.PITCH = W, H, PIVOT, PITCH
BD.FACINGS.update(SIDES)          # shared dict: build_extras imported the same object
BD.ANIMS.update({a: NF for a in ANIMS})

# render_cell drops the renderer's per-layer depth; keep the last call's.
_depth = {}


def _keep_depth(fn):
    def wrapped(*a, **k):
        res = fn(*a, **k)
        _depth.clear()
        _depth.update({L: d for L, (i, n, d) in res.items()})
        return res
    return wrapped


BD.render_layers = _keep_depth(BD.render_layers)
BX.render_layers = _keep_depth(BX.render_layers)


# Every pass of a frame carries the same body (and mostly the same robe) to cut the other layers
# against. Build and march each part once per frame.
_parts, _marches = {}, {}


def _once(fn):
    def wrapped(b, J, layer, variant):
        key = (id(J['chest']), layer, variant)
        if key not in _parts:
            _parts[key] = (J, fn(b, J, layer, variant))     # keeps J, so its id stays its own
        return _parts[key][1]
    return wrapped


def _march_once(fn):
    def wrapped(prs, org, dirn, *a, **k):
        key = tuple(id(p) for p in prs)
        if key not in _marches:
            _marches[key] = (list(prs), fn(prs, org, dirn, *a, **k))     # keeps the parts, so an id stays theirs
        return tuple(np.array(v) for v in _marches[key][1])
    return wrapped


def _pose_once(fn):
    last = {}

    def wrapped(b, anim, frame, nframes):
        key = (b['name'], anim, frame)
        if last.get('key') != key:
            last.update(key=key, J=fn(b, anim, frame, nframes))
            _parts.clear()
            _marches.clear()
        return last['J']
    return wrapped


D.pose = _pose_once(D.pose)
BD.frame_prims = _once(BD.frame_prims)
if hasattr(BX, 'frame_prims'):
    BX.frame_prims = BD.frame_prims
sdf3d.march = _march_once(sdf3d.march)


def _px(d, cam):
    # The renderer's rays start 400 units in front of the plane through the model's origin.
    return np.where(np.isfinite(d), (d - 400.0) * cam.scale, np.inf)


def render_frame(b, anim, f, side):
    """{sheet_key: (idx, n, depth_px)} for one frame, every layer variant (as build_attacks)."""
    out = {}
    npass = max(len(v) for v in BD.VARIANTS.values())
    for k in range(npass):
        choice = {L: v[k] for L, v in BD.VARIANTS.items() if k < len(v)}
        if k > 0:
            choice['body'] = None
        res, J, cam = BD.render_cell(b, anim, f, side, choice)
        dep = {L: _px(d, cam) for L, d in _depth.items()}
        for L, (idx, n) in res.items():
            if (k > 0 and L == 'body') or k >= len(BD.VARIANTS[L]):
                continue
            var = BD.VARIANTS[L][k]
            out[L if var is None else f'{L}_{var}'] = (idx, n, dep[L])
        if k == 0:
            bi, bn = res['body']
            bd = dep['body']
            for fc in D.FACES:
                fi, fn = BD.face_layer(b, J, cam, fc, bi, bn)
                out[f'face_{fc}'] = (fi, fn, bd)
            for mk in X.MARKS:
                mi, mn = BX.mark_layer(b, J, cam, mk, bi, bn)
                out[f'mark_{mk}'] = (mi, mn, bd)
    for ch in BX.passes():
        res, J, cam = BX.render_cell(b, anim, f, side, ch)
        dep = {L: _px(d, cam) for L, d in _depth.items()}
        for L, (idx, n) in res.items():
            if L in ('body', 'robe'):
                continue
            out[f'{L}_{ch[L]}'] = (idx, n, dep[L])
    return out


def build_body(name, verbose=True, add=False):
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    d = os.path.join(BD.OUT, b['name'])
    keys = set(json.load(open(os.path.join(d, 'sheet.json')))['layers'])
    out = os.path.join(d, 'battle')
    os.makedirs(out, exist_ok=True)
    cells = {}
    t0 = time.time()
    had = 0
    if add:
        old = json.load(open(os.path.join(out, 'sheet.json')))['rows']
        had = len(old)
        assert [(o['anim'], o['facing']) for o in old] == ROWS[:had], 'rows changed: rebuild in full'
    for r, (anim, side) in enumerate(ROWS):
        if r < had:
            continue
        done = {}
        for f in range(NF):
            pose = repr(D.ATTACKS[anim][f])
            if pose not in done:           # a held pose repeats its keyframes
                done[pose] = render_frame(b, anim, f, side)
            for key, c in done[pose].items():
                cells[(key, r, f)] = c
        if verbose:
            print(f'  {name} {anim} {side} {time.time() - t0:.0f}s', flush=True)
    for key in sorted(keys):
        si = np.zeros((len(ROWS) * H, NF * W), np.uint8)
        sn = np.zeros((len(ROWS) * H, NF * W, 3))
        sd = np.full((len(ROWS) * H, NF * W), np.inf)
        for r in range(len(ROWS)):
            for f in range(NF):
                c = cells.get((key, r, f))
                if c is None:
                    continue
                sl = (slice(r * H, (r + 1) * H), slice(f * W, (f + 1) * W))
                si[sl], sn[sl], sd[sl] = c
        paths = [os.path.join(out, key + e) for e in ('.png', '_n.png', '_d.png')]
        kept = [Image.open(p).copy() for p in paths] if had else []
        Image.fromarray(index_to_grey(si)).save(paths[0])
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(paths[1])
        save_depth(paths[2], sd, np.where(si > 0, 255, 0))
        for p, k in zip(paths, kept):
            im = Image.open(p).copy()
            im.paste(k.convert(im.mode), (0, 0))
            im.save(p)
    meta = dict(cell=[W, H], pivot=list(PIVOT), cols=NF, pitch=PITCH, sides=SIDES,
                rows=[dict(anim=a, facing=s, frames=NF, fps=12) for a, s in ROWS],
                layers=sorted(keys), sword=[a for a in ANIMS if a in D.SWORD_ATTACKS or a in D.STANCES])
    meta['grips'] = grips(name)
    meta['joints'] = joints(name)
    json.dump(meta, open(os.path.join(out, 'sheet.json'), 'w'), indent=1)
    return out


def grips(name):
    """Where the sword hand holds the blade on every battle frame, for the game's own swords
    (legendary blades are drawn from their recipe in the game, then put in this hand):
    {anim: {side: [[x, y, depth, dx, dy, dz], ...]}} -- the guard point in sprite pixels from the
    model's origin (x right, y up, depth away from the camera) and the blade's direction, both
    in the battle camera's view. Cheap: poses only, nothing is rendered."""
    from sdf3d import Camera
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    out = {}
    for anim in ANIMS:
        for side, yaw in SIDES.items():
            cam = Camera(W, H, PIVOT, yaw=yaw, pitch=PITCH)
            fr = []
            for f in range(NF):
                J = D.pose(b, anim, f, NF)
                F = X.wield(b, J)
                g = F.world((0, 2.5, 0))            # where the blade leaves the guard (Blade y0)
                u = F.M[1]
                fr.append([round(float(v), 3) for v in (g @ cam.right * cam.scale, g @ cam.up * cam.scale, g @ cam.fwd * cam.scale,
                                                        u @ cam.right, u @ cam.up, u @ cam.fwd)])
            out.setdefault(anim, {})[side] = fr
    return out


JOINTS = ['head', 'neck', 'chest', 'pelvis', 'shoulderL', 'elbowL', 'handL', 'shoulderR', 'elbowR', 'handR',
          'hipL', 'kneeL', 'ankleL', 'hipR', 'kneeR', 'ankleR']


def joints(name):
    """Where the skeleton's joints sit on every battle frame, for aiming at a body part with the
    mouse: {anim: {side: [{joint: [x, y, depth]}, ...]}} in sprite pixels from the model's
    origin, in the battle camera's view (as grips). Also cheap: poses only."""
    from sdf3d import Camera
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    out = {}
    for anim in ANIMS:
        for side, yaw in SIDES.items():
            cam = Camera(W, H, PIVOT, yaw=yaw, pitch=PITCH)
            fr = []
            for f in range(NF):
                J = D.pose(b, anim, f, NF)
                fr.append({j: [round(float(np.asarray(J[j]) @ v * (cam.scale if k < 2 else cam.scale)), 2)
                               for k, v in enumerate((cam.right, cam.up, cam.fwd))] for j in JOINTS})
            out.setdefault(anim, {})[side] = fr
    return out


def add_grips(name):
    path = os.path.join(BD.OUT, name, 'battle', 'sheet.json')
    meta = json.load(open(path))
    meta['grips'] = grips(name)
    meta['joints'] = joints(name)
    json.dump(meta, open(path, 'w'), indent=1)


if __name__ == '__main__':
    if sys.argv[1:2] == ['--grips']:
        for n in sys.argv[2:] or [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf']:
            add_grips(n)
        sys.exit()
    args = [a for a in sys.argv[1:] if a != '--add']
    add = '--add' in sys.argv
    if args:
        for s in args:
            build_body(s, add=add)
    else:
        from multiprocessing import Pool
        with Pool(4) as pool:
            names = [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf']
            names.sort(key=lambda n: n != 'average_m')     # the one the previews use, first
            pool.starmap(build_body, [(n, True, add) for n in names], chunksize=1)
