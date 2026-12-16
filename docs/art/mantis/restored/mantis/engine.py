"""Exact raymarch engine.

`raw` is a double-precision C port of core/sdf3d.py (same marching, normals and
lighting). If no C compiler is available it falls back to the NumPy original.
`capture` returns everything material code needs, including rest-pose surface
points, so surface patterns stay attached to the body while it animates.
"""
import ctypes as ct, hashlib, os, subprocess, tempfile
import numpy as np
import sdf3d as S
import mantis_material_gallery as G

W, H, PIVOT, SCALE = 240, 192, (120, 138), 1.4
PITCH = 24
_here = os.path.dirname(os.path.abspath(__file__))
_DT = np.dtype([('kind','i4'),('a','f8',3),('b','f8',3),('r1','f8'),('r2','f8'),('blend','f8'),('hasx','i4'),
                ('X','f8',9),('c','f8',3),('cut0','i4'),('ncut','i4')], align=True)
_lib = None

def _load():
    global _lib
    if _lib is None:
        src = os.path.join(_here, 'core', 'raymarch.c'); _lib = False
        if os.environ.get('MANTIS_NUMPY') != '1':
            tag = hashlib.sha1(open(src,'rb').read()).hexdigest()[:12]
            so = os.path.join(tempfile.gettempdir(), f'mantis_raymarch_{tag}_{os.getuid() if hasattr(os,"getuid") else 0}.so')
            for cc in ('gcc','clang','cc'):
                if os.path.exists(so): break
                tmp = f'{so}.{os.getpid()}'
                try:
                    subprocess.run([cc,'-O3','-fno-math-errno','-shared','-fPIC',src,'-o',tmp,'-lm'],check=True,capture_output=True); os.replace(tmp,so)
                except (OSError, subprocess.CalledProcessError): pass
            if os.path.exists(so): _lib = ct.CDLL(so)
    return _lib

def _pack(ps):
    allp = list(ps); cuts = []
    for p in ps: cuts.append((len(allp), len(p.cut))); allp += p.cut
    A = np.zeros(len(allp), _DT)
    for i, p in enumerate(allp):
        r = A[i]
        if p.kind == 'ellipsoid': r['kind'],r['a'],r['b'] = 0,p.args[0],p.args[1]
        elif p.kind == 'sphere': r['kind'],r['a'],r['b'] = 0,p.args[0],(p.args[1],)*3
        elif p.kind == 'flat':
            r['kind'],r['a'],r['b'],r['r1'],r['r2'] = 2,*p.args; r['X'][:3],r['X'][3:6],r['c'][0] = p.cross,p.normal,p.flat
        elif p.kind == 'cone': r['kind'],r['a'],r['b'],r['r1'],r['r2'] = 1,*p.args
        else: raise ValueError(p.kind)
        r['blend'] = p.blend
        if p.xform is not None and p.kind != 'flat': r['hasx'],r['X'],r['c'] = 1,np.asarray(p.xform).ravel(),p.center
        if i < len(ps): r['cut0'],r['ncut'] = cuts[i]
    return A, len(ps)

def _ends(p):
    return [(p.args[0], float(np.max(p.args[1])))] if p.kind in ('ellipsoid','sphere') else [(p.args[0],p.args[2]),(p.args[1],p.args[3])]

def raw(prims, yaw, pivot=PIVOT):
    cam = S.Camera(W,H,pivot,yaw=yaw,pitch=PITCH,scale=SCALE,ss=2); b = []
    for p in prims:
        for q, r in _ends(p):
            xy = cam.to_cam(np.asarray(q,float))[:2]*[SCALE,-SCALE]+np.array(pivot); pad = SCALE*r+3; b += [xy-pad, xy+pad]
    x,y = np.floor(np.min(b,0)).astype(int); x2,y2 = np.ceil(np.max(b,0)).astype(int)
    w,h = int(x2-x), int(y2-y); n = w*h*4; lib = _load()
    tile = S.Camera(w,h,(pivot[0]-x,pivot[1]-y),yaw=yaw,pitch=PITCH,scale=SCALE,ss=2)
    if lib:
        A,m = _pack(prims); P = lambda a:a.ctypes.data_as(ct.c_void_p)
        hit=np.zeros(n,np.uint8);t=np.zeros(n);li=np.zeros(n);nc=np.zeros((n,3));nw=np.zeros((n,3));ids=np.zeros(n,np.int32)
        r,u,f,L = [np.ascontiguousarray(a,dtype=float) for a in (cam.right,cam.up,cam.fwd,S.LIGHT)]
        lib.fr(P(A),m,w,h,ct.c_double(pivot[0]-x),ct.c_double(pivot[1]-y),ct.c_double(SCALE),P(r),P(u),P(f),P(L),P(hit),P(t),P(li),P(nc),P(nw),P(ids))
        hit = hit.astype(bool)
    else:
        org,d = tile.rays(); hit,t = S.march(prims,org,d); hp = org[hit]+d[hit]*t[hit,None]
        nw=np.zeros((n,3));nc=np.zeros((n,3));li=np.zeros(n);ids=np.zeros(n,np.int32)
        if hit.any():
            k = S.normals(prims,hp); c = tile.to_cam(k); nw[hit],nc[hit] = k,c
            li[hit] = np.clip(.52+.62*(c@S.LIGHT),0,1)-.14*np.maximum(0,-c[:,1])+.06*np.maximum(0,c[:,2]-.7)
            ids[hit] = S.layer_sdf(prims,hp,want_ids=True)[1]
    return dict(x=int(x),y=int(y),shape=(h,w,4),hit=hit,t=t,li=li,nc=nc,n=nw,ids=ids,cam=tile)

