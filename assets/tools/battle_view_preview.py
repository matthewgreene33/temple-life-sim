"""Battle perspective preview (docs/battle-presentation-notes.md): the disciples' existing 3D
anatomy (disciple.py) rendered by the existing renderer (sdf3d.py) from the two opposing diagonal
battle angles -- allies turned away toward the upper right, enemies toward the lower left.
One standing pose, representative clothes, native gameplay pixel size. Nothing in
assets/generated is written; the overworld sheets stay as they are.

  python3 battle_view_preview.py bench average_m        # one body, timed, both angles
  python3 battle_view_preview.py all OUTDIR             # all twelve bodies -> OUTDIR/<body>_<side>.png
"""
import os, sys, time, json
import numpy as np
from PIL import Image
from sdf3d import Camera, render_layers
import disciple as D
import build_disciples as BD
import generator as G
import compose as Cm
import disciple_extras as X
import palettes as P

# Same pixel scale and pitch as the overworld sheets; a slightly wider cell, since a body seen on
# the diagonal is wider than it is from the side.
W, H, PIVOT, PITCH = 40, 52, (20, 50), BD.PITCH
# yaw: 0 faces the viewer, 90 faces right, 180 faces away. Enemies match the Great Beasts' battle
# angle (-25, toward the lower left); allies are the exact opposite (155, away toward the upper right).
ANGLES = {'enemy': -25, 'ally': 155}
STACK = [('body', None), ('legwear', 'trousers'), ('shoes', 'cloth'), ('robe', 'standard'), ('sash', 'knot'), ('hair', 'topknot')]


def outfit(seed, body):
    c = G.random_disciple(seed, 'inner')
    c.update(body=body, hair='topknot', beard=None, face='plain', robe='standard', legwear='trousers', shoes='cloth')
    return c


# The combat poses (disciple.ATTACKS, the same ones build_attacks.py draws side-on) reach
# further, so they get a bigger cell, the pivot centred since the body is seen on the diagonal.
AW, AH, APIVOT, NF = 64, 64, (32, 60), 5
SWORD_POSES = set(D.SWORD_ATTACKS) | set(D.STANCES)
ORDER = ['body', 'blade', 'hilt', 'legwear', 'shoes', 'robe', 'sash', 'hair']


def render(body, yaw, seed=11, anim='idle', frame=0, pitch=None):
    shape, build = body.rsplit('_', 1)
    b = D.body_shape(shape, build)
    fight = anim in D.ATTACKS
    w, h, piv = (AW, AH, APIVOT) if fight else (W, H, PIVOT)
    BD.W, BD.H, BD.PIVOT = w, h, piv
    J = D.pose(b, anim, frame, NF if fight else BD.ANIMS[anim])
    cam = Camera(w, h, piv, yaw=yaw, pitch=PITCH if pitch is None else pitch, ss=3)
    prims = []
    for L, v in STACK:
        prims += BD.frame_prims(b, J, L, v)
    if anim in SWORD_POSES:
        prims += X.part('blade', b, J, 'jian') + X.part('hilt', b, J, 'disc')
    res = render_layers(prims, cam, ORDER, thresh={'hair': 4, 'beard': 4, 'blade': 3})
    rows = G.rows_for(outfit(seed, body))
    key_row = {'body': rows['skin'], 'legwear': rows['legwear'], 'shoes': rows['shoes'], 'robe': rows['robe'],
               'sash': rows['sash'], 'hair': rows['hair'], 'blade': P.blade_row('steel'), 'hilt': P.hilt_row()}
    out = np.zeros((h, w, 4), np.uint8)
    nrm = np.zeros((h, w, 3)); nrm[..., 2] = 1
    dep = np.full((h, w), np.inf)
    for L in ORDER:
        if L not in res:
            continue
        idx, n, d = res[L]
        out = Cm.over(out, Cm.colourise(idx, key_row[L]))
        nrm = np.where(idx[..., None] > 0, n, nrm)
        dep = np.where(idx > 0, d, dep)
        if L == 'body':
            fi, fn = BD.face_layer(b, J, cam, 'plain', idx, n)
            out = Cm.over(out, Cm.colourise(fi, rows['skin']))
    # Depth of each pixel from the plane through the model's origin, in pixels (+ = away from
    # the camera). The renderer's rays start 400 units in front of that plane.
    render.depth = np.where(np.isfinite(dep), (dep - 400.0) * cam.scale, np.inf)
    return out, nrm


