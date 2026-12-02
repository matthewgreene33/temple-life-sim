"""Render every disciple sprite part to grey-index + normal-map sheets.

Output (assets/generated/disciples/<body>/):
  <layer>_<variant>.png         grey index sheet (slot k stored as k*16+8)
  <layer>_<variant>_n.png       normal map sheet (OpenGL / Godot convention)
  sheet.json                    frame layout
Sheet layout: one row per (anim, facing), frames left to right, 32x48 cells.
"""
import json, os, sys, time
import numpy as np
from PIL import Image
import sdf3d
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb
import disciple as D

W, H = 32, 48
PIVOT = (16, 46)
PITCH = 16
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180}
ANIMS = {'idle': 4, 'walk': 6}
ROWS = [(a, f) for a in ANIMS for f in FACINGS]
COLS = max(ANIMS.values())
LAYER_ORDER = ['body', 'legwear', 'shoes', 'robe', 'sash', 'beard', 'hair']

OUT = os.path.join(os.path.dirname(__file__), '..', 'generated', 'disciples')

# variants rendered per body shape
VARIANTS = {
    'body': [None],
    'legwear': ['trousers', 'wrapped'],
    'shoes': ['cloth', 'sandals'],
    'robe': list(D.ROBES),
    'sash': ['knot'],
    'beard': D.BEARDS,
    'hair': D.HAIRSTYLES,
}


def frame_prims(b, J, layer, variant):
    if layer == 'body':
        return D.part_body(b, J)
    if layer == 'legwear':
        return D.part_legwear(b, J, variant)
    if layer == 'shoes':
        return D.part_shoes(b, J, variant)
    if layer == 'robe':
        return D.part_robe(b, J, variant)
    if layer == 'sash':
        return D.part_sash(b, J, variant)
    if layer == 'beard':
        return D.part_beard(b, J, variant)
    if layer == 'hair':
        return D.part_hair(b, J, variant)
    import disciple_extras as X
    if layer in X.PARTS:
        return X.part(layer, b, J, variant)
    raise ValueError(layer)


def render_cell(b, anim, frame, facing, choice):
    """choice: dict layer -> variant (one per layer). Renders all those layers
    together so occlusion cuts are right; returns dict layer -> (idx, n)."""
    J = D.pose(b, anim, frame, ANIMS[anim])
    cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=PITCH, ss=3)
    prims = []
    for L in LAYER_ORDER:
        if L in choice:
            prims += frame_prims(b, J, L, choice[L])
    res = render_layers(prims, cam, LAYER_ORDER, thresh={'hair': 4, 'beard': 4})
    out = {L: (idx, n) for L, (idx, n, d) in res.items()}
    return out, J, cam


def face_layer(b, J, cam, face, body_idx, body_n):
    idx = np.zeros((H, W), np.uint8)
    for x, y, slot in D.face_stamps(b, J, cam, face):
        if 0 <= x < W and 0 <= y < H and body_idx[y, x] > 1:
            idx[y, x] = slot
    n = np.where(idx[..., None] > 0, body_n, 0)
    return idx, n


def build_body(shape, build, faces=tuple(D.FACES), verbose=True):
    b = D.body_shape(shape, build)
    d = os.path.join(OUT, b['name'])
    os.makedirs(d, exist_ok=True)
    sheets = {}
    def put(key, r, c, idx, n):
        if key not in sheets:
            sheets[key] = (np.zeros((len(ROWS) * H, COLS * W), np.uint8), np.zeros((len(ROWS) * H, COLS * W, 3)))
        si, sn = sheets[key]
        si[r * H:(r + 1) * H, c * W:(c + 1) * W] = idx
        sn[r * H:(r + 1) * H, c * W:(c + 1) * W] = n

    # Each pass renders one variant of every layer at once. Lower layers are
    # identical across passes, so a part that sits "behind" another (hair
    # behind the head) is cut against the shared body only.
    npass = max(len(v) for v in VARIANTS.values())
    t0 = time.time()
    for r, (anim, facing) in enumerate(ROWS):
        for f in range(ANIMS[anim]):
            for k in range(npass):
                choice = {L: v[k] for L, v in VARIANTS.items() if k < len(v)}
                if k > 0:
                    choice['body'] = None   # needed for occlusion, not re-saved
                res, J, cam = render_cell(b, anim, f, facing, choice)
                for L, (idx, n) in res.items():
                    if k > 0 and L == 'body':
                        continue
                    if k >= len(VARIANTS[L]):
                        continue
                    var = VARIANTS[L][k]
                    put(L if var is None else f'{L}_{var}', r, f, idx, n)
                if k == 0:
                    bi, bn = res['body']
                    for fc in faces:
                        idx, n = face_layer(b, J, cam, fc, bi, bn)
                        put(f'face_{fc}', r, f, idx, n)
        if verbose:
            print(f'  {b["name"]} {anim}/{facing} {time.time() - t0:.0f}s', flush=True)
    for key, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(os.path.join(d, f'{key}.png'))
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(d, f'{key}_n.png'))
    meta = dict(cell=[W, H], pivot=list(PIVOT), cols=COLS,
                rows=[dict(anim=a, facing=f, frames=ANIMS[a]) for a, f in ROWS],
                layers=sorted(sheets))
    with open(os.path.join(d, 'sheet.json'), 'w') as fh:
        json.dump(meta, fh, indent=1)
    return d




def build_all(procs=4):
    from multiprocessing import Pool
    jobs = [(s, g) for s in D.BASE_SHAPES for g in 'mf']
    with Pool(procs) as pool:
        pool.starmap(build_body, jobs)


if __name__ == '__main__':
    if len(sys.argv) > 1:
        for s in sys.argv[1:]:
            shape, build = s.rsplit('_', 1)
            build_body(shape, build)
    else:
        build_all()
