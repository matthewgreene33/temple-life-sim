from PIL import Image,ImageDraw,ImageFont
import numpy as np
from pathlib import Path
from jaw_profiles import PROFILES
OUT=Path('../../../outputs')
bg=(32,33,45)
names=['Natural','Deep chin','Broad chin','Tapered chin']
def im(k,g,v):return Image.open(f'renders/jaw_{k}_{g}_{v}.png').convert('RGBA')
def paste(b,i,x,y):b.paste(i,(x,y),i)
# The detail panel uses native pixels, enlarged by the chat renderer.
b=Image.new('RGB',(144,64),bg)
for c,k in enumerate(PROFILES):
 for row,(v,g,box) in enumerate([('side',0,(70,61,106,93)),('side',36,(70,61,106,93))]):
  paste(b,im(k,g,v).crop(box),c*36,row*32)
q=b.quantize(colors=64); assert np.array_equal(np.asarray(q.convert('RGB')),np.asarray(b)); q.save(OUT/'Great_Cat_Jaw_Inline.png',optimize=True)
# Full creature views plus detail panel.
board=Image.new('RGB',(960,1080),bg);d=ImageDraw.Draw(board)
font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',20)
small=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',15)
for c,(k,n) in enumerate(zip(PROFILES,names)):
 x=c*240
 d.text((x+12,8),n,font=font,fill='white')
 for y,v,g in [(52,'battle',0),(221,'battle',36),(390,'down',0),(622,'up',0)]:
  a=im(k,g,v);a=a.crop(a.getbbox())
  scale=1 if v=='up' else 2
  a=a.resize((a.width*scale,a.height*scale),0)
  paste(board,a,x+(240-a.width)//2,y)
 d.text((x+10,810),'Side • closed / open',font=small,fill='white')
 for j,g in enumerate([0,36]):
  a=im(k,g,'side').crop((69,60,119,102)).resize((100,84),0)
  paste(board,a,x+10+j*110,840)
 d.text((x+10,946),'Native side',font=small,fill='white')
 a=im(k,0,'side');a=a.crop(a.getbbox());paste(board,a,x+12,970)
board.save(OUT/'Great_Cat_Jaw_Profiles.png')



