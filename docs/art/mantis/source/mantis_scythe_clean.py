"""Art-only clean scythe candidate. True posed SDF coverage and smooth model-space normals."""
import numpy as np
from scipy.ndimage import gaussian_filter
from functools import lru_cache
from beast_mantis import render_part,W,H,PIVOT,SCALE
from sdf3d import Camera,LIGHT,normals
import mantis_scythe_volume as V
import mantis_scythe_fit as F
PALETTES={'arm':[(0,0,0),(47,37,16),(76,97,47),(101,120,60),(128,143,75),(153,166,90),(176,188,105)],'steel':[(0,0,0),(51,57,68),(120,132,141),(151,165,174),(182,198,207),(214,232,240),(229,250,255)],'grip':[(0,0,0),(61,16,18),(156,114,67),(185,148,84),(215,177,102),(244,203,120),(255,230,155)]}
SKIN=np.array([(0,0,0),(37,30,11),(57,78,34),(77,96,44),(98,115,55),(118,133,67),(136,151,79)])
GOLD=np.array([(0,0,0),(61,16,11),(156,129,56),(185,166,71),(215,198,88),(244,225,105),(255,240,160)])
BG=(48,57,61)
@lru_cache(maxsize=32)
def smooth_field(style,key,sigma):
    field,low,step=V.fields(style)[key]
    return gaussian_filter(field,sigma),low,step

def model(anim='idle',frame=0,scythe='classic'):
    p=V.model(anim,frame,scythe=scythe)
    if scythe=='cleaver':
        for k in ('arm_left','arm_right'):
            a=p[k][-1]
            if isinstance(a,V.Volume):
                field,lo,step=smooth_field(scythe,'arm_left',1.0)
                p[k][-1]=V.Volume(k,field-.035,lo,step,a.w,a.R,a.s)
    if scythe=='fork':
        # Recover the clipped secondary tines without altering any approved style.
        # Coordinates/radii are wrist-local and follow each arm through animation.
        from sdf3d import C as cone
        pts=np.array([[4.4,-15.7,10.6,1.0],[5.15,-18.9,13.9,.85],[6.6,-24.8,14.8,.45]])
        for k in ('arm_left','arm_right'):
            a=p[k][-1]
            q=pts[:,:3].copy();q[:,0]*=-a.s;q=q@a.R.T+a.w
            p[k][-1:-1]=[cone(k,q[i],q[i+1],pts[i,3],pts[i+1,3]) for i in range(len(q)-1)]
    return p

def material(k):return 'steel' if k.endswith('_steel') else 'grip' if k.endswith('_grip') else 'arm'

def shade(k,prims,prior,idx,n,depth,yaw,style,blend=.45,sigma=2.5):
    pal=np.array(PALETTES[material(k)],np.uint8)
    if style=='classic':return idx,pal
    cov=idx>0;pad=np.pad(cov,1);edge=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
    yy,xx=np.where(cov&~edge)
    if not len(yy):return idx,pal
    cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=1)
    org=((xx+.5-PIVOT[0])/SCALE)[:,None]*cam.right+((PIVOT[1]-yy-.5)/SCALE)[:,None]*cam.up-cam.fwd*400
    hp=org+depth[yy,xx,None]*cam.fwd
    smooth=[]
    for a in prims:
        if isinstance(a,V.Volume):
            field,lo,step=smooth_field(style,k.replace('arm_right','arm_left'),sigma)
            smooth.append(V.Volume(k,field,lo,step,a.w,a.R,a.s))
        else:smooth.append(a)
    sn=cam.to_cam(normals(smooth,hp,eps=.55));an=cam.to_cam(normals(prior,hp,eps=.55))
    nn=sn*(1-blend)+an*blend;nn/=np.maximum(np.linalg.norm(nn,axis=1,keepdims=True),1e-7)
    li=np.clip(.52+.62*(nn@LIGHT),0,1)-.14*np.maximum(0,-nn[:,1])+.06*np.maximum(0,nn[:,2]-.7)
    pix=idx.copy();pix[yy,xx]=np.clip(np.floor(li*5),0,4).astype(np.uint8)+2
    return pix,pal

