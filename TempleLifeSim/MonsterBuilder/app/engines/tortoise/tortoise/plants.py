"""Reusable shell-centre plant routing in shell-local 3D coordinates."""
import numpy as np, heapq
from . import engine as E, shell as SH

def surface_grid(model, step=1.4):
    S=model['shell']; f=model['frames']['body']; sp=model['spec'].shell
    X,Z=np.meshgrid(np.arange(-sp.W*.94,sp.W*.94+step,step),np.arange(-sp.Lb*.94,sp.Lf*.94+step,step),indexing='ij'); x=X.ravel();z=Z.ravel();n=len(x)
    def sample(y):return SH.sample(E.lib(),S,np.stack((x,y,z),-1)@f.R.T+f.c)
    top=np.full(n,sp.H+sp.liftf+sp.liftb+12.); lo=top.copy(); found=np.zeros(n,bool)
    for off in np.arange(0,sp.H+sp.liftf+sp.liftb+17,.85):
        y=top-off;d,_=sample(y);new=(d<0)&~found;lo[new]=y[new];found|=new
    hi=lo+.85
    for _ in range(12):
        mid=(lo+hi)/2;d,_=sample(mid);lo=np.where(d<0,mid,lo);hi=np.where(d<0,hi,mid)
    y=(lo+hi)/2;_,o=sample(y);valid=found&(y>4)&(o[:,4]>5)
    if sp.scutes:valid&=o[:,0]<S.ni
    return np.stack((x,y,z),-1).reshape((*X.shape,3)),o.reshape((*X.shape,6)),valid.reshape(X.shape)

def route_roots(model,targets=((-0.74,.45),(.74,.48),(-.72,-.50),(.65,-.55))):
    p,o,valid=surface_grid(model);sp=model['spec'].shell; shape=valid.shape
    start=tuple(np.unravel_index(np.argmin(np.where(valid,np.linalg.norm(p[...,[0,2]],axis=-1),1e6)),shape));dist={start:0.};prev={};pq=[(0.,start)]
    while pq:
        cost,a=heapq.heappop(pq)
        if cost!=dist[a]:continue
        for dx,dz in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(-1,1),(1,-1),(-1,-1)):
            b=(a[0]+dx,a[1]+dz)
            if not(0<=b[0]<shape[0] and 0<=b[1]<shape[1] and valid[b]):continue
            seam=(min(o[a][1],5)+min(o[b][1],5))/2 if sp.scutes else 0
            w=np.linalg.norm(p[a]-p[b])*(1+.95*seam)
            if cost+w<dist.get(b,1e9):dist[b]=cost+w;prev[b]=a;heapq.heappush(pq,(cost+w,b))
    paths=[]
    for u,v in targets:
        target=np.array([u*sp.W,v*(sp.Lf if v>0 else sp.Lb)])
        end=min(dist,key=lambda i:np.linalg.norm(p[i][[0,2]]-target)+(.65*min(o[i][1],5) if sp.scutes else 0))
        path=[end]
        while path[-1]!=start:path.append(prev[path[-1]])
        path=path[::-1];paths.append((np.array([p[i] for i in path]),np.array([o[i][1] for i in path])))
    return p[start],paths

