"""Offline reconstruction of wrist-local SDF corrections from archived boards.
Run from any directory; output is scythe_volumes/*.json, never a screen mask.
Original reference boards and analytic control paths are the complete inputs.
"""
import json,base64,zlib
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt,map_coordinates,gaussian_filter,label
from scipy.signal import correlate2d
from threadpoolctl import threadpool_limits
from beast_mantis import model,render_part,W,H
from sdf3d import Camera,layer_sdf
import mantis_scythe_fit as F
from mantis_scythe_volume import CACHE,field_from_occ
R=Path(__file__).resolve().parent.parent/'reference_boards'
Y=(0,90,-90,180)
ARMS=np.array([(47,37,16),(76,97,47),(101,120,60),(128,143,75),(153,166,90),(176,188,105)])
SKIN=np.array([(37,30,11),(57,78,34),(77,96,44),(98,115,55),(118,133,67),(136,151,79)])
EYE=np.array([(61,16,11),(156,129,56),(185,166,71),(215,198,88),(244,225,105)])
STEEL=np.array([(51,57,68),(120,132,141),(151,165,174),(182,198,207),(214,232,240),(229,250,255)])
BRASS=np.array([(61,16,18),(156,114,67),(185,148,84),(215,177,102),(244,203,120),(255,230,155)])
SETTINGS={'saw':(2.5,.05),'sickle':(2.5,.05),'cleaver':(.7,.04),'hook':(2.5,.05),'fork':(2.5,.05),'thorn':(2.5,.05),'sword':(.7,.04),'scimitar':(.7,.04)}
BASE=model(anatomy=True);WRIST=BASE['arm_left'][2].args[1]
def mask(a,pal):return np.any(np.all(a[:,:,None,:]==pal[None,None,:,:],axis=-1),axis=-1)
def references(name):
    if name not in ('sword','scimitar'):
        i=F.SCYTHES.index(name);j,k=divmod([0,1,2,3,4,5,7][i],2);im=np.array(Image.open(R/'mantis_scythe_review.png').convert('RGB'));x0=1+736*k;y0=151+388*j;out=[]
        for n,yaw in enumerate(Y[:2]):
            b=im[y0:y0+330:3,x0+n*368:x0+(n+1)*368:3];eye=mask(b,EYE)
            depth=np.full((H,W),np.inf);em=np.zeros((H,W),bool)
            for key,ps in BASE.items():
                idx,_,d=render_part(key,ps,yaw);m=(idx>0)&(d<depth);em[m]=key=='eyes';depth[m]=d[m]
            yy,xx=np.where(eye);by,bx=np.where(em);cy=int(round(by.mean()-yy.mean()));cx=int(round(bx.mean()-xx.mean()));best=(-1,None)
            for oy in range(cy-4,cy+5):
                for ox in range(cx-4,cx+5):
                    if oy<0 or ox<0 or oy+b.shape[0]>H or ox+b.shape[1]>W:continue
                    z=em[oy:oy+b.shape[0],ox:ox+b.shape[1]];score=np.count_nonzero(eye&z)*2-np.count_nonzero(eye^z)
                    if score>best[0]:best=(score,(oy,ox))
            oy,ox=best[1];ref=np.full((H,W,3),(48,57,61),np.uint8);ref[oy:oy+b.shape[0],ox:ox+b.shape[1]]=b;out.append(ref)
        return out
    im=np.array(Image.open(R/('mantis_sword_arm_review.png' if name=='sword' else 'mantis_scimitar_refined.png')).convert('RGB'));out=[]
    for yaw,box in zip(Y,[(30,155,730,542),(780,155,1475,542),(30,575,730,980),(780,575,1475,980)]):
        x0,y0,x1,y1=box;tar=mask(im[y0:y1,x0:x1],SKIN);idx,_,_=render_part('body',BASE['body'],yaw);b=idx>0;yy,xx=np.where(b);xmin,xmax,ymin,ymax=xx.min(),xx.max()+1,yy.min(),yy.max()+1;template=b[ymin:ymax,xmin:xmax];best=None
        for dy in range(3):
            for dx in range(3):
                t=tar[dy::3,dx::3];c=correlate2d(t.astype(float),template.astype(float),mode='valid');iy,ix=np.unravel_index(np.argmax(c),c.shape);score=c[iy,ix]
                if best is None or score>best[0]:best=(score,dx,dy,ix,iy)
        score,dx,dy,ix,iy=best;ox,oy=x0+dx+3*(ix-xmin),y0+dy+3*(iy-ymin);xx=ox+np.arange(W)*3;yy=oy+np.arange(H)*3;ref=np.full((H,W,3),(48,57,61),np.uint8);xs=np.where((xx>=x0)&(xx<x1))[0];ys=np.where((yy>=y0)&(yy<y1))[0];ref[np.ix_(ys,xs)]=im[np.ix_(yy[ys],xx[xs])];out.append(ref)
    return out

