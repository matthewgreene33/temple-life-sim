from PIL import Image,ImageDraw,ImageFont
import numpy as np
from pathlib import Path
from ear_profiles import PROFILES
OUT=Path('../../../outputs')
bg=(32,33,45)
names=['Rounded','Compact','Broad','Pointed','Swept','Tufted']
def im(k,v):return Image.open(f'renders/ear_{k}_{v}.png').convert('RGBA')
def paste(b,i,x,y):b.paste(i,(x,y),i)
# Head crops at actual native resolution, with identical crop coordinates.
boxes={'front_detail':(129,51,167,87),'side_detail':(70,43,108,79)}
b=Image.new('RGB',(228,72),bg)
for c,k in enumerate(PROFILES):
 for row,v in enumerate(boxes):
  paste(b,im(k,v).crop(boxes[v]),c*38,row*36)
q=b.quantize(colors=64);assert np.array_equal(np.asarray(q.convert('RGB')),np.asarray(b));q.save(OUT/'Great_Cat_Ears_Inline.png',optimize=True)
# Three by two portrait layout, each cell has whole cat plus front/side/rear/down.
board=Image.new('RGB',(1110,1230),bg);d=ImageDraw.Draw(board)
font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',22)
small=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',15)
for i,(k,n) in enumerate(zip(PROFILES,names)):
 x=(i%3)*370;y=(i//3)*615
 d.text((x+12,y+8),str(i+1)+'. '+n,font=font,fill='white')
 for c,v in enumerate(boxes):
  a=im(k,v).crop(boxes[v]).resize((152,144),0)
  paste(board,a,x+24+170*c,y+40)
 for c,v in enumerate(('battle','down','up')):
  a=im(k,v);a=a.crop(a.getbbox());scale=2 if v=='battle' else 1
  a=a.resize((a.width*scale,a.height*scale),0)
  centers=[88,226,312]
  paste(board,a,x+centers[c]-a.width//2,y+210)
  d.text((x+centers[c]-20,y+393),v.title(),font=small,fill='white')
 a=im(k,'side');a=a.crop(a.getbbox()).resize((im(k,'side').crop(im(k,'side').getbbox()).width*2,im(k,'side').crop(im(k,'side').getbbox()).height*2),0)
 paste(board,a,x+(370-a.width)//2,y+427)
board.save(OUT/'Great_Cat_Ears_Comparison.png')

