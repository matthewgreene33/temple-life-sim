from b3 import part
from b1 import *
from sdf3d import Camera
SK=np.array([0,46.,14])
def pivot(yaw):
    cam=Camera(240,192,(120,138),yaw=yaw,pitch=24,scale=1.4,ss=1);xy=cam.to_cam(SK)[:2]*[1.4,-1.4]+[120,138]
    r=np.round(xy+1e-9);return (120+r[0]-xy[0],138+r[1]-xy[1])
def comp_head(p,yaw,layers=HL):
    pv=pivot(yaw);best=np.full((192,240),np.inf);idx=np.zeros((192,240),int);own=np.full((192,240),-1)
    for j,k in enumerate(layers):
        i,d=part(k,p[k],yaw,pv);m=(i>0)&(d<best);idx[m]=i[m];best[m]=d[m];own[m]=j
    return idx,own,best
def score(key,yaw,p,layers=HL,sh=(0,0)):
    t,v=T[key+(yaw,)];t=np.roll(t,sh,(0,1));v=np.roll(v,sh,(0,1));idx,own,_=comp_head(p,yaw,layers);m=(t!=BG).any(-1)
    bad=((idx>0)!=m)&v;sil=int(bad.sum());c=0
    for o in range(len(layers)):
        for i in range(1,16):
            q=(own==o)&(idx==i)&v&m
            if q.any():_,n=np.unique(t[q]@[65536,256,1],return_counts=True);c+=int(q.sum()-n.max())
    return sil,c,int(m.sum())
if __name__=='__main__':
    p=model(anatomy=True)
    for key in(('head','classic'),('jaw','classic'),('antenna','classic'),('eye','amethyst')):
        for y in(0,90,-90,180):
            if key+(y,) in T:
                r=[(score(key,y,p,sh=(a,b)),a,b) for a in(-1,0,1) for b in(-1,0,1)];r.sort();print(key,y,r[0])
