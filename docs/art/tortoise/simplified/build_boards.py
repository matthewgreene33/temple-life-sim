"""Review boards from native sprites; nearest-neighbour enlargement only."""
import glob, os, sys
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, 'review'); os.makedirs(OUT, exist_ok=True); sys.path.insert(0, os.path.join(HERE, '..', '..', 'mantis', 'restored'))
from mantis import generator as G
BG, PANEL, INK = (36,42,47), (49,57,63), (236,230,214)
def font(n):
    try: return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', n)
    except OSError: return ImageFont.load_default(n)
new = sorted(glob.glob(os.path.join(HERE, 'renders', '[A-D]_*'))); old = [os.path.join(HERE, '..', 'initial_attempt_claude', 'renders', os.path.basename(d)) for d in new]
spr = lambda d, v: Image.open(os.path.join(d, v+'.png')); man = lambda y: Image.fromarray(G.rgba(G.render(G.Spec(material='natural', yaw=y))))
def board(cells, cols, path, c=(18,24,226,172), z=3):
    w, h = (c[2]-c[0])*z, (c[3]-c[1])*z; rows = -(-len(cells)//cols); im = Image.new('RGB', (cols*(w+16)+16, rows*(h+16)+16), BG); dr = ImageDraw.Draw(im)
    for i, (s, t) in enumerate(cells):
        x, y = 16+(i%cols)*(w+16), 16+(i//cols)*(h+16); s = s.crop(c).resize((w, h), 0); dr.rectangle((x, y, x+w, y+h), fill=PANEL); im.paste(s, (x, y), s); dr.text((x+14, y+10), t, font=font(24), fill=INK)
    im.save(os.path.join(OUT, path))
name = lambda d: os.path.basename(d)[0]+'  '+os.path.basename(d)[2:].replace('_', ' ')
board([c for v, y in (('battle',-25),('left',-90)) for c in ((spr(old[0],v),'Initial attempt'),(spr(new[0],v),'Simplified'),(man(y),'Mantis (approved)'))], 3, '1_before_after_mantis.png')
board([(spr(new[0],v), 'A simplified: '+v.capitalize()) for v in ('down','left','right','up')], 2, '2_A_simplified_facings.png')
board([(spr(d,'battle'), name(d)) for d in new], 2, '3_all_four_simplified.png')
