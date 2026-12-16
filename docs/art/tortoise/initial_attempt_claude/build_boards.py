"""Assemble review boards from the native sprites written by generate.py (nearest-neighbour enlargement only)."""
import glob, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__)); R = os.path.join(HERE, 'renders'); OUT = os.path.join(HERE, 'review'); os.makedirs(OUT, exist_ok=True)
BG, PANEL, INK, DIM = (36,42,47), (49,57,63), (236,230,214), (160,168,170)
def font(n):
    for p in ('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf','DejaVuSans.ttf'):
        try: return ImageFont.truetype(p, n)
        except OSError: pass
    return ImageFont.load_default(n)
CROP = (20, 0, 220, 184); D = sorted(glob.glob(os.path.join(R, '[A-D]_*'))); spr = lambda d, v: Image.open(os.path.join(d, v+'.png'))
name = lambda d: os.path.basename(d)[0]+'  '+os.path.basename(d)[2:].replace('_', ' ')
def panel(im, d, v, x, y, z, crop, label):
    s = spr(d, v).crop(crop); s = s.resize((s.width*z, s.height*z), 0); dr = ImageDraw.Draw(im); dr.rectangle((x, y, x+s.width, y+s.height), fill=PANEL); im.paste(s, (x, y), s); dr.text((x+14, y+10), label, font=font(24), fill=INK)
z = 3; c = (22, 24, 218, 172); w, h = (c[2]-c[0])*z, (c[3]-c[1])*z; im = Image.new('RGB', (w*2+48, h*2+48), BG)
for i, d in enumerate(D): panel(im, d, 'battle', 16+(i%2)*(w+16), 16+(i//2)*(h+16), z, c, name(d))
im.save(os.path.join(OUT, '1_comparison_battle_angle.png'))
for i, d in enumerate(D):
    c = (14, 0 if i==1 else 18, 226, 176); w, h = (c[2]-c[0])*z, (c[3]-c[1])*z; im = Image.new('RGB', (w*2+48, h*2+48+56), BG); ImageDraw.Draw(im).text((20, 14), name(d), font=font(32), fill=INK)
    for j, v in enumerate(('down','left','right','up')): panel(im, d, v, 16+(j%2)*(w+16), 72+(j//2)*(h+16), z, c, v.capitalize())
    im.save(os.path.join(OUT, f'{i+2}_{os.path.basename(d)}_facings.png'))
# scale: the approved Mantis engine is run live, at the same camera and pixel density
sys.path.insert(0, os.path.join(HERE, '..', '..', 'mantis', 'restored'))
try:
    from mantis import generator as G
    m = lambda y: Image.fromarray(G.rgba(G.render(G.Spec(material='natural', yaw=y))))
    W = 5*200; im = Image.new('RGB', (W, 2*190), PANEL)
    for r, (v, y) in enumerate((('battle',-25),('left',-90))):
        for k, s in enumerate([m(y)]+[spr(d, v) for d in D]): s = s.crop((14 if r else 20, 0, 230, 186)); im.paste(s, (k*200-(8 if r else 0), r*190), s)
    im.resize((W*2, 760), 0).save(os.path.join(OUT, '6_scale_with_mantis_2x.png')); im.save(os.path.join(OUT, '6_scale_with_mantis_1x.png'))
except ImportError: print('Mantis engine not beside this folder: scale board skipped')
