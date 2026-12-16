import sys;sys.path.insert(0,'/home/claude/work/src')
import numpy as np,pickle,itertools,cv2
from sdf3d import C,E,Camera
from beast_mantis import v,model
import frc
T=pickle.load(open('/home/claude/work/scripts/t_anat.pkl','rb'));BG=np.array((48,57,61));SK=v(0,46,14);YS=(0,90,-90,180)
def pivot(yaw):
    cam=Camera(240,192,(120,138),yaw=yaw,pitch=24,scale=1.4,ss=1);xy=cam.to_cam(SK)[:2]*[1.4,-1.4]+[120,138];r=np.round(xy+1e-9);return (120+r[0]-xy[0],138+r[1]-xy[1])
PV={y:pivot(y) for y in YS}
OX={0:89,90:109,-90:69,180:89};OY={0:50,90:42,-90:42,180:34}
GREEN=['251e0b','394e22','4d602c','627337','768543','88974f'];GOLD=['3d100b','7e5f2a','9c8138','b9a647','d7c658','f4e169'];PALE=['341a17','6c5c40','85784f','9f9660','b8b172','d2c985']
hx=lambda L:np.array([tuple(bytes.fromhex(c)) for c in L])
def idxmap(t,pal):
    o=np.zeros(t.shape[:2],int)
    for i,c in enumerate(hx(pal),1):o[(t==c).all(-1)]=i
    return o
def target(kind,name,yaw,s=0):
    """re-register by the board's constant skull anchor, extra row shift s"""
    t,val=T[kind,name,yaw];yy,xx=np.nonzero(val);oy,ox=yy.min(),xx.min();dy=OY[yaw]+s-oy;dx=OX[yaw]-ox
    return np.roll(t,(dy,dx),(0,1)),np.roll(val,(dy,dx),(0,1))
def ant(root,s,layer='antennae'):
    r=SK+v(s*root[0],root[1],root[2]);m=r+v(s*7,11,2);t=m+v(s*7,5,5);return [C(layer,r,m,1,.8),C(layer,m,t,.8,.58)]
HN='classic arrowhead shield crowned longface hammerhead conehead hooded broadjaw domed'.split()
if __name__=='__main__':
    for n in HN:
        best=[]
        for s in range(-5,6):
            tg={y:target('head',n,y,s) for y in(0,90,180)}
            G_={y:(idxmap(tg[y][0],GREEN),idxmap(tg[y][0],GOLD)) for y in tg}
            for ax in np.arange(1.5,6,.5):
                for ay in np.arange(1,9,.5):
                    # front first
                    for az in(0.,1.,):
                        e=0
                        for y in(0,):
                            i,_=frc.part(ant((ax,ay,az),1)+ant((ax,ay,az),-1),y,PV[y]);g=G_[y][0]
                            rows=np.nonzero((G_[y][1]>0).any(1))[0].min()-5
                            e+=int((i[:rows]!=g[:rows]).sum())
                        best.append((e,s,ax,ay,az))
        best.sort();cand=[]
        for e,s,ax,ay,az0 in best[:60]:
            tg={y:target('head',n,y,s)[0] for y in(0,90,180)}
            for daz in np.arange(-3,5,.5):
                # keep front projection : dy*.9135=dz*.4067
                e=0
                for y in(0,90,180):
                    g=idxmap(tg[y],GREEN);i,_=frc.part(ant((ax,ay,daz),1)+ant((ax,ay,daz),-1),y,PV[y]);rows=np.nonzero((idxmap(tg[y],GOLD)>0).any(1))[0].min()-4
                    e+=int((i[:rows]!=g[:rows]).sum())
                cand.append((e,s,ax,ay,daz))
        cand=sorted(set(cand));print(n,cand[:4],flush=True)
