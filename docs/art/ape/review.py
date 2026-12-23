"""Review boards for the Ape base. Run from the repository root: python docs/art/ape/review.py"""
import os, sys
from dataclasses import replace

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ape import generator as G  # noqa: E402


def font(size, bold=False):
    try:
        return ImageFont.truetype(f'/usr/share/fonts/truetype/dejavu/DejaVuSans{"-Bold" if bold else ""}.ttf', size)
    except OSError:
        return ImageFont.load_default(size)


def board(path, title, sections, cols=3, cw=360, ch=400):
    """sections: [(heading, [(label, rgba), ...])], 2x nearest, phone width."""
    height = 80 + sum(56 + ch * ((len(c) + cols - 1) // cols) for _, c in sections)
    out = Image.new('RGB', (cw * cols, height), (49, 57, 63))
    d = ImageDraw.Draw(out)
    d.text((20, 18), title, font=font(40, True), fill=(242, 236, 220))
    y = 80
    for heading, cells in sections:
        d.line((0, y, cw * cols, y), fill=(90, 100, 106), width=3)
        d.text((20, y + 12), heading, font=font(30, True), fill=(226, 190, 110))
        y += 56
        for i, (label, rgba) in enumerate(cells):
            x0, y0 = (i % cols) * cw, y + (i // cols) * ch
            im = Image.fromarray(rgba, 'RGBA')
            box = im.getbbox()
            im = im.crop(box)
            k = 2 if im.width * 2 <= cw - 8 and im.height * 2 <= ch - 44 else 1
            im = im.resize((im.width * k, im.height * k), Image.NEAREST)
            out.paste(im, (x0 + (cw - im.width) // 2, y0 + ch - 44 - im.height), im)
            d.text((x0 + cw // 2, y0 + ch - 22), label, font=font(24), fill=(190, 196, 196), anchor='mm')
        y += ch * ((len(cells) + cols - 1) // cols)
    out.save(path)


def base_only(out):
    base = G.Spec(pose='stand', coat_colour='russet', skin_colour='tan')
    R = G.render
    board(os.path.join(out, 'base_only.png'), 'THE BARE BASE', [
        ('All the way round', [(n, R(base, f)) for n, f in (('front', 'down'), ('battle', 'battle'), ('left', 'left'), ('right', 'right'), ('back', 'up'))]),
        ('3 body shapes', [(b, R(replace(base, body=b))) for b in ('lean', 'brute', 'gibbon')]),
        ('Stances', [(p, R(replace(base, pose=p))) for p in ('guard', 'crane', 'horse')])])


def main():
    out = os.path.join(HERE, 'review')
    os.makedirs(out, exist_ok=True)
    base_only(out)
    R = G.render
    base = G.PRESETS['old_master']
    plain = G.Spec(pose='guard', coat_colour='russet', skin_colour='tan')
    bodies = [(b, R(replace(plain, body=b))) for b in ('lean', 'brute', 'gibbon')]
    poses = [(p, R(replace(plain, pose=p))) for p in ('stand', 'guard', 'crane', 'horse', 'crouch', 'knuckle')]
    facings = [(f, R(base, f)) for f in ('down', 'left', 'up')]
    acc = G.Spec(pose='stand', coat_colour='black', skin_colour='red')
    pieces = [('headband', {'head': 'headband'}), ('beads', {'neck': 'beads'}), ('sash', {'waist': 'sash'}),
              ('iron rings', {'wrists': 'iron_rings'}), ('gourd', {'back': 'gourd'}), ('staff', {'weapon': 'staff'}),
              ('jian', {'weapon': 'jian'}), ('fangs', {'mouth': 'fangs'}), ('everything', {
                  'head': 'headband', 'neck': 'beads', 'waist': 'sash', 'wrists': 'iron_rings', 'weapon': 'staff', 'mouth': 'fangs'})]
    parts = [(n, R(replace(acc, **k), 'left' if n == 'gourd' else 'battle')) for n, k in pieces]
    board(os.path.join(out, 'base.png'), 'APE BASE', [
        ('3 body shapes, same pose', bodies), ('Any body can take any stance', poses),
        ('Turns all the way round', facings), ('Accessory slots (first test pieces)', parts)])
    thief = G.PRESETS['sword_thief']
    mats = []
    for m in ('jade', 'gold', 'ruby', 'sapphire', 'silver', 'bronze', 'stone_slab', 'pure_ice', 'living_flame',
              'living_ink', 'living_wood', 'living_bone', 'heartless', 'ghost', 'thunder'):
        mats.append((m.replace('_', ' '), R(replace(base, materials={'coat': m}))))
    mixed = [('jade skin', R(replace(G.PRESETS['mountain_brute'], materials={'skin': 'jade'}))),
             ('gold mane', R(replace(thief, materials={'mane': 'gold', 'cloth': 'blue_cloth'}))),
             ('ruby blade', R(replace(thief, materials={'blade': 'ruby', 'cloth': 'blue_cloth'})))]
    board(os.path.join(out, 'materials.png'), 'UNIVERSAL MATERIALS', [('Whole coat', mats), ('One part at a time', mixed)])
    S = G.Spec
    real = [
        ('silverback', S(body='brute', pose='knuckle', coat_colour='black', skin_colour='slate', crest='ridge', saddle='silverback', plate='breastbone')),
        ('orangutan', S(body='lean', pose='guard', coat_colour='russet', skin_colour='tan', cheeks='pads', face_hair='ring')),
        ('snub-nosed', S(body='lean', pose='horse', coat_colour='gold', skin_colour='blue', nose='snub', crest='tuft', tail='long')),
        ('tamarin', S(body='gibbon', pose='crouch', coat_colour='black', skin_colour='slate', face_hair='moustache', tail='long')),
        ('proboscis', S(body='lean', pose='guard', coat_colour='russet', skin_colour='pink', nose='long', tail='long')),
        ('gibbon', S(body='gibbon', pose='crane', coat_colour='gold', skin_colour='slate', face_hair='ring'))]
    wild = [
        ('living fire, sapphire eyes', S(body='brute', pose='horse', skin_colour='slate', aura='flame_mane', crest='ridge',
                                        materials={'coat': 'living_flame', 'eye': 'sapphire'})),
        ('four-armed jade', S(body='lean', pose='crane', limbs='four_arms', waist='sash', materials={'coat': 'jade', 'eye': 'gold'})),
        ('horned ink, three eyes', S(body='gibbon', pose='guard', horns='curved', extra_eye='third', tail='long',
                                     materials={'coat': 'living_ink', 'eye': 'ruby'})),
        ('ghost abbot', S(body='lean', pose='guard', face_hair='elder_beard', neck='beads', weapon='staff', materials={'coat': 'ghost', 'eye': 'sapphire'}))]
    board(os.path.join(out, 'natural_and_wild.png'), 'NATURAL APES',
          [('Based on real apes and monkeys', [(n, R(s)) for n, s in real])])
    board(os.path.join(out, 'supernatural.png'), 'SUPERNATURAL', [('Same base, same slots', [(n, R(s)) for n, s in wild])], cols=2, cw=540, ch=520)
    os.replace(os.path.join(out, 'natural_and_wild.png'), os.path.join(out, 'natural.png'))


if __name__ == '__main__':
    main()
