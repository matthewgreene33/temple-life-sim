"""Reference-fitted eye catalogue. Real posed ellipsoid SDF geometry; no sprite textures.
The archived color-rule model is fitted offline from the original review boards.
Eye masks and outlines come exclusively from the SDF renderer, never the color rules.
"""
from pathlib import Path
import json,base64,zlib
import numpy as np
from beast_mantis import render_part,W,H,PIVOT,SCALE
from sdf3d import Camera,LIGHT,layer_sdf,E
import mantis_head_fit as F
BG=(48,57,61);OUT=(36,28,21)
SKIN=np.array([(0,0,0),(37,30,11),(57,78,34),(77,96,44),(98,115,55),(118,133,67),(136,151,79)])
RULES=json.loads(zlib.decompress(base64.b64decode(Path(__file__).with_name('eye_rules.b64').read_text())))

def eye_layer(prims,yaw,style):
    """Return indexed pixels, camera normals, depth and exact RGB palette."""
    rule=RULES[style];idx,n,d=render_part('eyes',prims,yaw)
    cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=1)
    yy,xx=np.where(idx>1); org=((xx+.5-PIVOT[0])/SCALE)[:,None]*cam.right+((PIVOT[1]-yy-.5)/SCALE)[:,None]*cam.up-cam.fwd*400
    hp=org+d[yy,xx,None]*cam.fwd
    _,ids=layer_sdf(prims,hp,want_ids=True)
    feats=np.zeros((len(yy),17));nc=n[yy,xx]
    for j,p in enumerate(prims):
        sel=ids==j;c,r=p.args;q=(hp[sel]-c)@p.xform/np.asarray(r);q[:,0]*=-1 if j==0 else 1;feats[sel,:3]=q
    feats[:,3:6]=nc;feats[:,6]=nc@LIGHT;feats[:,7]=np.maximum(0,nc[:,2])
    u=(feats[:,0]-feats[:,2])*.70710678;v=feats[:,1];r=np.sqrt(u*u+v*v);a=np.arctan2(v,u)
    feats[:,8]=u;feats[:,9]=r;feats[:,10]=a
    for k,rate in enumerate((3,5,7,9,11,13)):feats[:,11+k]=np.cos(a-r*rate)
    nodes=rule['nodes'];result=np.zeros(len(yy),np.uint8)
    def walk(k,mask):
        node=nodes[k]
        if len(node)==1:result[mask]=node[0]+2;return
        f,t,a,b=node;sel=feats[:,f]<=t
        walk(a,mask&sel);walk(b,mask&~sel)
    walk(0,np.ones(len(yy),bool))
    idx[yy,xx]=result
    return idx,n,d,np.array([(0,0,0),OUT,*rule['palette']],np.uint8)

EYE_VOLUME=(7.1410,1.1779,2.2589,3.6767,4.2481,3.7891)
def adjust_classic(parts,style):
    if style!='classic':return parts
    p=F.FITTED['classic'][11:17];ex,ey,ez,rx,ry,rz=EYE_VOLUME
    for j,old in enumerate(parts['eyes']):
        s=-1 if j==0 else 1;R=old.xform;c=old.args[0]+R@np.array([s*(ex-p[0]),ey-p[1],ez-p[2]])
        parts['eyes'][j]=E('eyes',c,(rx,ry,rz),xform=R,center=c)
    return parts

def parts(head='classic',jaw='classic',antenna='classic',anim='idle',frame=0):
    return adjust_classic(F.head_parts(head,'compound',jaw,antenna,anim,frame,review_gold=True),head)

def base_render(head='classic',anim='idle',frame=0,yaw=0):
    p=parts(head,anim=anim,frame=frame);rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf)
    for k,ps in p.items():
        if k=='eyes':continue
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep);rgb[m]=SKIN[idx[m]];dep[m]=d[m]
    return p['eyes'],rgb,dep

def render(style,yaw,base=None,head='classic',anim='idle',frame=0):
    if base is None:base=base_render(head,anim,frame,yaw)
    eyes,rgb,dep=base;rgb=rgb.copy();idx,n,d,pal=eye_layer(eyes,yaw,style);m=(idx>0)&(d<dep);rgb[m]=pal[idx[m]];return rgb,m

if __name__=='__main__':
    from PIL import Image
    from threadpoolctl import threadpool_limits
    import argparse
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--output',default='eye_review');parser.add_argument('--head',default='classic');parser.add_argument('--anim',default='idle');parser.add_argument('--frame',type=int,default=0);a=parser.parse_args();dest=Path(a.output);dest.mkdir(parents=True,exist_ok=True)
    with threadpool_limits(limits=1):
        for label,yaw in [('front',0),('right',90),('left',-90),('rear',180)]:
            base=base_render(a.head,a.anim,a.frame,yaw)
            for style in RULES:Image.fromarray(render(style,yaw,base)[0]).save(dest/f'{style}_{label}.png')