def render(style,yaw,anim='idle',frame=0):
    p=model(anim,frame,style);prior=F.model(anim,frame,scythe=style)
    rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf);arm=np.zeros((H,W),bool)
    for k,ps in p.items():
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep)
        if k.startswith('arm_'):pix,pal=shade(k,ps,prior[k],idx,n,d,yaw,style)
        else:pix,pal=idx,GOLD if k=='eyes' else SKIN
        rgb[m]=pal[np.minimum(pix[m],len(pal)-1)];dep[m]=d[m];arm[m]=k.startswith('arm_')
    return rgb,arm

# Preserve the prior surface fit only where it agrees with the physical blade.
import mantis_scythe_shade_v2 as S
from beast_mantis import model as neutral
def render_clean(style,yaw,anim='idle',frame=0):
 p=model(anim,frame,style);prior=F.model(anim,frame,scythe=style);base=neutral(anim,frame,anatomy=True)
 rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf);arm=np.zeros((H,W),bool);removed=0
 for k,ps in p.items():
  idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep)
  if k.startswith('arm_') and style!='classic':
   smooth,pal=shade(k,ps,prior[k],idx,n,d,yaw,style)
   fit,_=S.shade(k,idx,n,d,yaw,base,style,anim,frame)
   ai,an,ad=render_part(k,prior[k],yaw)
   cov=idx>0;pad=np.pad(cov,1);edge=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:]);interior=cov&~edge
   # Keep actual front/back overlap creases where the analytic guide has a depth break.
   ap=np.pad(ai>0,1);ae=~(ap[:-2,1:-1]&ap[2:,1:-1]&ap[1:-1,:-2]&ap[1:-1,2:]);crease=(ai==1)&~ae
   # Suppress falsely inked blade surfaces; keep credible structural creases.
   pix=fit.copy();bad=interior&(fit==1)&~crease;pix[bad]=smooth[bad];removed+=np.count_nonzero(bad&m)
   # Bound color to the smooth shape shading by two levels; keep metal fit highlights.
   if k in ('arm_left','arm_right'):
    valid=interior&(pix>1);pix[valid]=np.clip(pix[valid],np.maximum(smooth[valid].astype(int)-2,2),np.minimum(smooth[valid]+2,6))
   # Restore unchanged forearm lighting where the fitted volume has not occluded it.
   if k in ('arm_left','arm_right'):
    fi,fn,fd=render_part(k,base[k][:3],yaw)
    fore=(fi>0)&cov&(np.abs(np.where(cov,d,0)-np.where(fi>0,fd,0))<.25)
    fp=np.pad(fi>0,1);fe=~(fp[:-2,1:-1]&fp[2:,1:-1]&fp[1:-1,:-2]&fp[1:-1,2:])
    pix[fore&~fe&(fi>1)]=fi[fore&~fe&(fi>1)]
    # Preserve only meaningful depth separation on the forearm boundary.
    fp2=np.pad(np.where(cov,d,1e9),1,constant_values=1e9);jump=np.zeros_like(cov)
    for sl in [(slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))]:jump|=(fp2[sl]-d)>3.
    pix[fore&fe&jump]=1
   # Real shape overlap in the analytic model can keep its crease.
   pix[interior&crease&(idx==1)]=1
   if k in ('arm_left','arm_right'):
    from scipy.spatial import cKDTree
    yy,xx,X=S.features(k,idx,n,d,yaw,base,anim,frame)
    # A local surface-neighborhood consensus rejects isolated shade extremes,
    # without averaging across occlusion seams or different material layers.
    pos=X[:,5:8];ns=X[:,8:11];tree=cKDTree(pos);colors=pix[yy,xx].copy()
    for j,near in enumerate(tree.query_ball_point(pos,1.8)):
     if colors[j]<=1:continue
     near=np.asarray(near);near=near[(ns[near]@ns[j]>.60)&(colors[near]>1)&(near!=j)]
     if len(near)<3:continue
     med=np.median(colors[near]);same=np.sum(colors[near]==colors[j]);
     if same==0 and abs(colors[j]-med)>=1.5:pix[yy[j],xx[j]]=int(round(med))
  elif k.startswith('arm_'):pix,pal=idx,np.array(PALETTES[material(k)])
  else:pix,pal=idx,GOLD if k=='eyes' else SKIN
  rgb[m]=pal[np.minimum(pix[m],len(pal)-1)];dep[m]=d[m];arm[m]=k.startswith('arm_')
 return rgb,arm,removed

