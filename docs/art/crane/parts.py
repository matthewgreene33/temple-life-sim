"""Part sheets: each layer's choices on the bare base. Run from the repository root:
python docs/art/crane/parts.py OUT_DIR"""
import os, sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from crane import paint as P  # noqa: E402
from crane.anatomy import LAYERS  # noqa: E402
from boards import BG, INK, MUTED, font, full  # noqa: E402

GOLD = (226, 190, 110)


def sheet(path, title, rows, cols=4, scale=1):
    """rows: (heading, [(label, image)]). One scale everywhere; feet share a line."""
    cw = max(im.width for _, r in rows for _, im in r) * scale + 24
    blocks = []
    for h, r in rows:
        lines = [r[i:i + cols] for i in range(0, len(r), cols)]
        blocks.append((h, [(line, max(im.height for _, im in line) * scale + 46) for line in lines]))
    out = Image.new('RGB', (cw * cols, 70 + sum(50 + sum(hh for _, hh in ls) for _, ls in blocks)), BG)
    d = ImageDraw.Draw(out)
    d.text((18, 18), title, font=font(34), fill=INK)
    y = 70
    for h, lines in blocks:
        d.line((0, y, out.width, y), fill=(90, 100, 106), width=2)
        d.text((18, y + 8), h, font=font(30), fill=GOLD)
        y += 50
        for line, hh in lines:
            for i, (name, im) in enumerate(line):
                big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
                out.paste(big, (i * cw + (cw - big.width) // 2, y + hh - 38 - big.height), big)
                d.text((i * cw + cw // 2, y + hh - 20), name, font=font(24), fill=MUTED, anchor='mm')
            y += hh
    out.save(path)


def row(layer, facing='left', **kw):
    base = P.spec()[layer]
    names = [c for c in LAYERS[layer] if c not in ('twin', 'coiled', 'straight')]
    return [(c.replace('_', ' ') + (' (base)' if c == base else ''), full(facing, **{layer: c}, **kw)) for c in names]


def head_row(layer, **kw):
    """Head parts, cropped close so they can be read."""
    out = []
    base = P.spec()[layer]
    for c in LAYERS[layer]:
        s = P.spec(**{layer: c}, **kw)
        a = Image.fromarray(P.render(s, 'left'), 'RGBA')
        hc = P.model_of(s)['heads'][0][0]
        yaw, pitch = np.radians(P.FACINGS['left']), np.radians(24)
        xr = hc[0] * np.cos(yaw) + hc[2] * np.sin(yaw)
        zr = -hc[0] * np.sin(yaw) + hc[2] * np.cos(yaw)
        sx, sy = P.PIVOT[0] + xr * P.SCALE, P.PIVOT[1] - (hc[1] * np.cos(pitch) - zr * np.sin(pitch)) * P.SCALE
        out.append((c.replace('_', ' ') + (' (base)' if c == base else ''), a.crop((int(sx) - 115, int(sy) - 80, int(sx) + 75, int(sy) + 70))))
    return out


def feet_row():
    """Feet alone, cropped to the ground."""
    out = []
    for name, im in row('feet', 'battle'):
        out.append((name, im.crop((0, im.height - 70, im.width, im.height))))
    return out


def main(out, only=None):
    os.makedirs(out, exist_ok=True)
    sheet(os.path.join(out, 'parts_head.png'), 'HEAD LAYERS', [
        ('Head shape', head_row('head')), ('Brows (accessory)', head_row('brows')), ('Beak', head_row('beak'))], scale=2)
    sheet(os.path.join(out, 'parts_neck_body.png'), 'NECK AND BODY LAYERS', [
        ('Neck shape', row('neck_shape')), ('Neck plumes', row('mane')), ('Body shape', row('torso')), ('Tail', row('tail'))])
    sheet(os.path.join(out, 'parts_legs_wings.png'), 'LEG, FOOT AND WING LAYERS', [
        ('Legs', row('leg_shape')), ('Feet', [(n, im.resize((im.width * 2, im.height * 2), Image.NEAREST)) for n, im in feet_row()]), ('Wings, folded', row('wings', 'battle')),
        ('Wings, up', row('wings', 'battle', stance='display'))])
    rng = np.random.default_rng(3)
    mixes = []
    for i in range(8):                                  # shapes only, plain plumage, to judge the parts themselves
        kw = {k: LAYERS[k][int(rng.integers(len(LAYERS[k])))] for k in ('torso', 'neck_shape', 'head', 'beak', 'leg_shape', 'feet', 'wings', 'tail', 'mane', 'brows')}
        mixes.append((str(i + 1), full('battle', **kw)))
    sheet(os.path.join(out, 'parts_mixed.png'), 'PARTS MIXED AT RANDOM', [('Shapes only, no gear', mixes)])


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'review'))
