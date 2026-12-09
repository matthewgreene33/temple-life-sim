"""Append the shared combat animations to every disciple sheet.

The attack poses live in disciple.ATTACKS (5 unarmed, 3 sword). They are
rendered facing right only (the game mirrors them for left) and written to
<body>/attacks/<part>.png (64x64 cells) beside the idle/walk sheets, which
are left untouched. Every layer (body, robe, hair, sword, hat...) is rendered
from the same skeleton pose, so any combination of parts fits every attack.

  python3 build_attacks.py              # all 12 bodies
  python3 build_attacks.py average_m    # one body
  python3 build_attacks.py --preview average_m   # just a contact sheet
"""
import json, os, sys, time
import numpy as np
from PIL import Image
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb
import disciple as D
import disciple_extras as X
import build_disciples as BD
import build_extras as BX

# Attacks reach further than idle/walk (a lunging sword arm), so they get their
# own wider sheets in <body>/attacks/, pivot set left of centre: they face right.
W, H, PIVOT, PITCH = 64, 64, (22, 60), BD.PITCH
for _m in (BD, BX):
    _m.W, _m.H, _m.PIVOT = W, H, PIVOT
ATTACKS = D.UNARMED_ATTACKS + D.SWORD_ATTACKS + D.STANCES
# (anim, facing) per sheet row: attacks face right only (mirrored for left); the training
# stances and the bare-hand guard are also drawn from the front and the back.
ROWS = [(a, 'right') for a in ATTACKS] + [(a, fc) for a in D.TRAINING
                                          for fc in (('right',) if a == 'fist_guard' else ('down', 'right', 'up'))]
NF = 5
BD.ANIMS.update({a: NF for a in ATTACKS + D.TRAINING})   # shared with build_extras
FACING = 'right'


def render_frame(b, anim, f, FACING=FACING):
    """Returns {sheet_key: (idx, n)} for one attack frame."""
    out = {}
    npass = max(len(v) for v in BD.VARIANTS.values())
    for k in range(npass):
        choice = {L: v[k] for L, v in BD.VARIANTS.items() if k < len(v)}
        if k > 0:
            choice['body'] = None
        res, J, cam = BD.render_cell(b, anim, f, FACING, choice)
        for L, (idx, n) in res.items():
            if (k > 0 and L == 'body') or k >= len(BD.VARIANTS[L]):
                continue
            var = BD.VARIANTS[L][k]
            out[L if var is None else f'{L}_{var}'] = (idx, n)
        if k == 0:
            bi, bn = res['body']
            for fc in D.FACES:
                out[f'face_{fc}'] = BD.face_layer(b, J, cam, fc, bi, bn)
            for mk in X.MARKS:
                out[f'mark_{mk}'] = BX.mark_layer(b, J, cam, mk, bi, bn)
    for ch in BX.passes():
        res, J, cam = BX.render_cell(b, anim, f, FACING, ch)
        for L, (idx, n) in res.items():
            if L in ('body', 'robe'):
                continue
            out[f'{L}_{ch[L]}'] = (idx, n)
    return out


def build_body(name, verbose=True):
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    d = os.path.join(BD.OUT, b['name'])
    meta = json.load(open(os.path.join(d, 'sheet.json')))
    keys = set(meta['layers'])
    out = os.path.join(d, 'attacks')
    os.makedirs(out, exist_ok=True)
    cols = NF
    cells = {}
    t0 = time.time()
    for r, (anim, fc) in enumerate(ROWS):
        for f in range(NF):
            for key, (idx, n) in render_frame(b, anim, f, fc).items():
                cells[(key, r, f)] = (idx, n)
        if verbose:
            print(f'  {name} {anim} {fc} {time.time() - t0:.0f}s', flush=True)
    for key in sorted(keys):
        si = np.zeros((len(ROWS) * H, cols * W), np.uint8)
        sn = np.zeros((len(ROWS) * H, cols * W, 3))
        for r in range(len(ROWS)):
            for f in range(NF):
                c = cells.get((key, r, f))
                if c is None:
                    continue
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = c[0]
                sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = c[1]
        Image.fromarray(index_to_grey(si)).save(os.path.join(out, key + '.png'))
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(out, key + '_n.png'))
    ameta = dict(cell=[W, H], pivot=list(PIVOT), cols=cols,
                 rows=[dict(anim=a, facing=fc, frames=NF, fps=12) for a, fc in ROWS],
                 layers=sorted(keys), unarmed=D.UNARMED_ATTACKS, sword=D.SWORD_ATTACKS, stances=D.STANCES,
                 training=D.TRAINING)
    json.dump(ameta, open(os.path.join(out, 'sheet.json'), 'w'), indent=1)
    return out


