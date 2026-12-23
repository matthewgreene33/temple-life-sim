"""Looping previews. Run from the repository root:
python docs/art/tiger/animate.py OUT.gif [anim ...] [--look dressed]"""
import argparse, os, sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from tiger import paint as P  # noqa: E402
from tiger.motion import ANIMS  # noqa: E402
from boards import BG, MUTED, font  # noqa: E402

LOOKS = {
    'plain': dict(marks='king'),
    'lion': dict(species='lion'),
    'cheetah': dict(species='cheetah'),
    'jaguar': dict(species='jaguar'),
    'cougar': dict(species='cougar'),
    'ruby': dict(materials={'coat': 'ruby'}),
    'fire': dict(species='lion', materials={'coat': 'living_flame'}),
    'thunder': dict(materials={'coat': 'thunder'}),
    'dressed': dict(coat='white', belly='white', build='siberian', ruff='siberian', eyes='ice', marks='king', back='banners', neck='bell', guards='bracers'),
    'spirit': dict(coat='black', belly='smoke', materials={'stripes': 'living_flame'}, back='flames', horns='demon', aura='pearl', eyes='topaz'),
}


def loop(path, anims, look='plain', scale=2, facing='battle'):
    """One cell per animation on a shared clock."""
    sets = {a: [Image.fromarray(P.render(P.spec(anim=a, frame=f, **LOOKS[look]), facing), 'RGBA') for f in range(ANIMS[a][0])] for a in anims}
    boxes = [im.getbbox() for frames in sets.values() for im in frames]
    box = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))
    cw, ch = (box[2] - box[0]) * scale + 20, (box[3] - box[1]) * scale + 50
    cols = 1 if len(anims) == 1 else 3 if len(anims) > 4 else 2
    step = 1000 / 24
    ticks = 96                                     # four seconds at 24 ticks a second
    frames = []
    for t in range(0, ticks, 2):
        sheet = Image.new('RGB', (cw * cols, ch * ((len(anims) + cols - 1) // cols)), BG)
        d = ImageDraw.Draw(sheet)
        for i, a in enumerate(anims):
            n, fps = ANIMS[a]
            im = sets[a][int(t * fps / 24) % n].crop(box)
            im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
            x, y = (i % cols) * cw, (i // cols) * ch
            sheet.paste(im, (x + 10, y + 6), im)
            d.text((x + cw // 2, y + ch - 22), a, font=font(24), fill=MUTED, anchor='mm')
        frames.append(sheet)
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=round(step * 2), loop=0)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('out')
    ap.add_argument('anims', nargs='*')
    ap.add_argument('--look', default='plain', choices=LOOKS)
    a = ap.parse_args()
    loop(a.out, a.anims or list(ANIMS), a.look)