def captures(name):
    p=F.model(scythe=name);vs=[]
    for yaw,ref in zip(Y,references(name)):
        ls={k:render_part(k,ps,yaw) for k,ps in p.items()};tar=np.where(mask(ref,ARMS),1,np.where(mask(ref,STEEL),2,np.where(mask(ref,BRASS),3,0))).astype(np.uint8);vs.append((yaw,tar,ls))
    return p,vs

def grid(ps):
    bounds=[]
    for p in ps:
        a,b,ra,rb=p.args
        for c,r in [(a,ra),(b,rb)]:
            q=c-WRIST;q=q.copy();q[0]*=-1;pad=r*max(1,getattr(p,'flat',1.))+3.5;bounds.extend([q-pad,q+pad])
    step=.3;low=np.floor(np.min(bounds,axis=0)/step)*step;high=np.ceil(np.max(bounds,axis=0)/step)*step;shape=np.rint((high-low)/step).astype(int)+1
    pts=low+np.indices(shape,dtype=np.float32).reshape(3,-1).T*step;world=pts.copy();world[:,0]*=-1;world+=WRIST
    d=np.concatenate([layer_sdf(ps,world[i:i+25000]) for i in range(0,len(world),25000)]).reshape(shape)
    return low,step,pts,d

def hull(k,p,vs,pts):
    mat=2 if k.endswith('_steel') else 3 if k.endswith('_grip') else 1;cfield=np.full(len(pts),-100.,np.float32)
    for yaw,tar,ls in vs:
        cm=Camera(W,H,(120,138),yaw=yaw,pitch=24,scale=1.4,ss=1);m=tar==mat;sd=distance_transform_edt(~m)-distance_transform_edt(m);sd=np.sign(sd)*np.maximum(0.,np.abs(sd)-.5)/1.4
        for s in (-1,1):
            key=('arm_left' if s>0 else 'arm_right')+('' if mat==1 else '_steel' if mat==2 else '_grip');oc=np.full((H,W),np.inf)
            for kk,(idx,n,dep) in ls.items():
                if kk!=key:oc=np.minimum(oc,dep)
            if mat==1:
                _,_,dep=render_part(key,p[key][:3],yaw);oc=np.minimum(oc,dep)
            q=pts.copy();q[:,0]*=-s;w=WRIST.copy();w[0]*=s;q+=w;co=cm.to_cam(q);x=co[:,0]*1.4+120-.5;y=138-co[:,1]*1.4-.5
            dist=map_coordinates(sd,np.vstack([y,x]),order=1,mode='constant',cval=100.,prefilter=False);ix=np.clip(np.rint(x).astype(int),0,W-1);iy=np.clip(np.rint(y).astype(int),0,H-1);depth=400-co[:,2];dist=np.minimum(dist,oc[iy,ix]-depth-.15);cfield=np.maximum(cfield,dist)
    return cfield

def build(name):
    with threadpool_limits(limits=1):
        p,vs=captures(name);packed={};expand,margin=SETTINGS[name]
        for k,ps in p.items():
            if not k.startswith('arm_left') or (name in ('sword','scimitar') and k=='arm_left'):continue
            low,step,pts,prior=grid(ps[3:] if k=='arm_left' else ps);cl=hull(k,p,vs,pts);raw=gaussian_filter(np.maximum(prior-expand,cl.reshape(prior.shape)-margin),.45);occ=raw<=0;lab,n=label(occ)
            if n>1:
                cnt=np.bincount(lab.ravel());overlap=np.bincount(lab[prior<=0],minlength=len(cnt));keep=(cnt>=12)&(overlap>0);keep[0]=False;occ=keep[lab]
            delta=np.packbits((occ!=(prior<=0)).ravel());payload=base64.b64encode(zlib.compress(delta.tobytes(),9)).decode();packed[k]={'low':low.tolist(),'step':step,'shape':list(occ.shape),'delta':payload}
        CACHE.mkdir(exist_ok=True);out=CACHE/(name+'_vol.json');out.write_text(json.dumps(packed,separators=(',',':')));return str(out)
if __name__=='__main__':
    import sys
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(max_workers=4) as pool:
        for p in pool.map(build,sys.argv[1:] or SETTINGS):print(p,flush=True)
