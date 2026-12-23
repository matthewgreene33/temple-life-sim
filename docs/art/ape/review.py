"""Phone-sized review board. Run from the repository root: python docs/art/ape/review.py"""
import os, sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ape import paint as P  # noqa: E402
import generate as TG  # noqa: E402  (the Tortoise, on the path through ape)
from tortoise import paint as TP  # noqa: E402

W = 1080


def sprite(rgba, k):
    im = Image.fromarray(rgba, 'RGBA')
    im = im.crop(im.getbbox())
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def font(size):
    try:
        return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', size)
    except OSError:
        return ImageFont.load_default(size)


def main():
    out = os.path.join(HERE, 'review')
    os.makedirs(out, exist_ok=True)
    tortoise = TP.render(TG.build(head='bighead', legs='titan', claws='natural'), -25)['rgba']
    rows = [('Battle view', [sprite(P.render('rest', 'battle'), 5)]),
            ('Side and front', [sprite(P.render('rest', 'left'), 3), sprite(P.render('rest', 'down'), 3)]),
            ('Up in a stance', [sprite(P.render('guard', 'battle'), 3), sprite(P.render('guard', 'left'), 3)]),
            ('Beside the Tortoise, same pixel size', [sprite(P.render('rest', 'battle'), 3), sprite(tortoise, 3)])]
    heights = [max(s.height for s in r) + 110 for _, r in rows]
    board = Image.new('RGB', (W, sum(heights)), (49, 57, 63))
    d = ImageDraw.Draw(board)
    y = 0
    for (title, sprites), h in zip(rows, heights):
        d.text((24, y + 20), title, font=font(34), fill=(226, 190, 110))
        cell = W // len(sprites)
        for i, s in enumerate(sprites):
            board.paste(s, (i * cell + (cell - s.width) // 2, y + h - 24 - s.height), s)
        y += h
    board.save(os.path.join(out, 'foundation.png'))


if __name__ == '__main__':
    main()
