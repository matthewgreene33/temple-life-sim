"""Restore original color bands on cleaned blade geometry; no reference pixels at runtime."""
from pathlib import Path
from scipy.spatial.distance import cdist
from scipy.spatial import cKDTree
import json
import numpy as np
from beast_mantis import render_part,W,H,PIVOT,SCALE,pose,arm_angles,model as neutral
from sdf3d import Camera,LIGHT,normals,rot_x,rot_y
import mantis_scythe_clean as C
import mantis_scythe_fit as F
import mantis_scythe_volume as V
RULE_PATH=Path(__file__).with_name('scythe_color_rules.json')
RULES=json.loads(RULE_PATH.read_text()) if RULE_PATH.exists() else {}
def edge(idx):
    c=idx>0;p=np.pad(c,1)
    return c&~(p[:-2,1:-1]&p[2:,1:-1]&p[1:-1,:-2]&p[1:-1,2:])
def features(k,ps,prior,idx,dep,yaw,style,anim,frame):
    s=1 if k.startswith('arm_left') else -1;w=neutral(anim,frame,anatomy=True)['arm_left' if s>0 else 'arm_right'][2].args[1]
    _,pitch,turn,_=pose(anim,frame);_,_,_,a,h=arm_angles(anim,frame,s);R=rot_y(turn)@rot_x(pitch)@rot_y(s*h)@rot_x(a)
    yy,xx=np.where((idx>0)&~edge(idx));cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=1)
    org=((xx+.5-PIVOT[0])/SCALE)[:,None]*cam.right+((PIVOT[1]-yy-.5)/SCALE)[:,None]*cam.up-cam.fwd*400
    hp=org+dep[yy,xx,None]*cam.fwd;q=(hp-w)@R;q[:,0]*=-s
    ss=[]
    for p in ps:
        if isinstance(p,V.Volume):
            field,lo,step=C.smooth_field(style,k.replace('arm_right','arm_left'),3.0)
            ss.append(V.Volume(k,field,lo,step,p.w,p.R,p.s))
        else:ss.append(p)
    ns=cam.to_cam(normals(ss,hp,eps=.65));na=cam.to_cam(normals(prior,hp,eps=.65));n=.45*ns+.55*na;n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-8)
    z=np.column_stack([q/15.,n]);light=n@LIGHT
    X=np.column_stack([np.ones(len(z)),z,light,*[z[:,i]*z[:,j] for i in range(6) for j in range(i,6)]])
    return yy,xx,X

def samples(style,yaw,rgb,anim='idle',frame=0):
    if style=='classic':return []
    parts=C.model(anim,frame,style);prior=F.model(anim,frame,scythe=style);depth=np.full((H,W),np.inf);owner=np.zeros((H,W),int);ls={}
    for i,(k,ps) in enumerate(parts.items(),1):
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<depth);depth[m]=d[m];owner[m]=i
        if k.startswith('arm_'):ls[k]=(i,idx,d)
    out=[]
    for k,(i,idx,dep) in ls.items():
        ps=parts[k];kind=C.material(k)
        if kind=='arm':
            if not isinstance(ps[-1],V.Volume):continue
            fi,_,fd=render_part(k,ps[:3],yaw);bi,_,bd=render_part(k,ps[3:],yaw);bv=(bi>0)&((bd<fd)|(fi==0))
        else:bv=idx>0
        yy,xx,X=features(k,ps,prior[k],idx,dep,yaw,style,anim,frame)
        pal=np.asarray(C.PALETTES[kind]);eq=(rgb[yy,xx,None,:]==pal[None,:,:]).all(-1);old=eq.argmax(-1)
        m=(owner[yy,xx]==i)&bv[yy,xx]&eq.any(-1)&(old>1)
        out.append((kind,yy[m],xx[m],X[m],old[m]))
    return out

def basis(X,centers,scale):
    z=X[:,1:7]*np.array([5.,5.,5.,2.,2.,2.]); return np.column_stack([X,np.exp(-.5*cdist(z,centers,'sqeuclidean')/scale**2)])

def apply(rgb,ss,rule):
    out=rgb.copy()
    for kind,y,x,X,old in ss:
        if kind not in rule or not len(y):continue
        r=rule[kind];B=basis(X,np.asarray(r['centers']),r['scale']) if 'centers' in r else X;a=B@np.array(r['coef']);p=np.clip(np.rint((1-r['mix'])*old+r['mix']*a),2,6).astype(int)
        # Do not introduce isolated darker shade islands on a coherent face.
        pos=X[:,1:4]*15.;normal=X[:,4:7];tree=cKDTree(pos);initial=p.copy()
        for i in np.flatnonzero(p<old):
            near=np.asarray(tree.query_ball_point(pos[i],1.8));near=near[(near!=i)&(normal[near]@normal[i]>.55)]
            if len(near)>=3 and not np.any(initial[near]<=initial[i]):p[i]=old[i]
        out[y,x]=np.asarray(C.PALETTES[kind])[p]
    return out

def clean_base(style,yaw,anim='idle',frame=0):
    if style=='cleaver':
        from mantis_scythe_clean_face import render_face
        rgb,arm=render_face(style,yaw,anim,frame)
    else:rgb,arm=C.render_clean(style,yaw,anim,frame)[:2]
    return rgb,arm

def render(style,yaw,anim='idle',frame=0):
    rgb,arm=clean_base(style,yaw,anim,frame)
    return apply(rgb,samples(style,yaw,rgb,anim,frame),RULES.get(style,{})),arm
