"""Replay material-only variants against one real recovered SDF ray-hit cache.
No raster repaint: per-ray world hit, owner, original normals, original SDF AO.
"""
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import dataclasses,json
from pathlib import Path
from catalog import Cat,layers
import cat_builder as B
import tiger_review as T
import materials as M
from surface_polish import light_samples
OUT=Path('review');OUT.mkdir(exist_ok=True)
c=Cat();p=B.pose(c);code='_unified';s,h,R,line=B.assemble(c,p);T.POSES[code]=p
A,n=s.packed();raw=np.load('renders/recover_test.npz')
assert all(np.allclose(A[k],raw['primitives'][k],atol=1e-12) for k in A.dtype.names)
hit=raw['hit'].reshape(-1).astype(bool);i=np.flatnonzero(hit);depth=raw['depth'].reshape(-1);nw=raw['normal'].reshape(-1,3)[i];owners=np.array(s.owner)[raw['owner'].reshape(-1)[i]]
W,H=T.W,T.H;xx=i//4%W;yy=i//4//W;sub=i%4;rt,up,fwd=T.camera(25,18)
P=((xx+((sub&1)+.5)/2-T.PIVOT[0])/T.SCALE)[:,None]*rt+((T.PIVOT[1]-yy-((sub>>1)+.5)/2)/T.SCALE)[:,None]*up+(depth[i]-400)[:,None]*fwd
nc=np.stack([nw@rt,nw@up,-nw@fwd],axis=1);L=np.array([-.42,.80,.46]);L/=np.linalg.norm(L)
# AO and lighting from real geometry; reuse when pigment only changes.
base=light_samples(A,n,P,nw,nc,L,np.zeros(len(i)),np.zeros(len(i),int),owners)
mask=hit.reshape(H,W,4).sum(axis=2)>=2
pm=np.pad(mask,1);edge=mask&~(pm[:-2,1:-1]&pm[2:,1:-1]&pm[1:-1,:-2]&pm[1:-1,2:])
def render(c):
 idx,fur=M.paint(P,nw,owners,s,h,R,line,code,c);light=np.clip(base+fur*.70,0,.999);sh=np.floor(light*6).astype(int)
 sh[idx==5]=np.maximum(sh[idx==5],3);sh[idx==7]=np.minimum(sh[idx==7],4)
 idx,sh=M.shade(P,nw,owners,s,h,R,line,code,idx,sh,light,c,(rt,up,fwd))
 vals=np.zeros(len(hit),int);vals[i]=1+idx*6+sh
 samples=vals.reshape(H,W,4);best=np.zeros((H,W),int);votes=np.zeros((H,W),int);bd=np.full((H,W),np.inf);d=depth.reshape(H,W,4)
 for j in range(4):
  a=samples[:,:,j];count=(samples==a[:,:,None]).sum(axis=2);take=(a>0)&((count>votes)|((count==votes)&(d[:,:,j]<bd)));best[take]=a[take];votes[take]=count[take];bd[take]=d[:,:,j][take]
 palette=M.palette(c).reshape(-1,3);rgba=np.zeros((H,W,4),np.uint8);rgba[mask,:3]=palette[best[mask]-1];rgba[mask,3]=255
 enamel=mask&((best-1)//6==5);rgba[edge&~enamel,:3]=[13,14,19];rgba[edge&enamel,:3]=palette[5*6+3]
 im=Image.fromarray(rgba);return im.crop(im.getbbox())
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16)
for field in ('coat','pattern','pattern_material','face','tail_markings','fur'):
 opts=layers()[field];cols=5;rows=(len(opts)+cols-1)//cols
 sheet=Image.new('RGB',(cols*200,rows*215),(32,33,45));d=ImageDraw.Draw(sheet)
 for j,o in enumerate(opts):
  a=render(dataclasses.replace(c,**{field:o}));a.save(OUT/f'material_{field}_{o}.png')
  b=a.resize((a.width*2,a.height*2),0);x=j%cols*200;y=j//cols*215
  d.text((x+8,y+5),o.replace('_',' '),font=font,fill='white');sheet.paste(b,(x+(200-b.width)//2,y+35),b)
 sheet.save(OUT/f'Layer_{field}.png');print(field,len(opts),flush=True)
