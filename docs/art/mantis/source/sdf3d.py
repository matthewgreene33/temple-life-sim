# Relevant unchanged SDF operations and renderer from assets/tools/sdf3d.py
import numpy as np

def _len(v):
    return np.sqrt(np.sum(v * v, axis=-1))
def sd_ellipsoid(p,c,r):
    q=(p-c)/r
    k0=_len(q); k1=_len(q/r)
    return k0*(k0-1.0)/np.maximum(k1,1e-6)
def sd_sphere(p,c,r): return _len(p-c)-r
def sd_round_cone(p,a,b,r1,r2):
    a=np.asarray(a,float); b=np.asarray(b,float); ba=b-a; l2=float(ba@ba)
    if l2<1e-9: return sd_sphere(p,a,max(r1,r2))
    rr=r1-r2; a2=l2-rr*rr; il2=1.0/l2; pa=p-a; y=pa@ba; z=y-l2
    xv=pa*l2-np.outer(y,ba); x2=np.sum(xv*xv,axis=-1); y2=y*y*l2; z2=z*z*l2
    k=np.sign(rr)*rr*rr*x2
    d1=np.sqrt(x2+z2)*il2-r2; d2=np.sqrt(x2+y2)*il2-r1
    d3=(np.sqrt(x2*a2*il2)+y*rr)*il2-r1
    c1=np.sign(z)*a2*z2>k; c2=np.sign(y)*a2*y2<k
    return np.where(c1,d1,np.where(c2,d2,d3))
def smin(a,b,k):
    if k<=0:return np.minimum(a,b)
    h=np.clip(0.5+0.5*(b-a)/k,0,1)
    return b*(1-h)+a*h-k*h*(1-h)
def rot_x(deg):
    t=np.radians(deg); c,s=np.cos(t),np.sin(t)
    return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def rot_y(deg):
    t=np.radians(deg); c,s=np.cos(t),np.sin(t)
    return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def rot_z(deg):
    t=np.radians(deg); c,s=np.cos(t),np.sin(t)
    return np.array([[c,-s,0],[s,c,0],[0,0,1]])
class Prim:
    def __init__(self,kind,layer,*args,blend=0.,zscale=1.,cut=None,shade=None,fixed=None,xform=None,center=None):
        self.kind,self.layer,self.args=kind,layer,args
        self.blend,self.zscale,self.cut=blend,zscale,cut or []
        self.shade,self.fixed=shade,fixed
        self.xform=xform; self.center=np.zeros(3) if center is None else np.asarray(center,float)
    def sdf(self,p):
        p0=p
        if self.xform is not None:p=(p-self.center)@self.xform+self.center
        if self.zscale!=1.:p=p*np.array([1.,1.,self.zscale])
        k,a=self.kind,self.args
        if k=='ellipsoid':d=sd_ellipsoid(p,np.asarray(a[0],float),np.asarray(a[1],float))
        elif k=='sphere':d=sd_sphere(p,np.asarray(a[0],float),a[1])
        elif k=='cone':d=sd_round_cone(p,a[0],a[1],a[2],a[3])
        else:raise ValueError(k)
        if self.zscale!=1.:d=d/max(self.zscale,1.)
        for c in self.cut:d=np.maximum(d,-c.sdf(p0))
        return d
def E(layer,c,r,**kw):return Prim('ellipsoid',layer,c,r,**kw)
def C(layer,a,b,r1,r2=None,**kw):return Prim('cone',layer,a,b,r1,r1 if r2 is None else r2,**kw)
def layer_sdf(prims,p,want_ids=False):
    d=None; ids=None
    for i,pr in enumerate(prims):
        di=pr.sdf(p)
        if d is None:d=di; ids=np.zeros(len(p),int)
        else:
            nd=smin(d,di,pr.blend) if pr.blend>0 else np.minimum(d,di)
            if want_ids:ids=np.where(di<d,i,ids)
            d=nd
    return (d,ids) if want_ids else d
class Camera:
    def __init__(self,w,h,pivot,yaw=0,pitch=20,scale=1.,ss=3):
        self.w,self.h,self.pivot,self.scale,self.ss=w,h,pivot,scale,ss
        tp=np.radians(pitch); right=np.array([1.,0,0]); up=np.array([0,np.cos(tp),-np.sin(tp)]); fwd=np.array([0,-np.sin(tp),-np.cos(tp)])
        R=rot_y(-yaw); self.right,self.up,self.fwd=R@right,R@up,R@fwd
        self.cam_basis=np.stack([self.right,self.up,-self.fwd])
    def rays(self):
        s=self.ss; offs=(np.arange(s)+.5)/s; ys,xs=np.mgrid[0:self.h,0:self.w]; oy,ox=np.meshgrid(offs,offs,indexing='ij')
        px=(xs[...,None,None]+ox).reshape(-1); py=(ys[...,None,None]+oy).reshape(-1)
        cx=(px-self.pivot[0])/self.scale; cy=(self.pivot[1]-py)/self.scale
        org=cx[:,None]*self.right+cy[:,None]*self.up-self.fwd*400.
        return org,np.broadcast_to(self.fwd,org.shape)
    def to_cam(self,v):return v@self.cam_basis.T
