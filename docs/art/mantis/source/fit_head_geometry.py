"""Offline four-view silhouette fitting. Only 3D geometry is exported."""
import numpy as np, json, sys
from PIL import Image
from pathlib import Path
from numba import njit
from beast_mantis import v
from sdf3d import Camera
from mantis_anatomy import HEADS
from concurrent.futures import ProcessPoolExecutor
ROOT=Path(__file__).parent
NAMES=list(HEADS);VIEWS=(0,-90,90,180);OFFS=((87,50),(67,42),(111,42),(91,34));XS=(174,390,618,834)
BG=(48,57,61);SKIN=[(37,30,11),(57,78,34),(77,96,44),(98,115,55),(118,133,67),(136,151,79)];EYE=[(61,16,11),(156,129,56),(185,166,71),(215,198,88),(244,225,105)]
EXTRA={'shield':[5,2,0,2.5,10,3,0,.35], 'crowned':[4,2,0,2,5.5,8,0,.3], 'hooded':[4,2,-1,3,9,5,-4,.5], 'broadjaw':[3,-2,1,2.6,7,-5,2,.8], 'conehead':[0,3,0,3.6,0,12,0,.2]}
def initial(name):
 r,jy,tip,ea,er,ar=HEADS[name];return np.array([*r,0,0,jy,1,min(r[0]*.65,5.2),tip[1],tip[2],1.75,*ea,*er,*ar,*EXTRA.get(name,[])],float)
def target(name):
 i=NAMES.index(name);im=np.array(Image.open(ROOT/'../reference_boards'/('mantis_head_review'+('_02' if i>=5 else '')+'.png')).convert('RGB'));j=i%5;result=[]
 for x,(ox,oy),yaw in zip(XS,OFFS,VIEWS):
  a=im[151+211*j:349+211*j:3,x:x+195:3];skin=np.zeros(a.shape[:2],bool);eye=skin.copy()
  for c in SKIN:skin|=np.all(a==c,axis=2)
  for c in EYE:eye|=np.all(a==c,axis=2)
  yy,xx=np.where(skin|eye);y0=max(0,yy.min()-4)+oy;y1=min(len(a),yy.max()+5)+oy;x0=max(0,xx.min()-4)+ox;x1=min(a.shape[1],xx.max()+5)+ox
  t=np.zeros((192,240),np.uint8);t[oy:oy+a.shape[0],ox:ox+a.shape[1]]=np.where(eye,2,np.where(skin,1,0));ref=np.full((192,240,3),BG,np.uint8);ref[oy:oy+a.shape[0],ox:ox+a.shape[1]]=np.where((skin|eye)[...,None],a,BG)
  cam=Camera(240,192,(120,138),yaw=yaw,pitch=24,scale=1.4,ss=1);y,x=np.mgrid[y0:y1,x0:x1];cx=(x.flatten()+.5-120)/1.4;cy=(138-y.flatten()-.5)/1.4;org=cx[:,None]*cam.right+cy[:,None]*cam.up-cam.fwd*60-v(0,46,14)
  result.append((org,cam.fwd.copy(),t[y0:y1,x0:x1].flatten(),(x0,y0,x1,y1),ref))
 return result
def primitives(name,p):
 r=p[:3];sy,sz,jy,jz,jr,ty,tz,tr=p[3:11];ex,ey,ez,erx,ery,erz,ax,ay,az=p[11:20];o=[]
 def ell(c,r,label):o.append([0,label,*c,*r,0,0,0,0])
 def cone(a,b,ra,rb,label):o.append([1,label,*a,ra,0,0,*b,rb])
 ell((0,sy,sz),r,1);cone((0,jy,jz),(0,ty,tz),jr,tr,1)
 for s in [-1,1]:
  ell((s*ex,ey,ez),(erx,ery,erz),2);cone((s*ax,ay,az),(s*(ax+7),ay+11,az+2),1,.8,1);cone((s*(ax+7),ay+11,az+2),(s*(ax+14),ay+16,az+7),.8,.58,1);cone((s*2,ty+1,tz),(s*.8,ty-2,tz+1),1.4,.55,1)
  if name in EXTRA and (s==1 or name!='conehead'):
   a,b=p[20:24],p[24:28];cone((s*a[0],a[1],a[2]),(s*b[0],b[1],b[2]),a[3],b[3],1)
 if name=='hooded' and len(p)>28:
  a,b=p[28:32],p[32:36];cone((0,a[1],a[2]),(0,b[1],b[2]),a[3],b[3],1)
 return np.array(o,np.float64)
