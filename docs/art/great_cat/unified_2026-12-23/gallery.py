from PIL import Image,ImageDraw,ImageFont
import json
from pathlib import Path
OUT=Path('review')
cfg=json.loads((OUT/'random_configs.json').read_text())
bg=(32,33,45);font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
f=ImageFont.truetype(font,22);s=ImageFont.truetype(font,15);t=ImageFont.truetype(font,18)
def crop(k,v):
 a=Image.open(f'renders/review_{k}_{v}.png').convert('RGBA');return a.crop(a.getbbox())
def place(board,im,center,top,scale=1):
 if scale!=1:im=im.resize((im.width*scale,im.height*scale),0)
 board.paste(im,(center-im.width//2,top),im)
# Two separate sheets sized for easy chat review, each row one cat.
for batch,name in [([k for k in cfg if k.startswith('N')],'Great_Cat_Random_Natural.png'),([k for k in cfg if k.startswith('F')],'Great_Cat_Random_Fantasy.png')]:
 board=Image.new('RGB',(1190,4*270+48),bg);d=ImageDraw.Draw(board)
 for label,cx in [('Battle · 2×',161),('Side · 2×',510),('Down · 1×',804),('Up · 1×',911),('Battle · 1×',1055)]:
  d.text((cx-50,10),label,font=t,fill='white')
 for row,k in enumerate(batch):
  y=48+270*row;c=cfg[k]
  d.text((12,y),k+'   '+c['coat'].replace('_',' ').title()+' / '+c['pattern'].replace('_',' ').title(),font=f,fill='white')
  d.text((13,y+28),f"Skull: {c['head']} • ears: {c['ears']} • mane: {c['mane'].replace('_',' ')} • accessory: {c['accessories'].replace('_',' ')}",font=s,fill='#b9c0cd')
  for v,cx,sc in [('battle',160,2),('profile',510,2),('down',804,1),('up',911,1),('battle',1055,1)]:
   a=crop(k,v);place(board,a,cx,y+57+(183-a.height*sc)//2,sc)
  if row<3:d.line((10,y+265,1180,y+265),fill=(60,61,74))
 board.save(OUT/name)
# Original approved tiger replay vs generator control, native exact review.
a=Image.open('renders/ear_round_battle.png').convert('RGBA');b=Image.open('renders/review_Tiger_profile.png').convert('RGBA')
aa=a.crop(a.getbbox());bb=b.crop(b.getbbox())
board=Image.new('RGB',(610,264),bg);d=ImageDraw.Draw(board);d.text((12,8),'Archived tiger — unchanged SDF replay',font=f,fill='white')
place(board,aa,100,49,2);place(board,bb,400,49,2)
board.save(OUT/'Great_Cat_Tiger_Preserved.png')
# Compact native battle grid for inline fallback.
items=[k for k in cfg if k!='Tiger']
sheet=Image.new('RGB',(4*135,2*120),bg)
for j,k in enumerate(items):
 a=crop(k,'battle');place(sheet,a,135*(j%4)+67,120*(j//4)+10+(100-a.height)//2)
sheet.save(OUT/'Great_Cat_Random_Inline.png',optimize=True)
