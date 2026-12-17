"""First cross-catalogue fit: shared pose-local geometry, not reference textures."""
import sys
sys.path.insert(0,'/tmp')
from fit_review import *
import mantis_anatomy as A
from mantis_head_fit import head_parts
from concurrent.futures import ProcessPoolExecutor
import json
from numba import njit
NAMES={'jaw':list(A.JAW_PATHS),'antenna':list(A.ANTENNAE)[:7],'scythe':list(A.SCYTHES)[:7]}
def pack(p,label):
 if p.kind=='cone':
  a,b,ra,rb=p.args;return [1,label,*a,ra,0,0,*b,rb]
 c,r=p.args;return [0,label,*c,*r,0,0,0,0]
def build(family,name):
 p=head_parts('classic','compound','classic','classic',review_gold=True)
 if family=='jaw':
  p['mandibles']=head_parts('classic','compound',name,'classic',review_gold=True)['mandibles'];key='mandibles';o=v(0,43,18)
 elif family=='antenna':
  p['antennae']=head_parts('classic','compound','classic',name,review_gold=True)['antennae'];key='antennae';o=v(0,49,15.25)
 else:
  p=A.model(scythe=name);key='arm';o=p['arm_left'][2].args[1]
 fixed=[]; moving=[]
 for k,ps in p.items():
  if family=='scythe' and k.startswith('arm_'):
   fixed.extend(pack(pr,1) for pr in ps[:3]);moving.extend(pack(pr,1) for pr in ps[3:]);continue
  if k==key:moving.extend(pack(pr,1) for pr in ps)
  else:fixed.extend(pack(pr,2) for pr in ps)
 return np.array(fixed,float),np.array(moving,float),o
@njit(cache=True)
def change(pr,o,q):
 out=pr.copy()
 for k in range(len(out)):
  p=out[k];s=1. if p[2]>=0 else -1.;root=o.copy();root[0]*=s
  for a in (2,8):
   if a==8 and p[0]!=1:continue
   x=(p[a]-root[0])*s;y=p[a+1]-root[1];z=p[a+2]-root[2]
   p[a]=root[0]+s*(x*q[0]+q[4]*y);p[a+1]=root[1]+y*q[1];p[a+2]=root[2]+z*q[2]+q[5]*y
  if p[0]==1:p[5]*=q[3];p[11]*=q[3]
  else:p[5:8]*=q[3]
 return out

def fit(job):
 family,name=job;idx=NAMES[family].index(name);fixed,moving,o=build(family,name);ts=[]
 for yaw,(_,target,_,_) in zip(Y,load_panel(family,idx)):
  yy,xx=np.where(target);x0=max(0,xx.min()-5);x1=min(W,xx.max()+6);y0=max(0,yy.min()-5);y1=min(H,yy.max()+6)
  if family=='antenna':y1=82 if yaw==0 else 74
  cam=Camera(W,H,(120,138),yaw=yaw,pitch=24,scale=1.4,ss=1);y,x=np.mgrid[y0:y1,x0:x1];cx=(x.ravel()+.5-120)/1.4;cy=(138-y.ravel()-.5)/1.4;org=cx[:,None]*cam.right+cy[:,None]*cam.up-cam.fwd*100
  ts.append((org,cam.fwd.copy(),target[y0:y1,x0:x1].ravel()))
 start=np.array([1.,1.,1.,1.,0.,0.]);best=start.copy()
 def score(q):
  pr=np.concatenate([fixed,change(moving,o,q)]);a=b=0
  for org,d,t in ts:
   p=predict(pr,org,d)==1;a+=np.count_nonzero(p&t);b+=np.count_nonzero(p|t)
  return a/b
 val=score(best);s0=val
 for step in (.35,.18,.09,.045):
  for sweep in range(2):
   for i in range(6):
    for sign in (-1,1):
     q=best.copy();q[i]+=step*sign
     if i<4 and not .35<=q[i]<=2.5:continue
     if i>=4 and abs(q[i])>1.:continue
     z=score(q)
     if z>val:val=z;best=q
 print(family,name,round(s0,3),round(val,3),np.round(best,3).tolist(),flush=True)
 return family,name,[np.round(best,3).tolist(),s0,val]
if __name__=='__main__':
 jobs=[(f,n) for f in NAMES for n in NAMES[f] if n!='classic'];print('jobs',len(jobs),flush=True)
 q=np.array([[0,1,0,0,0,1,1,1,0,0,0,0]],float);change(q,np.zeros(3),np.array([1.,1.,1.,1.,0.,0.]));predict(q,np.array([[0.,0.,-5.]]),np.array([0.,0.,1.]))
 with ProcessPoolExecutor(max_workers=6) as e: rows=list(e.map(fit,jobs))
 open('/tmp/catalogue_fit.json','w').write(json.dumps(rows))
