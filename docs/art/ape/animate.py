"""Looping previews of the moving effects. Run: python docs/art/ape/animate.py OUT.gif name=material ..."""
import os, sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ape import paint as P  # noqa: E402
from ape.anatomy import FRAMES  # noqa: E402

PRESETS = {
    'fire_fur': dict(materials={'coat': 'living_flame'}),
    'fire_skin_and_fur': dict(materials={'coat': 'fire', 'skin': 'living_flame'}, stance='guard'),
    'fire_back': dict(aura='flame_mane'),
    'magma': dict(materials={'coat': 'living_magma'}),
    'thunder': dict(materials={'coat': 'thunder'}),
    'ink': dict(materials={'coat': 'living_ink'}, stance='guard'),
    'mist': dict(materials={'coat': 'mist'}),
    'darkness': dict(materials={'coat': 'living_darkness'}),
}


def loop(path, names, cols=2):
    font = ImageFont.load_default(22)
    sets = [[Image.fromarray(P.render(P.spec(frame=f, **PRESETS[n])), 'RGBA') for f in range(FRAMES)] for n in names]
    boxes = [np.array([im.getbbox() for im in frames]) for frames in sets]
    boxes = [(b[:, 0].min(), b[:, 1].min(), b[:, 2].max(), b[:, 3].max()) for b in boxes]
    cw, ch = 2 * max(b[2] - b[0] for b in boxes) + 16, 2 * max(b[3] - b[1] for b in boxes) + 52
    out = []
    for f in range(FRAMES):
        sheet = Image.new('RGB', (cw * cols, ch * ((len(names) + cols - 1) // cols)), (49, 57, 63))
        d = ImageDraw.Draw(sheet)
        for i, (name, frames, box) in enumerate(zip(names, sets, boxes)):
            im = frames[f].crop(box)
            im = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
            x, y = (i % cols) * cw, (i // cols) * ch
            sheet.paste(im, (x + (cw - im.width) // 2, y + ch - 40 - im.height), im)
            d.text((x + cw // 2, y + ch - 20), name.replace('_', ' '), font=font, fill=(190, 196, 196), anchor='mm')
        out.append(sheet)
    out[0].save(path, save_all=True, append_images=out[1:], duration=110, loop=0)


if __name__ == '__main__':
    loop(sys.argv[1], sys.argv[2:] or list(PRESETS))
