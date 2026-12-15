"""Four focused eye-pattern refinements. Existing geometry and other styles unchanged."""
from pathlib import Path
import json
import numpy as np
from beast_mantis import render_part,W,H,PIVOT,SCALE
from sdf3d import Camera,LIGHT,layer_sdf
import mantis_eye_fit as V1
from mantis_eye_patterns_v2 import extra
REFINEMENTS=json.loads(Path(__file__).with_name('eye_refinements.json').read_text())
BG=V1.BG;OUT=V1.OUT
parts=V1.parts;base_render=V1.base_render

def eye_layer(prims,yaw,style):
    """Return indexed pixels, camera normals, depth and exact RGB palette."""
    if style not in REFINEMENTS:return V1.eye_layer(prims,yaw,style)
    rule=REFINEMENTS[style];idx,n,d=render_part('eyes',prims,yaw)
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
    feats=extra(feats,style)
    nodes=rule['nodes'];result=np.zeros(len(yy),np.uint8)
    def walk(k,mask):
        node=nodes[k]
        if len(node)==1:result[mask]=node[0]+2;return
        f,t,a,b=node;sel=feats[:,f]<=t
        walk(a,mask&sel);walk(b,mask&~sel)
    walk(0,np.ones(len(yy),bool))
    idx[yy,xx]=result
    return idx,n,d,np.array([(0,0,0),OUT,*rule['palette']],np.uint8)

def render(style,yaw,base=None,head='classic',anim='idle',frame=0):
    if base is None:base=base_render(head,anim,frame,yaw)
    eyes,rgb,dep=base;rgb=rgb.copy();idx,n,d,pal=eye_layer(eyes,yaw,style);m=(idx>0)&(d<dep);rgb[m]=pal[idx[m]];return rgb,m