def save_depth(path, d, alpha=None):
    """Depth sprite: a pixel's depth (in sprite pixels, + = away from the camera) as a 16-bit
    number in red (high byte) and green (low byte), 1/16 px steps around 1024; alpha = covered.
    The game's depth_sprite.gdshader reads it back."""
    ok = np.isfinite(d) if alpha is None else (alpha > 0) & np.isfinite(d)
    v = np.clip(np.round((np.where(ok, d, 0) + 1024.0) * 16.0), 0, 65535).astype(np.uint16)
    img = np.zeros(d.shape + (4,), np.uint8)
    img[..., 0] = v >> 8
    img[..., 1] = v & 255
    img[..., 3] = np.where(ok, 255, 0)
    Image.fromarray(img).save(path)


def lit(rgba, nrm):
    return Cm.light(rgba, nrm, [((-0.4, 0.6, 0.7), (1.0, 0.95, 0.85), 0.75, False)], ambient=(0.45, 0.47, 0.55))


if __name__ == '__main__':
    mode = sys.argv[1] if len(sys.argv) > 1 else 'bench'
    if mode == 'bench':
        body = sys.argv[2] if len(sys.argv) > 2 else 'average_m'
        for side, yaw in ANGLES.items():
            t = time.time()
            im, n = render(body, yaw)
            print('%s %s yaw %d: %.1fs' % (body, side, yaw, time.time() - t), flush=True)
            Image.fromarray(lit(im, n)).save('/tmp/bv/%s_%s.png' % (body, side))
    elif mode == 'low':
        # the low battle camera (tools/battle_camera_preview.gd): a few fighters at its pitch
        out, pitch = sys.argv[2], float(sys.argv[3])
        os.makedirs(out, exist_ok=True)
        # fighting stances: sword guard, or the bare-hand guard for a kung fu fighter
        cast = [('average_m', 'ally', 11, 'guard'), ('broad_f', 'ally', 23, 'fist_guard'), ('slim_m', 'ally', 37, 'guard'),
                ('slim_f', 'enemy', 41, 'guard')]
        for body, side, seed, stance in cast:
            for f in range(NF):
                im, n = render(body, ANGLES[side], seed=seed, pitch=pitch, anim=stance, frame=f)
                Image.fromarray(im).save(os.path.join(out, '%s_%s_%s_%d.png' % (body, side, stance, f)))
                save_depth(os.path.join(out, '%s_%s_%s_%d_d.png' % (body, side, stance, f)), render.depth, im[..., 3])
        # and the strikes, frame by frame
        for body, side, seed, anim in [('average_m', 'ally', 11, 'slash'), ('slim_f', 'enemy', 41, 'thrust'), ('broad_f', 'ally', 23, 'kick')]:
            for f in range(NF):
                im, n = render(body, ANGLES[side], seed=seed, pitch=pitch, anim=anim, frame=f)
                Image.fromarray(im).save(os.path.join(out, '%s_%s_%s_%d.png' % (body, side, anim, f)))
                save_depth(os.path.join(out, '%s_%s_%s_%d_d.png' % (body, side, anim, f)), render.depth, im[..., 3])
    else:
        out = sys.argv[2]
        os.makedirs(out, exist_ok=True)
        bodies = [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf']
        from multiprocessing import Pool
        def job(a):
            body, side = a
            im, n = render(body, ANGLES[side], seed=hash(body) % 97 + 3)
            Image.fromarray(lit(im, n)).save(os.path.join(out, '%s_%s.png' % (body, side)))
            return a
        with Pool(4) as p:
            for r in p.imap_unordered(job, [(b, s) for b in bodies for s in ANGLES]):
                print(*r, flush=True)