@njit(cache=True)
def ball(ox,oy,oz,dx,dy,dz,cx,cy,cz,rx,ry,rz):
 x=(ox-cx)/rx;y=(oy-cy)/ry;z=(oz-cz)/rz;u=dx/rx;v=dy/ry;w=dz/rz;a=u*u+v*v+w*w;b=x*u+y*v+z*w;c=x*x+y*y+z*z-1;disc=b*b-a*c
 return 1e9 if disc<0 else (-b-np.sqrt(disc))/a
@njit(cache=True)
def cone(ox,oy,oz,dx,dy,dz,a,b,c,ra,e,f,g,rb):
 vx=e-a;vy=f-b;vz=g-c;l=np.sqrt(vx*vx+vy*vy+vz*vz);out=min(ball(ox,oy,oz,dx,dy,dz,a,b,c,ra,ra,ra),ball(ox,oy,oz,dx,dy,dz,e,f,g,rb,rb,rb))
 if l<1e-6:return out
 k=(ra-rb)/l
 if abs(k)>=.999:return out
 ux=vx/l;uy=vy/l;uz=vz/l;px=ox-a;py=oy-b;pz=oz-c;y=px*ux+py*uy+pz*uz;dv=dx*ux+dy*uy+dz*uz;q=1-k*k;pa=ra-k*y;A=q-dv*dv;B=q*(px*dx+py*dy+pz*dz-y*dv)+pa*k*dv;C=q*(px*px+py*py+pz*pz-y*y)-pa*pa;disc=B*B-A*C
 if disc>=0 and abs(A)>1e-9:
  for t in ((-B-np.sqrt(disc))/A,(-B+np.sqrt(disc))/A):
   yy=y+dv*t
   if ra*k<=yy<=l+rb*k and t<out:out=t
 return out
@njit(cache=True)
def predict(pr,org,d):
 out=np.zeros(len(org),np.uint8)
 for i in range(len(org)):
  ox,oy,oz=org[i];dx,dy,dz=d;best=1e9
  for p in pr:
   if p[0]==0:t=ball(ox,oy,oz,dx,dy,dz,p[2],p[3],p[4],p[5],p[6],p[7])
   else:t=cone(ox,oy,oz,dx,dy,dz,p[2],p[3],p[4],p[5],p[8],p[9],p[10],p[11])
   if t<best:best=t;out[i]=int(p[1])
 return out
def fit(name):
 ts=target(name);start=initial(name)
 if name=='hooded':
  saved=json.loads((ROOT/'fitted_heads_first5.json').read_text())[name]['parameters'];start=np.array(saved+[0,2,-2,3.1,0,10,-6,.4])
 def loss(p):
  pr=primitives(name,p);score=0
  for org,d,t,*_ in ts:
   o=predict(pr,org,d);score+=np.count_nonzero(o!=t)+.65*np.count_nonzero((o==2)!=(t==2))
  return score+.08*np.sum((p-start)**2)
 orig=loss(start);best=start.copy();val=orig;rng=np.random.default_rng(214);rad=[0,1,2,7,10,14,15,16]+([23,27] if name in EXTRA else [])
 for step in [1.4,.8,.45,.25,.15]:
  for sweep in range(3):
   improved=False
   for i in rng.permutation(len(best)):
    if (name=='conehead' and i in (20,24)) or (name=='hooded' and i in (28,32)):continue
    for sign in [-1,1]:
     test=best.copy();test[i]+=sign*step
     if i in rad+[31,35] and test[i]<.15:continue
     if i in (11,17) and test[i]<.8:continue
     value=loss(test)
     if value<val:best=test;val=value;improved=True
   if not improved:break
 print(name,orig,val,np.round(best,2).tolist(),flush=True);return name,best.tolist(),orig,val
if __name__=='__main__':
 names=sys.argv[1:] or NAMES;_t=target(names[0])[0];predict(primitives(names[0],initial(names[0])),_t[0][:5],_t[1])
 with ProcessPoolExecutor(max_workers=5) as pool:rows=list(pool.map(fit,names))
 (ROOT/'fitted_heads.json').write_text(json.dumps({n:{'parameters':p,'initial_loss':a,'fitted_loss':b} for n,p,a,b in rows},indent=2))
