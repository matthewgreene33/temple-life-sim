import numpy as np,ctypes as ct,os
from sdf3d import Camera,LIGHT
_L=ct.CDLL(os.path.join(os.path.dirname(os.path.abspath(__file__)),'libfr.so'))
DT=np.dtype([('kind','i4'),('a','f8',3),('b','f8',3),('r1','f8'),('r2','f8'),('blend','f8'),('hasx','i4'),('X','f8',9),('c','f8',3),('cut0','i4'),('ncut','i4')],align=True)
def pack(ps):
    allp=list(ps);cuts=[]
    for p in ps:cuts.append((len(allp),len(p.cut)));allp+=p.cut
    A=np.zeros(len(allp),DT)
    for i,p in enumerate(allp):
        r=A[i]
        if p.kind=='ellipsoid':r['kind']=0;r['a']=p.args[0];r['b']=p.args[1]
        elif p.kind=='flat':r['kind']=2;r['a']=p.args[0];r['b']=p.args[1];r['r1']=p.args[2];r['r2']=p.args[3];r['X'][:3]=p.cross;r['X'][3:6]=p.normal;r['c'][0]=p.flat;r['blend']=p.blend;continue_=1
        elif p.kind=='cone':r['kind']=1;r['a']=p.args[0];r['b']=p.args[1];r['r1']=p.args[2];r['r2']=p.args[3]
        else:raise ValueError(p.kind)
        r['blend']=p.blend
        if p.kind!='flat' and p.xform is not None:r['hasx']=1;r['X']=np.asarray(p.xform).ravel();r['c']=p.center
        if i<len(ps):r['cut0'],r['ncut']=cuts[i]
    return A,len(ps)
def bounds(ps,cam,piv,S=1.4):
    b=[]
    for p in ps:
        for q,r in ([(p.args[0],max(p.args[1]))] if p.kind=='ellipsoid' else [(p.args[0],p.args[2]),(p.args[1],p.args[3])]):
            xy=cam.to_cam(np.asarray(q))[:2]*[S,-S]+np.array(piv);pad=S*r+3;b+=[xy-pad,xy+pad]
    x,y=np.floor(np.min(b,0)).astype(int);x2,y2=np.ceil(np.max(b,0)).astype(int);return x,y,x2,y2
P_=lambda a:a.ctypes.data_as(ct.c_void_p)
def raw(ps,yaw,piv=(120,138)):
    cam=Camera(240,192,piv,yaw=yaw,pitch=24,scale=1.4,ss=2);x,y,x2,y2=bounds(ps,cam,piv);W,H=int(x2-x),int(y2-y);A,n=pack(ps);N=W*H*4
    hit=np.zeros(N,np.uint8);t=np.zeros(N);li=np.zeros(N);nc=np.zeros((N,3));nw=np.zeros((N,3));ids=np.zeros(N,np.int32)
    _L.fr(P_(A),n,W,H,ct.c_double(piv[0]-x),ct.c_double(piv[1]-y),ct.c_double(1.4),P_(np.ascontiguousarray(cam.right)),P_(np.ascontiguousarray(cam.up)),P_(np.ascontiguousarray(cam.fwd)),P_(LIGHT),P_(hit),P_(t),P_(li),P_(nc),P_(nw),P_(ids))
    return dict(x=x,y=y,W=W,H=H,hit=hit.astype(bool).reshape(H,W,4),t=t.reshape(H,W,4),li=li.reshape(H,W,4),nc=nc.reshape(H,W,4,3),nw=nw.reshape(H,W,4,3),id=ids.reshape(H,W,4),cam=cam,piv=piv)
def resolve(R):
    hit,t,li=R['hit'],R['t'],R['li'];cnt=hit.sum(-1);cov=cnt>=3;s=np.maximum(cnt,1);dep=np.where(hit,t,0).sum(-1)/s;dep=np.where(cov,dep,np.inf);l=np.where(hit,li,0).sum(-1)/s
    idx=np.where(cov,np.clip(np.floor(l*5),0,4).astype(int)+2,0);pad=np.pad(cov,1);edge=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:]);dp=np.pad(np.where(cov,dep,1e9),1,constant_values=1e9);dj=np.zeros_like(cov)
    for sl in [(slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))]:
        with np.errstate(invalid='ignore'):dj|=(dp[sl]-dep)>3.
    return np.where(cov&(edge|dj),1,idx),dep
def part(ps,yaw,piv=(120,138)):
    R=raw(ps,yaw,piv);i,d=resolve(R);I=np.zeros((192,240),int);D=np.full((192,240),np.inf)
    y0,x0=max(R['y'],0),max(R['x'],0);y1,x1=min(R['y']+R['H'],192),min(R['x']+R['W'],240);sy,sx=slice(y0-R['y'],y1-R['y']),slice(x0-R['x'],x1-R['x'])
    I[y0:y1,x0:x1]=i[sy,sx];D[y0:y1,x0:x1]=d[sy,sx];return I,D
if __name__=='__main__':
    import time,sys;sys.path.insert(0,'/home/claude/work/src')
    from beast_mantis import model,render_part
    for an,f in(('idle',0),('scythe',3)):
        p=model(an,f,anatomy=True)
        for y in(0,90,-90,180):
            a=time.time();A={k:part(v,y) for k,v in p.items()};b=time.time();B={k:render_part(k,v,y) for k,v in p.items()};c=time.time()
            print(an,y,[int((A[k][0]!=B[k][0]).sum()) for k in p],'depth',max(np.nanmax(np.abs(np.where(np.isfinite(A[k][1]),A[k][1],0)-np.where(np.isfinite(B[k][2]),B[k][2],0))) for k in p),'%.3f %.3f'%(b-a,c-b))
