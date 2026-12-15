"""Experimental scythe surface-color fitting checkpoint; NOT approved art.
Rebuild volumes first using build_mantis_scythe_volumes.py.
Run this module to fit rules offline (scikit-learn required).
The renderer uses only actual 3D surface positions, normals and indexed coverage.
"""
from pathlib import Path
import json
import numpy as np
from beast_mantis import W,H,PIVOT,SCALE,pose,arm_angles,render_part,model as neutral
from sdf3d import Camera,LIGHT,rot_y,rot_x
RULE_PATH=Path(__file__).with_name('scythe_shade_v2.json')
RULES=json.loads(RULE_PATH.read_text()) if RULE_PATH.exists() else {}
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
    X=np.column_stack([idx[yy,xx],nc,nc@LIGHT,q,nw,np.abs(nw[:,0]),np.abs(nw[:,2])])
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
def fit(name):
    from sklearn.tree import DecisionTreeClassifier
    from threadpoolctl import threadpool_limits
    import mantis_scythe_volume as F
    from build_mantis_scythe_volumes import references,Y,SKIN
    samples={};rules={}
    with threadpool_limits(limits=1):
        for yaw,ref in zip(Y,references(name)):
            base=neutral(anatomy=True);p=F.model(scythe=name);dep=np.full((H,W),np.inf);owner=np.zeros((H,W),np.int16);layers={}
            for i,(k,ps) in enumerate(p.items(),1):
                idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep);dep[m]=d[m];owner[m]=i
                if k.startswith('arm_'):layers[k]=(i,idx,n,d,np.array(PALETTES[material(k)]))
            for k,(i,ix,n,d,pal) in layers.items():
                yy,xx,X=features(k,ix,n,d,yaw,base);colors=ref[yy,xx];eq=(colors[:,None,:]==pal[None,:,:]).all(-1);t=eq.argmax(-1);m=(owner[yy,xx]==i)&eq.any(-1)&(t>=1)
                samples.setdefault(material(k),[]).append((X[m],t[m]))
        for k,items in samples.items():
            X=np.concatenate([x[0] for x in items]);t=np.concatenate([x[1] for x in items])
            if len(t)<15 or name=='classic':continue
            cl=DecisionTreeClassifier(max_depth=10,min_samples_leaf=2,max_leaf_nodes=180,random_state=45);cl.fit(X,t)
            if cl.score(X,t)<=(X[:,0]==t).mean()+.003:continue
            tr=cl.tree_;rules[k]=[[int(cl.classes_[np.argmax(tr.value[i,0])])] if tr.children_left[i]<0 else [int(tr.feature[i]),round(float(tr.threshold[i]),5),int(tr.children_left[i]),int(tr.children_right[i])] for i in range(tr.node_count)]
    return name,rules
if __name__=='__main__':
    from concurrent.futures import ProcessPoolExecutor
    from mantis_scythe_fit import SCYTHES
    with ProcessPoolExecutor(max_workers=4) as pool:rules=dict(pool.map(fit,SCYTHES))
    RULE_PATH.write_text(json.dumps({k:v for k,v in rules.items() if v},separators=(',',':')))
