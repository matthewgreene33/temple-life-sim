"""Offline fitting of compact model-space eye color rules from archived review boards."""
from pathlib import Path
import json
import numpy as np
from PIL import Image
from sklearn.tree import DecisionTreeClassifier
from threadpoolctl import threadpool_limits
import mantis_head_fit as F
from beast_mantis import render_part,W,H,PIVOT,SCALE
from sdf3d import Camera,LIGHT,layer_sdf,E
ROOT=Path(__file__).parent
BG=(48,57,61);OUT=(36,28,21)
SKIN=[BG,(37,30,11),(57,78,34),(77,96,44),(98,115,55),(118,133,67),(136,151,79)]
NAMES='compound slit round socket glow fire frost thunder mist jade ink plague ruby_slit sapphire_facets amethyst ringed horizontal_pupil cross_pupil spiral opal bloodshot eclipse amber_mosaic star_pupil'.split()

EYE_VOLUME=(7.1410,1.1779,2.2589,3.6767,4.2481,3.7891)
def adjust_classic(parts,style):
    if style!='classic':return parts
    p=F.FITTED['classic'][11:17];ex,ey,ez,rx,ry,rz=EYE_VOLUME
    for j,old in enumerate(parts['eyes']):
        s=-1 if j==0 else 1;R=old.xform;c=old.args[0]+R@np.array([s*(ex-p[0]),ey-p[1],ez-p[2]])
        parts['eyes'][j]=E('eyes',c,(rx,ry,rz),xform=R,center=c)
    return parts

def geometry(style='classic',anim='idle',frame=0,yaw=0):
    parts=adjust_classic(F.head_parts(style,'compound','classic','classic',anim,frame,review_gold=True),style)
    idx,n,d=render_part('eyes',parts['eyes'],yaw)
    visible=idx>0
    layers={k:render_part(k,p,yaw) for k,p in parts.items() if k!='eyes'}
    for k,(i,nn,dd) in layers.items():visible&=(dd>=d)
    cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=1)
    yy,xx=np.where(idx>0); org=((xx+.5-PIVOT[0])/SCALE)[:,None]*cam.right+((PIVOT[1]-yy-.5)/SCALE)[:,None]*cam.up-cam.fwd*400
    hp=org+d[yy,xx,None]*cam.fwd
    _,ids=layer_sdf(parts['eyes'],hp,want_ids=True)
    feats=np.zeros((len(yy),17));nc=n[yy,xx];nw=nc@cam.cam_basis
    for j,p in enumerate(parts['eyes']):
        sel=ids==j;c,r=p.args;R=p.xform; q=(hp[sel]-c)@R/np.asarray(r)
        # x is outward on both sides; patterns stay attached to eye volume.
        s=-1 if j==0 else 1;q[:,0]*=s
        feats[sel,:3]=q
    feats[:,3:6]=nc;feats[:,6]=nc@LIGHT;feats[:,7]=np.maximum(0,nc[:,2])
    u=(feats[:,0]-feats[:,2])*.70710678;v=feats[:,1];r=np.sqrt(u*u+v*v);a=np.arctan2(v,u)
    feats[:,8]=u;feats[:,9]=r;feats[:,10]=a
    for k,rate in enumerate((3,5,7,9,11,13)):feats[:,11+k]=np.cos(a-r*rate)
    field=np.zeros((H,W,17));field[yy,xx]=feats
    return parts,layers,idx,n,d,visible,field

def reference(i,view):
    board=np.array(Image.open(ROOT/'../reference_boards'/('mantis_eye_style_review'+('_02' if i>=12 else '')+'.png')).convert('RGB'))
    r,c=divmod(i%12,3); x=24+c*368;y=181+r*246
    x+=0 if view==0 else 183
    # all art pixels are exact 3x tiles; avoid labels.
    return board[y:y+144:3,x:x+174:3]

def mask(a):
    m=np.ones(a.shape[:2],bool)
    for color in SKIN:m&=np.any(a!=color,axis=-1)
    return m

def align(a,geom):
    _,layers,idx,n,d,vis,field=geom
    m=mask(a);y,x=np.where(m);yv,xv=np.where(vis)
    best=(-1,None)
    for dy in range(int(yv.mean()-y.mean())-5,int(yv.mean()-y.mean())+6):
        for dx in range(int(xv.mean()-x.mean())-5,int(xv.mean()-x.mean())+6):
            if dy<0 or dx<0 or dy+a.shape[0]>H or dx+a.shape[1]>W:continue
            v=vis[dy:dy+a.shape[0],dx:dx+a.shape[1]];score=np.count_nonzero(v&m)/max(1,np.count_nonzero(v|m))
            if score>best[0]:best=(score,(dx,dy))
    return best

def fit():
    with threadpool_limits(limits=1):geoms=[geometry(yaw=y) for y in (0,90)]
    offsets=[align(reference(0,j),g) for j,g in enumerate(geoms)];print('alignment',offsets,flush=True)
    rules={}
    for i,name in enumerate(NAMES):
        feats=[];colors=[]
        for j,g in enumerate(geoms):
            a=reference(i,j);dx,dy=offsets[j][1];_,_,idx,_,_,vis,field=g
            sl=np.s_[dy:dy+a.shape[0],dx:dx+a.shape[1]]
            valid=mask(a)&np.any(a!=OUT,axis=-1)&vis[sl]&(idx[sl]>1)
            feats.extend(field[sl][valid]);colors.extend(map(tuple,a[valid]))
        pal=sorted(set(tuple(map(int,c)) for c in colors));X=np.array(feats);y=np.array([pal.index(c) for c in colors])
        tree=DecisionTreeClassifier(max_depth=6,min_samples_leaf=2,random_state=41).fit(X,y);t=tree.tree_
        nodes=[]
        for k in range(t.node_count):
            if t.children_left[k]<0:nodes.append([int(tree.classes_[np.argmax(t.value[k][0])])])
            else:nodes.append([int(t.feature[k]),round(float(t.threshold[k]),5),int(t.children_left[k]),int(t.children_right[k])])
        rules[name]=dict(palette=pal,nodes=nodes);print(name,len(pal),len(nodes),round(tree.score(X,y),3),flush=True)
    (ROOT/'eye_rules.json').write_text(json.dumps(rules,separators=(',',':')))
    return rules,geoms,offsets
if __name__=='__main__':fit()
