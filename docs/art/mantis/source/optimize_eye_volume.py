"""Fit classic eye ellipsoids to both original silhouette targets, preserving head geometry."""
import numpy as np
from sdf3d import Camera,E
from beast_mantis import W,H,PIVOT,SCALE,render_part
from fit_eye_styles import geometry,reference,mask,align
from scipy.optimize import differential_evolution
from threadpoolctl import threadpool_limits
from mantis_head_fit import FITTED
from pathlib import Path
with threadpool_limits(limits=1):
 g=[geometry(yaw=y) for y in (0,90)];offs=[align(reference(0,j),a)[1] for j,a in enumerate(g)]
 data=[]
 for j,yaw in enumerate((0,90)):
  a=reference(0,j);dx,dy=offs[j];m=mask(a);yy,xx=np.where(m);x0,x1=xx.min()-3,xx.max()+4;y0,y1=yy.min()-3,yy.max()+4
  cam=Camera(x1-x0,y1-y0,(PIVOT[0]-dx-x0,PIVOT[1]-dy-y0),yaw=yaw,pitch=24,scale=SCALE,ss=2);org,di=cam.rays();dep=np.minimum.reduce([v[2] for v in g[j][1].values()]);dep=dep[dy+y0:dy+y1,dx+x0:dx+x1]
  data.append((org,di,dep,m[y0:y1,x0:x1]))
 def loss(p):
  ex,ey,ez,rx,ry,rz=p;rad=np.array([rx,ry,rz]);err=0
  for org,di,dep,target in data:
   ts=[]
   for s in [-1,1]:
    c=np.array([s*ex,46+ey,14+ez]);q=(org-c)/rad;v=di/rad;A=np.sum(v*v,-1);B=np.sum(q*v,-1);C=np.sum(q*q,-1)-1;disc=B*B-A*C;ts.append(np.where(disc>=0,(-B-np.sqrt(np.maximum(0,disc)))/A,np.inf))
   t=np.minimum(*ts).reshape(*dep.shape,4);hit=np.isfinite(t);cnt=hit.sum(-1);depth=np.where(hit,t,0).sum(-1)/np.maximum(cnt,1);visible=(cnt>=3)&(depth<=dep);err+=np.count_nonzero(visible!=target)
  return err+.04*np.sum((p-np.array(FITTED['classic'][11:17]))**2)
 p0=np.array(FITTED['classic'][11:17]);print('initial',loss(p0));res=differential_evolution(loss,[(6.5,7.7),(.3,1.8),(1.5,2.7),(3.2,4.4),(3.8,5.0),(3.2,4.4)],seed=23,popsize=12,maxiter=100,tol=.002,polish=False);print('fit',res.fun,res.x)
 Path('eye_volume.json').write_text(__import__('json').dumps(res.x.round(4).tolist()))
