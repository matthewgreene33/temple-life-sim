"""Every animation on one ape, battle view beside side view. Run: python docs/art/ape/moves.py OUT.gif [dressed|fire|chimera]"""
import os, sys
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ape import paint as P  # noqa: E402
from ape.motion import ANIMS  # noqa: E402

VIEWS = ('battle', 'left')
LOOKS = {
    'bare': {},
    'dressed': dict(outfit='gi', gi='black_cloth', headwear='king_plumes', neck='beads', gloves='boxing', brows='long',
                    mane='white', eyewear='sunglasses', tail='curled'),
    'chimera': dict(graft_legs='elephantine'),     # test graft: Turtle legs, Mantis scythes
    'fire': dict(materials={'coat': 'living_flame'}, gloves='wraps'),
}


# The Mantis slash has 6 poses, the Ape's moves have 8 frames. The strike (3) lands with the punch and holds.
SLASH = (0, 1, 2, 3, 3, 4, 5, 0)


def _job(job):
    anim, frame, view, look = job
    extra = {}
    if look == 'chimera':                       # the scythes slash on the punch only and rest otherwise
        extra['graft_arms'] = ('scythe', SLASH[frame]) if anim == 'punch' else ('idle', frame * 6 // ANIMS[anim][0])
    return P.render(P.spec(anim=anim, frame=frame, **LOOKS[look], **extra), view)


def frames(look):
    jobs = [(a, f, v, look) for a in ANIMS for v in VIEWS for f in range(ANIMS[a][0])]
    with Pool(os.cpu_count()) as pool:
        done = pool.map(_job, jobs, chunksize=1)
    return {(a, v, f): im for (a, f, v, _), im in zip(jobs, done)}


def clipped(res):
    """Frames that touch the canvas edge."""
    return [k for k, a in res.items() if a[0, :, 3].any() or a[-1, :, 3].any() or a[:, 0, 3].any() or a[:, -1, 3].any()]


def main(out, look='bare'):
    res = frames(look)
    boxes = np.array([Image.fromarray(a, 'RGBA').getbbox() for a in res.values()])
    box = (boxes[:, 0].min(), boxes[:, 1].min(), boxes[:, 2].max(), boxes[:, 3].max())
    w, h = 2 * int(box[2] - box[0]), 2 * int(box[3] - box[1])
    font = ImageFont.load_default(26)
    sheets = []
    for f in range(8):
        sheet = Image.new('RGB', (w * 2, (h + 40) * len(ANIMS)), (49, 57, 63))
        d = ImageDraw.Draw(sheet)
        for row, (anim, (n, _)) in enumerate(ANIMS.items()):
            y = row * (h + 40)
            d.text((14, y + 8), anim.replace('_', ' '), font=font, fill=(226, 190, 110))
            for col, view in enumerate(VIEWS):
                im = Image.fromarray(res[anim, view, f % n], 'RGBA').crop(tuple(int(v) for v in box)).resize((w, h), Image.NEAREST)
                sheet.paste(im, (col * w, y + 40), im)
        sheets.append(sheet)
    sheets[0].save(out, save_all=True, append_images=sheets[1:], duration=110, loop=0)
    print(look, len(res), 'frames, off canvas:', clipped(res))


if __name__ == '__main__':
    main(*sys.argv[1:])
