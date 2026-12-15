"""Art-only fitted scythe lighting. Preserve all SDF coverage and outlines.
Rules use model-space wrist coordinates and actual surface normals/light.
Reference images are used only during offline fitting, not during rendering.
"""
from pathlib import Path
import json
import numpy as np
from beast_mantis import W,H,PIVOT,SCALE,pose,arm_angles,v
from sdf3d import Camera,LIGHT,rot_y,rot_x
RULES=json.loads(Path(__file__).with_name('scythe_shade_v2.json').read_text())
PALETTES={
 'arm':[(0,0,0),(47,37,16),(76,97,47),(101,120,60),(128,143,75),(153,166,90),(176,188,105)],
 'steel':[(0,0,0),(51,57,68),(120,132,141),(151,165,174),(182,198,207),(214,232,240),(229,250,255)],
 'grip':[(0,0,0),(61,16,18),(156,114,67),(185,148,84),(215,177,102),(244,203,120),(255,230,155)]}
def material(k):return 'steel' if k.endswith('_steel') else 'grip' if k.endswith('_grip') else 'arm'
def features(k,idx,n,depth,yaw,base,anim='idle',frame=0):
    s=1 if k.startswith('arm_left') else -1;w=base['arm_left' if s>0 else 'arm_right'][2].args[1]
    _,pitch,turn,_=pose(anim,frame);_,_,_,a,h=arm_angles(anim,frame,s);R=rot_y(turn)@rot_x(pitch)@rot_y(s*h)@rot_x(a)
    cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=1);cov=idx>0;pad=np.pad(cov,1);outer=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:]);yy,xx=np.where(cov&~outer)
    org=((xx+.5-PIVOT[0])/SCALE)[:,None]*cam.right+((PIVOT[1]-yy-.5)/SCALE)[:,None]*cam.up-cam.fwd*400
    p=org+depth[yy,xx,None]*cam.fwd;q=(p-w)@R;q[:,0]*=-s
    nc=n[yy,xx];nw=(nc@cam.cam_basis)@R;nw[:,0]*=-s
    X=np.column_stack([idx[yy,xx],nc,nc@LIGHT,q,nw, np.abs(nw[:,0]),np.abs(nw[:,2])])
    return yy,xx,X

def shade(k,idx,n,depth,yaw,base,style,anim='idle',frame=0):
    rule=RULES.get(style,{}).get(material(k));pix=idx.copy()
    if rule is not None:
        yy,xx,X=features(k,idx,n,depth,yaw,base,anim,frame);res=np.empty(len(X),np.uint8)
        def walk(i,m):
            node=rule[i]
            if len(node)==1:res[m]=node[0];return
            f,t,a,b=node;left=X[:,f]<=t;walk(a,m&left);walk(b,m&~left)
        walk(0,np.ones(len(X),bool));pix[yy,xx]=res
    return pix,np.array(PALETTES[material(k)],np.uint8)
