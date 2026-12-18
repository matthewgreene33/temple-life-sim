"""Fresh actual SDF render comparison, reference pixels never enter model."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from threadpoolctl import threadpool_limits
from beast_mantis import render_part,W,H
import mantis_anatomy as A
import mantis_head_fit as F
from fit_head_geometry import target,VIEWS,BG,SKIN,EYE
from concurrent.futures import ProcessPoolExecutor
DEST=Path('../review/head_fit');DEST.mkdir(exist_ok=True)
# Use the original review board palette on both new and older geometry.
P=np.array([(0,0,0),*SKIN]);Q=np.array([(0,0,0),(61,16,11),(118,83,37),(156,129,56),(185,166,71),(215,198,88),(244,225,105)])
def draw_parts(parts,yaw):
 rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf);lab=np.zeros((H,W),np.uint8)
 for k,ps in parts.items():
  for p in ps:p.shade=None;p.fixed=None
  idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep);rgb[m]=(Q if k=='eyes' else P)[idx[m]];dep[m]=d[m];lab[m]=2 if k=='eyes' else 1
 return rgb,lab

def run(name):
 out=[];scores=[[],[]]
 with threadpool_limits(limits=1):
  for yaw,(_,_,t,(x0,y0,x1,y1),ref) in zip(VIEWS,target(name)):
   old,om=draw_parts(A.head_parts(name,'compound','classic','classic','idle',0),yaw)
   new,nm=draw_parts(F.head_parts(name,'compound','classic','classic','idle',0,review_gold=True),yaw)
   for i,m in enumerate([om,nm]):
    pred=m[y0:y1,x0:x1].ravel();scores[i].append((np.sum((pred>0)&(t>0)),np.sum((pred>0)|(t>0)),np.sum((pred==2)&(t==2)),np.sum((pred==2)|(t==2))))
   out.append([ref,old,new])
 print(name,[(round(sum(x[0] for x in s)/sum(x[1] for x in s),3),round(sum(x[2] for x in s)/sum(x[3] for x in s),3)) for s in scores],flush=True)
 return name,np.array(out),scores

def board(group,filename):
 font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';f=ImageFont.truetype(font,17);b=ImageFont.truetype(bold,24)
 # same head crop across each view in each row; native 3x, original order.
 cw,ch=180,205;left=170;im=Image.new('RGB',(left+4*cw+12,75+len(group)*(38+3*ch)),(31,38,41));d=ImageDraw.Draw(im)
 d.text((14,8),'MANTIS / REFERENCE-FITTED HEADS',font=b,fill=(242,240,223));d.text((14,38),'Original target vs rejected geometry vs candidate | 3x native pixels',font=f,fill=(180,192,193))
 for i,(name,arr,scores) in enumerate(group):
  top=75+i*(38+3*ch);d.text((14,top),name.title(),font=b,fill=(242,240,223))
  for j,view in enumerate(['Front','Left','Right','Rear']):
   x=left+j*cw;d.text((x+3,top+4),view,font=f,fill=(180,192,193));mask=np.any(arr[j]!=BG,axis=-1).any(axis=0);yy,xx=np.where(mask);cx=int((xx.min()+xx.max())/2);cy=int((yy.min()+yy.max())/2);crop=(cx-29,cy-32,cx+29,cy+32)
   for k in range(3):
    y=top+34+k*ch;d.rounded_rectangle((x,y,x+cw-4,y+ch-5),7,fill=BG);tile=Image.fromarray(arr[j,k]).crop(crop).resize((174,192),Image.Resampling.NEAREST);im.paste(tile,(x+1,y+4))
  for k,l in enumerate(['Original','Rejected fit','New fit']):
   d.text((14,top+34+k*ch+70),l,font=f,fill=(242,240,223))
 im.save(filename)
if __name__=='__main__':
 with ProcessPoolExecutor(max_workers=5) as e:rows=list(e.map(run,list(F.FITTED)))
 for i in range(0,len(rows),2):board(rows[i:i+2],DEST/f'comparison_{i//2+1}.png')
 np.savez_compressed(DEST/'native.npz',**{n:a for n,a,s in rows})