def attach_plant(model,name='lush_tree'):
    if name not in ('lush_tree','ancient_grove','ancient_grove_thick','ancient_wagon_tree','ancient_sprite_tree'):raise ValueError(name)
    m=dict(model,prims=list(model['prims']),owner=list(model['owner']));f=m['frames']['body'];R=f.R.T
    def cap(a,b,r1,r2,owner='plant_root',blend=.15):
        a=np.asarray(a);b=np.asarray(b)
        if np.linalg.norm(b-a)<abs(r1-r2)+.001:return
        m['prims'].append(dict(kind=1,grp=4,a=f.at(a),b=f.at(b),r1=r1,r2=r2,blend=blend,E=R,R=R,o=a,pat=0));m['owner'].append(owner)
    def ell(a,r,blend=.7):
        a=np.asarray(a);m['prims'].append(dict(kind=0,grp=5,a=f.at(a),b=np.array(r),blend=blend,E=R,R=R,o=a,pat=0));m['owner'].append('plant_foliage')
    mature=name in ('ancient_grove','ancient_grove_thick','ancient_wagon_tree','ancient_sprite_tree')
    thick=name in ('ancient_grove_thick','ancient_wagon_tree','ancient_sprite_tree')
    wagon=name in ('ancient_wagon_tree','ancient_sprite_tree')
    sprite=name=='ancient_sprite_tree'
    targets=((-0.80,.30),(.71,.52),(-.44,-.74),(.73,-.39)) if mature else ((-.74,.45),(.74,.48),(-.72,-.50),(.65,-.55))
    center,paths=route_roots(model,targets);meta=[]
    for j,(p,seams) in enumerate(paths):
        t=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))];t/=max(t[-1],1)
        r=1.65*(1-t)**.75+.35;vis=(t<.30)|((t>.48+.035*(j%2))&(t<.72))|((t>.85)&(j%2==0));q=p.copy();q[:,1]+=np.where(vis,.40*r,-r-1.4)
        if mature:
            r=(2.05 if wagon else 1.35)*(1-t)**1.05+.24
            # Leave long unoccupied stretches, including one buried crossing per root.
            vis=(t<.22)|((t>.43+.045*j)&(t<.69+.025*j))|((t>.86)&(j in (0,3)))
            if sprite:
                r=3.45*(1-t)**.88+.48
                vis=(t<.27)|((t>.42+.045*j)&(t<.74+.02*j))|((t>.88)&(j in (0,3)))
            q=p.copy();q[:,1]+=np.where(vis,.18*r,-r-1.8)
        for i in range(len(q)-1):cap(q[i],q[i+1],r[i],r[i+1])
        meta.append(dict(points=p.tolist(),seam_distances=seams.tolist(),visible=vis.tolist()))
    if mature:
        a=center+[0,-1.2,0]; b=a+[2.0,7.5,0.]; c=a+[-1.6,15.,-.8]; d=a+[-3.8,24.,-1.7]
        tr=(6.6,5.0,3.65,2.0) if wagon else ((4.5,3.5,2.8,1.55) if thick else (3.6,2.8,2.25,1.25))
        stretch=np.array([1.30,1.22,1.35]) if wagon else np.ones(3)
        b=a+(b-a)*stretch; c=a+(c-a)*stretch; d=a+(d-a)*stretch
        cap(a,b,tr[0],tr[1],'plant_trunk',.6);cap(b,c,tr[1],tr[2],'plant_trunk',.65);cap(c,d,tr[2],tr[3],'plant_trunk',.5)
        limbs=[(b,[-8,14,3],[-18,20,5]),(c,[8,17,3],[17,23,5]),(c,[-8,22,-8],[-14,27,-13]),(c,[4,24,-7],[9,30,-12]),(d,[-5,30,2],[-7,35,4]),(b,[5,14,9],[10,21,15]),(c,[-7,21,9],[-12,25,14]), (b,[0,12,-6],[-1,19,-11])] if thick else [(b,[-8,14,3],[-18,20,5]),(c,[8,17,3],[17,23,5]),(c,[-8,22,-8],[-14,27,-13]),(c,[4,24,-7],[9,30,-12]),(d,[-5,30,2],[-7,35,4]),(b,[5,14,9],[10,21,15]),(c,[-7,21,9],[-12,25,14])]
        for s,q,t in limbs:
            q=a+np.array(q)*stretch;t=a+np.array(t)*stretch;cap(s,q,3.0 if wagon else (2.15 if thick else 1.8),1.85 if wagon else (1.35 if thick else 1.2),'plant_branch',.45);cap(q,t,1.85 if wagon else (1.35 if thick else 1.2),.95 if wagon else (.72 if thick else .6),'plant_branch',.30)
            twig=t+np.array([2.8,3.5,-2.2]);cap(q+(t-q)*.62,twig,.7,.28,'plant_branch',.22)
        rng=np.random.default_rng(851)
        crowns=[(-18,23,5,10,6,8),(17,26,5,11,6.5,9),(-14,30,-13,8.5,6.5,8), (9,33,-12,8.5,6.5,8.5),(-7,38,4,12,7.2,10.5),(10,24,15,8.5,6,8), (-12,28,14,8.5,5.5,7.5),(-3,31,-3,11,6.5,9.5),(4,35,9,7.5,5.2,7.5)] if thick else [(-18,23,5,9,5.5,7),(17,26,5,10,6,8),(-14,30,-13,8,6,7),(9,33,-12,8,6,8),(-7,38,4,11,6.8,10),(10,24,15,8,5.5,7),(-12,28,14,8,5,7),(-3,31,-3,10,6,9),(4,35,9,7,5,7)]
        for i,(cx,cy,cz,rx,ry,rz) in enumerate(crowns):
            cx,cy,cz=np.array([cx,cy,cz])*stretch
            rx,ry,rz=np.array([rx,ry,rz])*(np.array([1.17,1.04,1.18]) if wagon else 1)
            if sprite:
                # Thin, irregular foliage sprays, raymarched in 3D.
                ell(a+[cx,cy-.6,cz],(rx*.78,ry*.48,rz*.77),.18)
                for k in range(19):
                    ang=k*2.399963+i*.77
                    rr=np.sqrt((k+.5)/19)
                    off=np.array([rx*rr*np.cos(ang),1.8*(1-rr)+rng.uniform(-1.2,1.2),rz*rr*np.sin(ang)])
                    ell(a+np.array([cx,cy,cz])+off,(rng.uniform(2.5,4.3),rng.uniform(1.15,2.15),rng.uniform(2.4,4.0)),.12)
                continue
            ell(a+[cx,cy,cz],(rx,ry,rz),.55)
            for k in range(7):
                ang=2*np.pi*k/7+i*.77;off=np.array([rx*.72*np.cos(ang),rng.uniform(-.3,3.7),rz*.72*np.sin(ang)])
                ell(a+np.array([cx,cy,cz])+off,(rng.uniform(3.3,5.1),rng.uniform(2.9,4.4),rng.uniform(3.0,5.0)),.45)
        m['plant_paths']=meta;m['shell_center_accessory']=name;return m
    a=center+[0,-1.,0];b=a+[1.2,8.,-.5];c=a+[-1.4,16.,-1.2];d=a+[1.5,23.,-.8]
    cap(a,b,3.1,2.65,'plant_trunk',.6);cap(b,c,2.65,2.1,'plant_trunk',.6);cap(c,d,2.1,1.1,'plant_trunk',.6)
    for s,q,t in [(b,[-9,17,2],[-15,23,3]),(c,[8,20,4],[14,25,5]),(c,[-5,22,-8],[-8,27,-13]),(c,[6,23,-6],[10,28,-9]),(d,[0,30,2],[2,33,5]),(b,[2,17,8],[5,22,13])]:
        q=a+q;t=a+t;cap(s,q,1.9,1.2,'plant_branch',.45);cap(q,t,1.2,.55,'plant_branch',.35)
    rng=np.random.default_rng(37)
    for i,(cx,cy,cz,rx,ry,rz) in enumerate([(-15,25,3,8,5,7),(14,27,5,8,5.5,7),(-8,29,-13,7,5.5,7),(10,30,-9,8,5.3,7),(2,34,3,9,6,9),(5,24,13,8,5,7),(-6,28,8,8,5.5,7)]):
        ell(a+[cx,cy,cz],(rx,ry,rz),1.)
        for k in range(5):
            ang=2*np.pi*k/5+i*.7;off=np.array([rx*.72*np.cos(ang),rng.uniform(-.4,3.5),rz*.72*np.sin(ang)])
            ell(a+np.array([cx,cy,cz])+off,(rng.uniform(3.7,5.5),rng.uniform(3,4.5),rng.uniform(3.7,5.5)),.9)
    m['plant_paths']=meta;m['shell_center_accessory']=name;return m