def _to_rest(q, pose, rest):
    """Carry posed surface points back to the rest pose with their own primitive."""
    if pose is rest: return q
    if pose.kind in ('cone','flat'):
        a,b = np.asarray(pose.args[0]),np.asarray(pose.args[1]); c,d = np.asarray(rest.args[0]),np.asarray(rest.args[1])
        u,w = b-a,d-c; lu,lw = np.linalg.norm(u),np.linalg.norm(w)
        if lu < 1e-9 or lw < 1e-9: return q-a+c
        if np.allclose(a,c,atol=1e-12) and np.allclose(b,d,atol=1e-12): return q
        u,w = u/lu,w/lw; x = np.cross(u,w); k = u@w
        if k < -.999999: R = np.eye(3)
        else:
            K = np.array([[0,-x[2],x[1]],[x[2],0,-x[0]],[-x[1],x[0],0]]); R = np.eye(3)+K+K@K/(1+k)
        return (q-a)@R.T+c
    a,c = np.asarray(pose.args[0]),np.asarray(rest.args[0])
    X = np.eye(3) if pose.xform is None else pose.xform; Y = np.eye(3) if rest.xform is None else rest.xform
    if np.allclose(X,Y,atol=1e-12) and np.allclose(a,c,atol=1e-12): return q
    return (q-a)@X@Y.T+c

def capture(prims, yaw, rest=None, pivot=PIVOT):
    """Superset of mantis_material_gallery.capture, with pixel-level data."""
    R = raw(prims,yaw,pivot); h,w,_ = R['shape']; hit,t = R['hit'],R['t']; cam = R['cam']
    org,d = cam.rays(); hp = org[hit]+d[hit]*t[hit,None]; n,nc,li,ids = R['n'][hit],R['nc'][hit],R['li'][hit],R['ids'][hit]
    q=np.zeros_like(hp);th=np.zeros(len(hp));al=np.zeros(len(hp))
    for j,pr in enumerate(prims):
        m = ids==j
        if m.any(): q[m],th[m],al[m] = G.frame_local(pr,hp[m])
    edge,cell = G.vor(q,5.7); edge2,cell2 = G.vor(q+13,3.5); grain = G.hash3(np.floor(q*1.7))
    h4 = hit.reshape(R['shape']); cnt = h4.sum(-1); cov = cnt>=3; safe = np.maximum(cnt,1)
    dp = np.where(h4,t.reshape(R['shape']),0).sum(-1)/safe; dp = np.where(cov,dp,np.inf)
    pad = np.pad(cov,1); border = ~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
    dq = np.pad(np.where(cov,dp,1e9),1,constant_values=1e9); cr = np.zeros_like(cov)
    for sl in ((slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))):
        with np.errstate(invalid='ignore'): cr |= (dq[sl]-dp)>3
    ink = (border|cr)&cov
    # one averaged light value, then five bands: the production sprite index
    l = np.where(h4,_full(li,hit,R['shape']),0).sum(-1)/safe
    idx = np.where(cov,np.clip(np.floor(l*5),0,4).astype(int)+2,0); idx[ink] = 1
    yy,xx = np.nonzero(cov); one = S.Camera(w,h,cam.pivot,yaw=yaw,pitch=PITCH,scale=SCALE,ss=1)
    p = ((xx+.5-cam.pivot[0])/SCALE)[:,None]*one.right+((cam.pivot[1]-yy-.5)/SCALE)[:,None]*one.up+(dp[yy,xx]-400)[:,None]*one.fwd
    I4 = np.where(h4,R['ids'].reshape(R['shape']),-1); pid = I4.max(-1)[yy,xx]
    # use the primitive of the sample nearest the camera for both ownership and rest mapping
    near = np.where(h4,t.reshape(R['shape']),np.inf).argmin(-1); pid = np.take_along_axis(I4,near[...,None],-1)[...,0][yy,xx]
    pr_ = p.copy()
    if rest is not None:
        for j in np.unique(pid):
            m = pid==j; pr_[m] = _to_rest(p[m],prims[j],rest[j])
    nn = np.where(h4[...,None],R['nc'].reshape(*R['shape'],3),0).sum(-2); nn /= np.maximum(np.linalg.norm(nn,axis=-1,keepdims=True),1e-6)
    return dict(x=R['x'],y=R['y'],shape=R['shape'],hit=hit,cov=cov,dp=dp,outline=border|cr,li=li,hp=hp,n=n,nc=nc,q=q,th=th,along=al,edge=edge,cell=cell,
                cam=cam,edge2=edge2,cell2=cell2,grain=grain,ids=ids,idx=idx,px=(yy,xx),P=p,R=pr_,pid=pid,normal=nn,yaw=yaw)

def _full(v,hit,shape):
    a = np.zeros(len(hit)); a[hit] = v; return a.reshape(shape)
