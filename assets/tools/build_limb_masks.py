"""Which pixels of a disciple's temple-map sprite belong to each forearm and shin, so a lost limb
can be left off (the battle view does the same from its depth frames).

Writes assets/generated/disciples/<body>/limb_mask.png (and attacks/limb_mask.png), laid out
like every part sheet. A marked pixel: red = 50 * limb (1 arm_l, 2 arm_r, 3 leg_l, 4 leg_r),
green = 255 where the trunk is behind it (the game shades it there instead of leaving a hole).

    python build_limb_masks.py [body ...]
"""
import json
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image

import build_attacks as BA
import build_disciples as BD
import disciple as D
from sdf3d import Camera, render_layers, C

LIMBS = (('elbowL', 'handL', 4.3), ('elbowR', 'handR', 4.3), ('kneeL', 'ankleL', 3.4), ('kneeR', 'ankleR', 3.4))
SS = 1


def _distance(points, a, b, past):
    """Distance to the bone a->b, running `past` bone lengths beyond b (the hand, the foot)."""
    bone = b - a
    k = np.clip((points - a) @ bone / max(bone @ bone, 1e-6), 0.0, past)
    return np.linalg.norm(points - a - k[:, None] * bone, axis=1)


def _cell(b, anim, frame, yaw, nframes, size, pivot):
    w, h = size
    J = D.pose(b, anim, frame, nframes)
    cam = Camera(w, h, pivot, yaw=yaw, pitch=BD.PITCH, ss=SS)
    prims = []
    for layer, variant in [('body', None), ('legwear', 'trousers'), ('shoes', 'cloth'), ('robe', 'standard')]:
        prims += BD.frame_prims(b, J, layer, variant)
    for p in prims:
        p.layer = 'all'
    idx, _, depth = render_layers(prims, cam, ['all'], outline=True)['all']
    trunk = render_layers([C('t', J['pelvis'], J['chest'], 4.2 * b['girth'] if 'girth' in b else 4.2, 4.6)], cam, ['t'], outline=False)
    behind = trunk['t'][0] > 0 if 't' in trunk else np.zeros((h, w), bool)
    ys, xs = np.nonzero((idx > 0) & np.isfinite(depth))
    out = np.zeros((h, w, 4), np.uint8)
    if not len(xs):
        return out
    cx = (xs + 0.5 - pivot[0]) / cam.scale
    cy = (pivot[1] - (ys + 0.5)) / cam.scale
    points = cx[:, None] * cam.right + cy[:, None] * cam.up + (depth[ys, xs] - 400.0)[:, None] * cam.fwd
    best = np.full(len(xs), np.inf)
    who = np.zeros(len(xs), int)
    for n, (a, c, radius) in enumerate(LIMBS, 1):
        d = _distance(points, J[a], J[c], 1.6 if n > 2 else 1.5) / radius
        if n > 2:      # the shin and foot only: a long robe's skirt higher up stays
            d = np.where(points[:, 1] < J[c][1] + 3.0, d, np.inf)
        take = (d < 1.0) & (d < best)
        best[take], who[take] = d[take], n
    hit = who > 0
    out[ys[hit], xs[hit], 0] = who[hit] * 50
    out[ys[hit], xs[hit], 1] = np.where(behind[ys[hit], xs[hit]], 255, 0)
    out[ys[hit], xs[hit], 3] = 255
    return out


def build_body(name):
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    folder = os.path.join(BD.OUT, name)
    for sub in ('', 'attacks'):
        meta_path = os.path.join(folder, sub, 'sheet.json')
        if not os.path.exists(meta_path):
            continue
        meta = json.load(open(meta_path))
        w, h = meta['cell']
        sheet = np.zeros((len(meta['rows']) * h, meta['cols'] * w, 4), np.uint8)
        for r, row in enumerate(meta['rows']):
            for f in range(row['frames']):
                sheet[r * h:(r + 1) * h, f * w:(f + 1) * w] = _cell(
                    b, row['anim'], f, BD.FACINGS[row['facing']], row['frames'], (w, h), tuple(meta['pivot']))
        Image.fromarray(sheet).save(os.path.join(folder, sub, 'limb_mask.png'))
    print(name, flush=True)


if __name__ == '__main__':
    names = sys.argv[1:] or [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf']
    with Pool(2) as pool:
        pool.map(build_body, names)