def paint_plants(p,c,model=None):
    from .paint import ramp,tones
    for grp,palette in [(4,'221b20 443128 634536 845c40 a27a4f c39b66 c39b66'),(5,'102a25 204635 32683c 508b43 7bb34d a9d465 a9d465')]:
        mask=c['cov']&(c['grp']==grp);pal=ramp(palette);t=tones(np.clip(c['light']-.08*c['ao'],0,1));p['rgb'][mask]=pal[t[mask]];p['rgb'][mask&(c['border']|c['crease'])]=pal[0]
    if model is not None and model.get('shell_center_accessory') in ('ancient_grove','ancient_wagon_tree'):
        x,y,z=np.moveaxis(c['loc'],-1,0); m=c['cov']&(c['grp']==5)&~(c['border']|c['crease'])
        palette=ramp('0d2725 173d2e 285e38 447f3c 6aa747 9bca60 9bca60')
        light=np.clip((c['light']-.5)*1.22+.43-.18*c['ao'],0,1)
        variation=(np.sin(x*.73+np.sin(z*.41))*np.cos(z*.61+y*.46)+.45*np.sin(x*1.55-y*.67+z*.5))
        t=tones(np.clip(light+.09*variation,0,1));p['rgb'][m]=palette[t[m]]
    if model is not None and model.get('shell_center_accessory')=='ancient_sprite_tree':
        x,y,z=np.moveaxis(c['loc'],-1,0)
        ink=c['border']|c['crease']; wood=c['cov']&(c['grp']==4)
        bark=ramp('191a18 29231e 403026 5a4030 77563b 94704a 94704a')
        grain=np.sin(x*1.8+z*.8+.48*np.sin(y*.25))
        tone=tones(np.clip(c['light']*.89-.09*c['ao']+.055*grain,0,1))
        p['rgb'][wood]=bark[tone[wood]];p['rgb'][wood&ink]=bark[0]
        leaf=c['cov']&(c['grp']==5)
        # Broad pixel-art shade clusters; no glossy highlights or internal black blob outlines.
        pal=ramp('142b23 24452e 38613a 528343 78a94c a6c96a a6c96a')
        macro=np.sin(x*.39+np.sin(z*.37))*np.cos(z*.41-y*.28)
        detail=np.sin(x*1.25+z*.65)*np.cos(z*1.1+y*.8)
        tone=tones(np.clip(.44+.50*(c['light']-.5)-.14*c['ao']+.14*macro+.045*detail,0,1))
        p['rgb'][leaf]=pal[tone[leaf]];p['rgb'][leaf&c['border']]=pal[0]
        p['rgb'][leaf&c['crease']&~c['border']]=pal[1]
    return p
