"""Render the extra part layers (weapons, headwear, ornaments, earrings,
neckwear, gear, robe trim, face marks) into the same sheet layout as
build_disciples.py, into the same per-body folders.

Each pass renders one variant of every extra layer together with the body and
a standard robe, used only as occluders (so a sword hides behind the torso
when its wielder faces away); occluders are not saved again.
"""
import json, os, sys, time
import numpy as np
from PIL import Image
import sdf3d
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb
import disciple as D
import disciple_extras as X
from build_disciples import W, H, PIVOT, PITCH, FACINGS, ANIMS, ROWS, COLS, OUT, frame_prims

# weapons come before the robe so sleeves don't hide the held sword; everything
# else is occluded by body and robe
ORDER = ['body', 'blade', 'hilt', 'tassel', 'robe', 'gear', 'neck', 'headwear', 'ornament', 'earring']
NO_OUTLINE = {'blade': 1, 'tassel': 1, 'ornament': 1, 'earring': 1, 'neck': 1}
THRESH = {'blade': 3, 'tassel': 3, 'ornament': 3, 'earring': 2, 'neck': 3}


def prims_for(b, J, layer, variant):
    if layer in X.PARTS:
        return X.part(layer, b, J, variant)
    return frame_prims(b, J, layer, variant)


def render_cell(b, anim, frame, facing, choice):
    J = D.pose(b, anim, frame, ANIMS[anim])
    cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=PITCH, ss=3)
    prims = []
    for L in ORDER + ['trim']:
        if L in choice:
            prims += prims_for(b, J, L, choice[L])
    order = ORDER + ['trim']
    res = render_layers(prims, cam, order, decals=NO_OUTLINE, thresh=THRESH)
    return {L: (idx, n) for L, (idx, n, d) in res.items()}, J, cam


def passes():
    out = []
    npass = max(len(v) for v in X.VARIANTS.values())
    for k in range(npass):
        ch = {'body': None, 'robe': 'standard'}
        for L, vs in X.VARIANTS.items():
            if k < len(vs):
                ch[L] = vs[k]
        out.append(ch)
    for r in D.ROBES:
        out.append({'body': None, 'robe': r, 'trim': r})
    return out


def mark_layer(b, J, cam, mark, body_idx, body_n):
    idx = np.zeros((H, W), np.uint8)
    for x, y, slot in X.mark_stamps(b, J, cam, mark):
        if 0 <= x < W and 0 <= y < H and body_idx[y, x] > 1:
            idx[y, x] = slot
    return idx, np.where(idx[..., None] > 0, body_n, 0)


def build_body(shape, build, verbose=True, only_rows=None, layers=None):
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

    t0 = time.time()
    plist = passes()
    for r, (anim, facing) in enumerate(ROWS):
        if only_rows is not None and r not in only_rows:
            continue
        for f in range(ANIMS[anim]):
            for ch in plist:
                if layers and not any(L in layers for L in ch):
                    continue
                res, J, cam = render_cell(b, anim, f, facing, ch)
                for L, (idx, n) in res.items():
                    if L in ('body', 'robe') and 'trim' not in ch:
                        continue
                    if L in ('body', 'robe'):
                        continue
                    put(f'{L}_{ch[L]}', r, f, idx, n)
                if ch.get('blade') == 'jian' or (layers and 'mark' in layers):
                    bi, bn = res['body'] if 'body' in res else (None, None)
            # marks need the body index; render body alone once per cell
            Jm = D.pose(b, anim, f, ANIMS[anim])
            camm = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=PITCH, ss=3)
            rb = render_layers(frame_prims(b, Jm, 'body', None), camm, ['body'])
            bi, bn, _ = rb['body']
            for mk in X.MARKS:
                put(f'mark_{mk}', r, f, *mark_layer(b, Jm, camm, mk, bi, bn))
        if verbose:
            print(f'  {b["name"]} {anim}/{facing} {time.time() - t0:.0f}s', flush=True)
    for key, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(os.path.join(d, f'{key}.png'))
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(d, f'{key}_n.png'))
    meta = json.load(open(os.path.join(d, 'sheet.json')))
    meta['layers'] = sorted(set(meta['layers']) | set(sheets))
    json.dump(meta, open(os.path.join(d, 'sheet.json'), 'w'), indent=1)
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
