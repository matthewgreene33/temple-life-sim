"""Art-only scythe cleanup candidate. Genuine posed SDF geometry.
Rebuild the volume cache with build_mantis_scythe_volumes.py and the
surface fit with mantis_scythe_shade_v2.py before running this module.
Requires numpy, scipy, Pillow, threadpoolctl and scikit-learn for offline fit.
No reference images are read at runtime. Not approved or integrated.
"""
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from functools import lru_cache
from beast_mantis import render_part,W,H,PIVOT,SCALE,model as neutral
from sdf3d import Camera,LIGHT,normals
import mantis_scythe_volume as V
import mantis_scythe_fit as F
import mantis_scythe_shade_v2 as S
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

def render_clean(style,yaw,anim='idle',frame=0):
    if style!='classic' and not S.RULES:
        raise RuntimeError('Run mantis_scythe_shade_v2.py to generate the reference-fit surface rules first.')
    p=model(anim,frame,style);prior=F.model(anim,frame,scythe=style);base=neutral(anim,frame,anatomy=True)
    rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf);arm=np.zeros((H,W),bool);removed=0
    for k,ps in p.items():
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep)
        if k.startswith('arm_') and style!='classic':
            smooth,pal=shade(k,ps,prior[k],idx,n,d,yaw,style)
            fit,_=S.shade(k,idx,n,d,yaw,base,style,anim,frame)
            ai,an,ad=render_part(k,prior[k],yaw)
            cov=idx>0;pad=np.pad(cov,1);edge=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:]);interior=cov&~edge
            ap=np.pad(ai>0,1);ae=~(ap[:-2,1:-1]&ap[2:,1:-1]&ap[1:-1,:-2]&ap[1:-1,2:]);crease=(ai==1)&~ae
            # Preserve exterior ink; suppress unsupported internal ink.
            pix=fit.copy();bad=interior&(fit==1)&~crease;pix[bad]=smooth[bad];removed+=np.count_nonzero(bad&m)
            if k in ('arm_left','arm_right'):
                valid=interior&(pix>1);pix[valid]=np.clip(pix[valid],np.maximum(smooth[valid].astype(int)-2,2),np.minimum(smooth[valid]+2,6))
                fi,fn,fd=render_part(k,base[k][:3],yaw)
                fore=(fi>0)&cov&(np.abs(np.where(cov,d,0)-np.where(fi>0,fd,0))<.25)
                fp=np.pad(fi>0,1);fe=~(fp[:-2,1:-1]&fp[2:,1:-1]&fp[1:-1,:-2]&fp[1:-1,2:])
                pix[fore&~fe&(fi>1)]=fi[fore&~fe&(fi>1)]
                fp2=np.pad(np.where(cov,d,1e9),1,constant_values=1e9);jump=np.zeros_like(cov)
                for sl in [(slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))]:jump|=(fp2[sl]-d)>3.
                pix[fore&fe&jump]=1
            pix[interior&crease&(idx==1)]=1
            if k in ('arm_left','arm_right'):
                yy,xx,X=S.features(k,idx,n,d,yaw,base,anim,frame)
                # Surface-local consensus rejects isolated shades, not actual silhouette.
                pos=X[:,5:8];ns=X[:,8:11];tree=cKDTree(pos);colors=pix[yy,xx].copy()
                for j,near in enumerate(tree.query_ball_point(pos,1.8)):
                    if colors[j]<=1:continue
                    near=np.asarray(near);near=near[(ns[near]@ns[j]>.60)&(colors[near]>1)&(near!=j)]
                    if len(near)<3:continue
                    med=np.median(colors[near]);same=np.sum(colors[near]==colors[j])
                    if same==0 and abs(colors[j]-med)>=1.5:pix[yy[j],xx[j]]=int(round(med))
        elif k.startswith('arm_'):pix,pal=idx,np.array(PALETTES[material(k)])
        else:pix,pal=idx,GOLD if k=='eyes' else SKIN
        rgb[m]=pal[np.minimum(pix[m],len(pal)-1)];dep[m]=d[m];arm[m]=k.startswith('arm_')
    return rgb,arm,removed

if __name__=='__main__':
    from PIL import Image
    from pathlib import Path
    from threadpoolctl import threadpool_limits
    dest=Path('scythe_clean_review');dest.mkdir(exist_ok=True)
    with threadpool_limits(limits=1):
        for style in F.SCYTHES:
            for label,yaw in [('front',0),('right',90),('left',-90),('rear',180)]:
                Image.fromarray(render_clean(style,yaw)[0]).save(dest/f'{style}_{label}.png')
