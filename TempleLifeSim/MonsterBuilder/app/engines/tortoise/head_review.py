from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json,hashlib
from generate import build
from tortoise.heads import NATURAL_HEADS
from tortoise import paint as P
OUT=Path('head_review_06');OUT.mkdir(exist_ok=True)
ids=list(NATURAL_HEADS); labels={id:chr(65+i)+'  '+f['title'] for i,(id,f) in enumerate(NATURAL_HEADS.items())}; labels['current']='Original head'
views={'battle':-25,'side':-90,'front':0}
common=dict(neck='beta_sage',wrinkles='none',shell='A',scutes='10')
gems=dict(zip(ids,['jade','ruby','sapphire','amethyst','amber','aquamarine','garnet','topaz','obsidian']))
checks={}
for id in ids:
 for v,yaw in views.items():
  p=P.render(build(head=id,shell_material=gems[id],**common),yaw,pivot=(140,153),size=(280,210)); a=p['rgba']; Image.fromarray(a).save(OUT/f'{id}_{v}.png'); cov=p['cap']['cov']; eyes=cov&(p['owner']=='eyes'); ys,xs=np.where(cov); assert xs.min()>0 and ys.min()>0 and xs.max()<279 and ys.max()<209
  h=cov & np.isin(p['owner'],['head','jaw','beak','eyes']); yy,xx=np.where(h); box=[int(xx.min())-3,int(yy.min())-3,int(xx.max())+4,int(yy.max())+4]; Image.fromarray(a).crop(box).save(OUT/f'{id}_{v}_head.png')
  rgb=p['rgb']; checks[id+'/'+v]={'eye_pixels':int(eyes.sum()),'iris_pixels':int((eyes&(rgb==P.EYEC['iris']).all(-1)).sum()),'pupil_pixels':int((eyes&(rgb==P.EYEC['pupil']).all(-1)).sum()),'hash':hashlib.sha256(a.tobytes()).hexdigest()}
 print(id,flush=True)
F=lambda n,b=False:ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if b else '')+'.ttf',n)
def board(ids,v,scale,filename,heads=False):
 imgs=[Image.open(OUT/(f'{id}_{v}'+('_head' if heads else '')+'.png')) for id in ids]; gap=12; cols=3 if heads or scale==1 else 2
 if heads: cw=max(im.width for im in imgs)*scale;ch=max(im.height for im in imgs)*scale
 else:
  bs=[im.getbbox() for im in imgs];crop=(min(b[0] for b in bs)-3,min(b[1] for b in bs)-3,max(b[2] for b in bs)+3,max(b[3] for b in bs)+3);cw,ch=(crop[2]-crop[0])*scale,(crop[3]-crop[1])*scale
 cell=max(cw,170);rh=ch+32;rows=(len(ids)+cols-1)//cols; im=Image.new('RGB',(cols*cell+(cols+1)*gap,45+rows*rh+gap),(49,57,63));d=ImageDraw.Draw(im);d.text((12,10),f'NATURAL HEADS / {v.upper()} / {scale}x',font=F(19,True),fill=(235,234,224))
 for i,(id,s) in enumerate(zip(ids,imgs)):
  x=gap+(i%cols)*(cell+gap);y=45+(i//cols)*rh;d.text((x,y),labels[id],font=F(15 if scale>1 else 11,True),fill=(235,234,224));s=s if heads else s.crop(crop);s=s.resize((s.width*scale,s.height*scale),Image.Resampling.NEAREST);im.paste(s,(x+(cell-s.width)//2,y+25+(ch-s.height)//2),s)
 im.save(OUT/filename)
for v in views:
 board(ids,v,5,f'heads_{v}.png',True)
 if v!='front':
  board(ids[:4],v,2,f'full_{v}_1.png');board(ids[4:],v,2,f'full_{v}_2.png')
board(ids,'battle',1,'native.png')
(OUT/'checks.json').write_text(json.dumps(checks,indent=2))