def march(prims,org,dirn,steps=110,tmax=800.):
    t=np.zeros(len(org));alive=np.ones(len(org),bool);hit=np.zeros(len(org),bool);t[:]=400.-140.
    for _ in range(steps):
        idx=np.nonzero(alive)[0]
        if len(idx)==0:break
        p=org[idx]+dirn[idx]*t[idx,None];d=layer_sdf(prims,p);h=d<.01
        hit[idx[h]]=True;alive[idx[h]]=False;t[idx]+=np.maximum(d,.02)*.8
        far=t[idx]>tmax;alive[idx[far]]=False
    return hit,t
def normals(prims,p,eps=.25):
    ex=np.array([eps,0,0]);ey=np.array([0,eps,0]);ez=np.array([0,0,eps])
    n=np.stack([layer_sdf(prims,p+ex)-layer_sdf(prims,p-ex),layer_sdf(prims,p+ey)-layer_sdf(prims,p-ey),layer_sdf(prims,p+ez)-layer_sdf(prims,p-ez)],-1)
    return n/np.maximum(_len(n)[:,None],1e-6)
LIGHT=np.array([-.45,.75,.55]);LIGHT=LIGHT/np.linalg.norm(LIGHT)
N_SHADES=5;OUTLINE=1
# Single-layer path of repository render_layers (no derived decals needed).
def render_layers(prims,cam,layer_order):
    org,dirn=cam.rays();s2=cam.ss*cam.ss;H,W=cam.h,cam.w;result={}
    for L in layer_order:
        prs=[p for p in prims if p.layer==L]
        if not prs:continue
        hit,t=march(prs,org,dirn);light=np.zeros(len(org));nrm=np.zeros((len(org),3));fixed=np.full(len(org),-1)
        if hit.any():
            hp=org[hit]+dirn[hit]*t[hit,None];n=normals(prs,hp);_,ids=layer_sdf(prs,hp,want_ids=True);nc=cam.to_cam(n);lam=nc@LIGHT
            li=np.clip(.52+.62*lam,0,1);li=li-.14*np.maximum(0,-nc[:,1])+.06*np.maximum(0,nc[:,2]-.7)
            for i,pr in enumerate(prs):
                m=ids==i
                if not m.any():continue
                if pr.shade is not None:
                    vv=pr.shade(hp[m],n[m],li[m]); fxm=vv>=9.5
                    if fxm.any():
                        fx=fixed[hit]; sub=fx[m];sub[fxm]=np.round(vv[fxm]-10).astype(int);fx[m]=sub;fixed[hit]=fx;vv=np.where(fxm,li[m],vv)
                    li[m]=vv
                if pr.fixed is not None:
                    fx=fixed[hit];fx[m]=pr.fixed;fixed[hit]=fx
            light[hit]=li;nrm[hit]=nc
        hit=hit.reshape(H,W,s2);t=t.reshape(H,W,s2);light=light.reshape(H,W,s2);nrm=nrm.reshape(H,W,s2,3);fixed=fixed.reshape(H,W,s2)
        cnt=hit.sum(-1);cov=cnt>=s2//2+1;safe=np.maximum(cnt,1)
        depth=np.where(hit,t,0).sum(-1)/safe;depth=np.where(cov,depth,np.inf)
        li=np.where(hit,light,0).sum(-1)/safe
        n=np.where(hit[...,None],nrm,0).sum(-2);n=n/np.maximum(_len(n)[...,None],1e-6)
        fx=np.where(hit,fixed,-1);fxv=fx.max(-1);nfx=(fx>=0).sum(-1);fx=np.where(nfx*2>=np.maximum(cnt,1),fxv,-1)
        shade=np.clip(np.floor(li*N_SHADES),0,N_SHADES-1).astype(int)+2
        idx=np.where(cov,shade,0).astype(np.uint8);idx=np.where(cov&(fx>=0),fx,idx).astype(np.uint8)
        pad=np.pad(cov,1);edge=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
        dp=np.pad(np.where(cov,depth,1e9),1,constant_values=1e9);dj=np.zeros_like(cov)
        for sl in [(slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))]:dj|=(dp[sl]-depth)>3.
        idx=np.where(cov&(edge|dj)&(fx<0),OUTLINE,idx).astype(np.uint8)
        result[L]=(idx,np.where(cov[...,None],n,0),depth)
    return result