def append_training(name, verbose=True):
    """Render only the training rows and append them under an existing attack sheet, so the
    attack rows already drawn stay byte-for-byte the same (a full rebuild takes hours)."""
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    out = os.path.join(BD.OUT, b['name'], 'attacks')
    meta = json.load(open(os.path.join(out, 'sheet.json')))
    have = [(r['anim'], r['facing']) for r in meta['rows']]
    new = [rf for rf in ROWS if rf not in have]
    if not new:
        return out
    cells = {}
    t0 = time.time()
    for r, (anim, fc) in enumerate(new):
        for f in range(NF):
            for key, (idx, n) in render_frame(b, anim, f, fc).items():
                cells[(key, r, f)] = (idx, n)
        if verbose:
            print(f'  {name} {anim} {fc} {time.time() - t0:.0f}s', flush=True)
    for key in meta['layers']:
        old_i = np.array(Image.open(os.path.join(out, key + '.png')))
        old_n = np.array(Image.open(os.path.join(out, key + '_n.png')).convert('RGBA'))
        si = np.zeros((len(new) * H, NF * W), np.uint8)
        sn = np.zeros((len(new) * H, NF * W, 3))
        for r in range(len(new)):
            for f in range(NF):
                c = cells.get((key, r, f))
                if c is None:
                    continue
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = c[0]
                sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = c[1]
        gi = index_to_grey(si)
        if old_i.ndim == 3 and gi.ndim == 2:
            gi = np.repeat(gi[..., None], old_i.shape[2], 2)
        Image.fromarray(np.concatenate([np.array(Image.open(os.path.join(out, key + '.png')).convert('RGBA')), gi], 0)).save(os.path.join(out, key + '.png'))
        Image.fromarray(np.concatenate([old_n, normal_to_rgb(sn, si > 0)], 0)).save(os.path.join(out, key + '_n.png'))
    meta['rows'] += [dict(anim=a, facing=fc, frames=NF, fps=12) for a, fc in new]
    meta['training'] = D.TRAINING
    json.dump(meta, open(os.path.join(out, 'sheet.json'), 'w'), indent=1)
    return out


def preview(name, path):
    """Flat-shaded contact sheet of body+trousers+robe+hair+jian, every attack frame."""
    shape, build = name.rsplit('_', 1)
    b = D.body_shape(shape, build)
    pal = {'body': (224, 180, 140), 'legwear': (90, 80, 70), 'shoes': (40, 40, 40), 'robe': (70, 90, 150),
           'sash': (200, 160, 40), 'hair': (30, 25, 25), 'blade': (220, 230, 240), 'hilt': (150, 110, 40)}
    img = np.zeros((len(ATTACKS) * H, NF * W, 3), np.uint8) + 60
    for r, anim in enumerate(ATTACKS):
        for f in range(NF):
            J = D.pose(b, anim, f, NF)
            cam = Camera(W, H, PIVOT, yaw=BD.FACINGS[FACING], pitch=PITCH, ss=2)
            prims = []
            for L, v in [('body', None), ('legwear', 'trousers'), ('shoes', 'cloth'), ('robe', 'standard'), ('sash', 'knot'), ('hair', 'topknot')]:
                prims += BD.frame_prims(b, J, L, v)
            if anim in D.SWORD_ATTACKS or anim in D.STANCES:
                prims += X.part('blade', b, J, 'jian') + X.part('hilt', b, J, 'disc')
            order = ['body', 'blade', 'hilt', 'legwear', 'shoes', 'robe', 'sash', 'hair']
            res = render_layers(prims, cam, order)
            cell = img[r * H:(r + 1) * H, f * W:(f + 1) * W]
            for L in order:
                if L not in res:
                    continue
                idx = res[L][0]
                shade = np.clip(idx.astype(float) / 6.0, 0.25, 1.2)[..., None]
                col = np.clip(np.array(pal[L]) * shade, 0, 255).astype(np.uint8)
                cell[idx > 0] = col[idx > 0]
    Image.fromarray(img).resize((NF * W * 4, len(ATTACKS) * H * 4), Image.NEAREST).save(path)


if __name__ == '__main__':
    args = sys.argv[1:]
    if args and args[0] == '--preview':
        preview(args[1] if len(args) > 1 else 'average_m', args[2] if len(args) > 2 else '/tmp/attacks_preview.png')
    elif args and args[0] == '--training':
        names = args[1:] or [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf']
        from multiprocessing import Pool
        with Pool(4) as pool:
            pool.map(append_training, names)
    elif args:
        for s in args:
            build_body(s)
    else:
        from multiprocessing import Pool
        with Pool(4) as pool:
            pool.map(build_body, [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf'])
