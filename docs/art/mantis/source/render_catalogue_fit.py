"""Render candidate anatomy on the original shared pose, without reference pixels."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from threadpoolctl import threadpool_limits
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import mantis_catalogue_fit as F
import mantis_anatomy as A
import mantis_head_fit as Hf
from beast_mantis import render_part,W,H
from mantis_compound_study import BG,GREEN,GOLD
DEST=Path(__file__).resolve().parents[1]/'review/catalogue_fit';DEST.mkdir(parents=True,exist_ok=True)
NAMES={'jaw':tuple(A.JAW_PATHS),'antenna':A.ANTENNAE,'scythe':A.SCYTHES,'eye':tuple(A.EYES)}
Y=(0,90,-90,180)
DEFAULT=dict(head='classic',eye='compound',jaw='classic',antenna='classic',scythe='classic')
STEEL=[(0,0,0),(33,43,51),(72,88,100),(110,132,145),(158,184,196),(202,221,225),(247,255,255)]
JAW=[(0,0,0),(52,26,23),(108,92,61),(134,120,78),(159,150,96),(184,177,114),(210,201,133)]
def run(job):
 family,y=job;out=[]
 with threadpool_limits(limits=1):
  base=F.model(**DEFAULT);cache={k:render_part(k,p,y) for k,p in base.items()}
  for choice in NAMES[family]:
   cfg={**DEFAULT,family:choice};p=F.model(**cfg);rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf);owner=np.zeros((H,W),bool)
   for k,ps in p.items():
    changed=(k=={'jaw':'mandibles','antenna':'antennae','eye':'eyes'}.get(family)) or (family=='scythe' and k.startswith('arm_'))
    idx,n,d=render_part(k,ps,y) if changed or k not in cache else cache[k]
    pal=F.eye_palette(cfg['eye']) if k=='eyes' else np.asarray(STEEL if k.endswith('_steel') else GOLD if k.endswith('_grip') else JAW if k=='mandibles' else GREEN)
    m=(idx>0)&(d<dep);rgb[m]=pal[idx[m]];dep[m]=d[m];owner[m]=changed
   out.append((rgb,owner))
 return out

def board(family,arr,start,stop):
 font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';f=ImageFont.truetype(font,14);b=ImageFont.truetype(bold,19)
 crop=(65,45,175,145) if family=='scythe' else (85,25,155,100) if family=='antenna' else (99,62,141,105)
 x0,y0,x1,y1=crop;s=3 if family in ('scythe','antenna') else 5
 cw=(x1-x0)*s+8;ch=(y1-y0)*s+9
 im=Image.new('RGB',(4*cw+16,80+(stop-start)*(ch+40)),(31,38,41));d=ImageDraw.Draw(im)
 d.text((12,8),'MANTIS / '+family.upper()+' FIT',font=ImageFont.truetype(bold,24),fill=(242,240,223));d.text((12,39),'New reference-fitted candidates • actual SDF renders',font=f,fill=(180,192,193))
 for j,i in enumerate(range(start,stop)):
  yy=72+j*(ch+40);d.text((12,yy),NAMES[family][i].replace('_',' ').title(),font=b,fill=(242,240,223))
  for k,y in enumerate(Y):
   x=8+k*cw;d.text((x+3,yy+22),['Front','Right','Left','Rear'][k],font=f,fill=(180,192,193))
   tile=Image.fromarray(arr[k][i][0][y0:y1,x0:x1]).resize(((x1-x0)*s,(y1-y0)*s),Image.Resampling.NEAREST);im.paste(tile,(x,yy+40))
 im.save(DEST/f'{family}_{start//4+1}.png')
if __name__=='__main__':
 import sys
 for family in sys.argv[1:] or NAMES:
  with ProcessPoolExecutor(max_workers=4) as e:arr=list(e.map(run,[(family,y) for y in Y]))
  np.savez_compressed(DEST/f'{family}.npz',rgb=np.array([[v[0] for v in row] for row in arr]),masks=np.array([[v[1] for v in row] for row in arr]))
  for i in range(0,len(NAMES[family]),4):board(family,arr,i,min(i+4,len(NAMES[family])))
  print(family,'done',flush=True)
