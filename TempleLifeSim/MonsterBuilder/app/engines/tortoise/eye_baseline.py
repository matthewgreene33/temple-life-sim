"""Regenerate the nine-head Review 17 baseline without changing the generator."""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from generate import build
from tortoise import anatomy as A, paint as P
from tortoise.eyes import EYES


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=Path('eye_baseline'))
    parser.add_argument('--heads', nargs='+', choices=list(A.NATURAL_HEADS), default=list(A.NATURAL_HEADS))
    parser.add_argument('--style', choices=EYES, default='amber_round')
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    rows = []
    samples = []
    colors = np.array([tuple(bytes.fromhex(c)) for c in EYES[args.style].colors.split()])
    for head in args.heads:
        m = build(head=head, neck='beta_sage', legs='balanced', eyes=args.style, wrinkles='ancient', shell='A', scutes='1')
        row = []
        for view, yaw in [('battle', -25), ('side', -90), ('front', 0)]:
            r = P.render(m, yaw, pivot=(120,146), size=(240,205))
            c = r['cap']
            im = Image.fromarray(r['rgba'])
            im.save(args.out / f'{head}_{view}.png')
            h = c['cov'] & np.isin(r['owner'], ['head','jaw','beak','eyes'])
            y, x = np.where(h)
            crop = im.crop((x.min()-3,y.min()-3,x.max()+4,y.max()+4))
            row.append((f'{head} / {view}', crop))
            eye = c['cov'] & (c['grp'] == A.EYE)
            iris = eye & np.any(np.all(r['rgb'][...,None,:] == colors, axis=-1), axis=-1)
            samples.append(dict(head=head, view=view, visible_eye_pixels=int(eye.sum()), iris_color_pixels=int(iris.sum()), eye_border_pixels=int((eye & c['border']).sum())))
        rows.append(row)
    scale = 3
    w = max(155, max(im.width for row in rows for _,im in row)*scale+12)
    h = max(125, max(im.height for row in rows for _,im in row)*scale+22)
    board = Image.new('RGB',(3*w,28+len(rows)*h),(49,57,63))
    d = ImageDraw.Draw(board)
    d.text((6,6), f'Natural heads / {EYES[args.style].title} / Review 17 baseline',fill='white')
    for i,row in enumerate(rows):
        for j,(label,im) in enumerate(row):
            x,y = j*w,28+i*h
            d.text((x+5,y+3),label,fill='white')
            im = im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
            board.paste(im,(x+(w-im.width)//2,y+17),im)
    board.save(args.out/'heads.png')
    (args.out/'metrics.json').write_text(json.dumps(samples,indent=2)+'\n')


if __name__ == '__main__':
    main()
