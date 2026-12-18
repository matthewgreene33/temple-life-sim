import numpy as np
from concurrent.futures import ProcessPoolExecutor
from threadpoolctl import threadpool_limits
from pathlib import Path
from mantis_ruby_duelist_fit import *
from sdf3d import LIGHT
from scipy.optimize import minimize
Y=(0,90,-90,180)
# Parameterized geometric revision. Preserve wrist anchors and poses.
def weapons(base,anim,frame,s):
 name='arm_left' if s>0 else 'arm_right';old=base[name];w=old[2].args[1]
 _,pitch,yaw,_=pose(anim,frame);_,_,_,angle,hook=arm_angles(anim,frame,s);R=rot_y(yaw)@rot_x(pitch)@rot_y(s*hook)@rot_x(angle)
 def tr(p):return w+R@v(-s*p[0],p[1],p[2])
 grip=name+'_grip';steel=name+'_steel';out={name:list(old[:3]),grip:[],steel:[]}
 def rod(a,b,ra,rb):out[grip].append(C(grip,tr(a),tr(b),ra,rb))
 rod((0,1.5,-.5),(0.8,-6.0,.4),2.0,1.65)
 rod((-3.5,-5.3,.7),(4.7,-5.8,1.9),1.45,1.6)
 rod((-3.5,-5.3,.7),(-4.1,-2.9,2.2),1.4,.58)
 rod((4.7,-5.8,1.9),(5.25,-3.6,3.8),1.45,.63)
 path=[(1.6,-6.7,1.4,2.0),(3.75,-13.,1.8,2.55),(6.75,-18.6,2.0,3.0),(10.6,-23.2,1.65,3.0),(13.4,-26.3,1.7,1.95),(15.1,-29.,2.,.12)]
 normal=R@v(0,0,1)
 for a,b in zip(path,path[1:]):out[steel].append(FlatBladeSegment(steel,tr(a[:3]),tr(b[:3]),a[3],b[3],normal,flat=1.04))
 return out

def capture(yaw):
 with threadpool_limits(limits=1):
  p=model();
  for s in (-1,1):p.update(weapons(p,'idle',0,s))
  dep=np.full((H,W),np.inf);rgb=np.full((H,W,3),BG,np.uint8);norm=np.zeros((H,W,3));labels=np.zeros((H,W),np.uint8);indices=np.zeros((H,W),np.uint8)
  for k,ps in p.items():
   kind= 'emerald' if k=='eyes' else 'steel' if k.endswith('_steel') else 'brass' if k.endswith('_grip') else 'ruby'
   if kind=='ruby':
    for prim in ps:prim.shade=lambda p,n,l:np.clip((l-.52)*1.26+.55,0,.999)
   idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep);pal=np.array(PALETTES[kind]);pix=idx.copy()
   if k=='antennae':pix=np.where((idx==1)&(n[:,:,1]>.25),4,idx);pix=np.where((idx==1)&(n[:,:,1]>.65),6,pix)
   if len(pal)==8 and k!='antennae':pix=np.where((idx==6)&(n[:,:,2]>.82),7,pix)
   rgb[m]=pal[pix[m]];dep[m]=d[m];norm[m]=n[m];indices[m]=idx[m];labels[m]=5 if k=='antennae' else ['ruby','emerald','steel','brass'].index(kind)+1
  return rgb,norm,indices,labels
if __name__=='__main__':
 with ProcessPoolExecutor(max_workers=4) as pool: data=list(pool.map(capture,Y))
 np.savez_compressed('../review/ruby_fit/v2_capture.npz',rgb=np.array([x[0] for x in data]),norm=np.array([x[1] for x in data]),idx=np.array([x[2] for x in data]),labels=np.array([x[3] for x in data]))
