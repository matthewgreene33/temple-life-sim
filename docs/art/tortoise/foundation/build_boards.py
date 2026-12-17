"""Review boards from native sprites; nearest-neighbour enlargement only."""
import os
from PIL import Image, ImageDraw, ImageFont
from tortoise import anatomy as A, engine as N
from generate import spec
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, 'review'); os.makedirs(OUT, exist_ok=True)
BG, PANEL, INK = (36,42,47), (49,57,63), (236,230,214); R = lambda d, v: Image.open(os.path.join(HERE, 'renders', d, v+'.png'))
def font(n):
    try: return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', n)
    except OSError: return ImageFont.load_default(n)
def board(cells, cols, path, z=3):
    """cells: (sprite, crop box, label)"""
    w, h = [(cells[0][1][i+2]-cells[0][1][i])*z for i in (0,1)]; rows = -(-len(cells)//cols); im = Image.new('RGB', (cols*(w+16)+16, rows*(h+16)+16), BG); dr = ImageDraw.Draw(im)
    for i, (s, c, t) in enumerate(cells):
        x, y = 16+(i%cols)*(w+16), 16+(i//cols)*(h+16); s = s.crop(c).resize((w, h), 0); dr.rectangle((x, y, x+w, y+h), fill=PANEL); im.paste(s, (x, y), s); dr.text((x+14, y+10), t, font=font(24), fill=INK)
    im.save(os.path.join(OUT, path))
B = (18,30,226,172); SH = (('scutes_on_rim_on','Scutes on, rim on'),('scutes_on_rim_off','Scutes on, rim off'),('scutes_off_rim_on','Scutes off, rim on'),('smooth','Both off: smooth shell'))
board([(R('shell/'+d, v), B, t if v == 'battle' else '') for d, t in SH for v in ('battle','left')], 2, '1_shell_switches.png')
board([(R('shell/smooth', v), B, 'Smooth: '+v.capitalize()) for v in ('down','left','right','up')], 2, '2_smooth_shell_facings.png')
board([(R(d, 'left'), (10,30,230,172), t) for d, t in (('shell/smooth','A  Mountain Elder'),('underlying/B_smooth','B  Saddleback Sage'),('underlying/C_smooth','C  Stone Bastion'),('underlying/D_smooth','D  Ridgeback Ancient'))], 2, '3_underlying_shells_all_four.png')
HD = (('shell/scutes_on_rim_on','current','Current'),('head/elder','elder','1  Elder'),('head/sage','sage','2  Sage'),('head/guardian','guardian','3  Guardian'))
hp = A.build(spec())['frames']['head'].at((0,0,3))
def hbox(v):
    y = N.FACINGS[v]; c = N.S3.Camera(N.W, N.H, N.PIVOT, yaw=y, pitch=N.PITCH, scale=N.SCALE).to_cam(hp); x, y = int(N.PIVOT[0]+c[0]*N.SCALE), int(N.PIVOT[1]-c[1]*N.SCALE); return (x-23, y-19, x+23, y+17)
board([(R(d, v), hbox(v), t if v == 'battle' else '') for d, _, t in HD for v in ('battle','left','down')], 3, '4_heads_close.png', 9)
board([(R(d, v), B, t if v == 'battle' else '') for d, _, t in HD for v in ('battle','left')], 2, '5_heads_on_body.png')
