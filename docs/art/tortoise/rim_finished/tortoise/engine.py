"""Camera, marching and pixel resolve. Same conventions as the approved Mantis engine:
1.4 px per unit, 24 degree pitch, 2x2 samples, coverage >= 3 of 4, one averaged light value cut
into five bands, one-pixel ink outline plus ink where depth jumps by more than 3 units."""
import ctypes as ct, hashlib, os, subprocess, sys, tempfile
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, 'core'))
import sdf3d as S3                       # unmodified Mantis production module (camera + light)
from .shell import CShell
W, H, PIVOT, SCALE, PITCH = 240, 192, (120, 138), 1.4, 24
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': -25}
AO = .36                                 # occlusion strength; 0 = exactly the Mantis light
DT = np.dtype([('a','f8',3),('b','f8',3),('r1','f8'),('r2','f8'),('blend','f8'),('E','f8',9),('R','f8',9),('o','f8',3),('pamp','f8'),('psize','f8'),
               ('kind','i4'),('grp','i4'),('pat','i4'),('pad','i4')])
_lib = None
def lib():
    global _lib
    if _lib is None:
        src = os.path.join(HERE, 'core', 'raymarch.c'); tag = hashlib.sha1(open(src, 'rb').read()).hexdigest()[:12]
        so = os.path.join(tempfile.gettempdir(), f'tortoise_raymarch_{tag}_{os.getuid() if hasattr(os,"getuid") else 0}.so')
        if not os.path.exists(so):
            for cc, omp in (('gcc',['-fopenmp']),('clang',['-fopenmp']),('gcc',[]),('clang',[]),('cc',[])):
                tmp = f'{so}.{os.getpid()}'
                try: subprocess.run([cc,'-O3','-fno-math-errno','-ffp-contract=off','-shared','-fPIC',*omp,src,'-o',tmp,'-lm'],check=True,capture_output=True); os.replace(tmp, so); break
                except (OSError, subprocess.CalledProcessError): pass
            else: raise RuntimeError('A C compiler (gcc or clang) is required')
        L = ct.CDLL(so); L.dome_y.restype = L.rim_lift.restype = ct.c_double; L.dome_y.argtypes = [ct.c_void_p,ct.c_double,ct.c_double]; L.rim_lift.argtypes = [ct.c_void_p,ct.c_double]
        L.shell_sample.argtypes = [ct.c_void_p,ct.c_void_p,ct.c_int,ct.c_void_p,ct.c_void_p]; L.scene_sample.argtypes = [ct.c_void_p,ct.c_int,ct.c_int,ct.c_void_p,ct.c_int,ct.c_void_p,ct.c_int,ct.c_void_p]
        _lib = L
    return _lib

def pack(prims):
    A = np.zeros(max(len(prims), 1), DT)
    for i, p in enumerate(prims):
        for k in DT.names:
            if k in p: A[i][k] = np.ravel(p[k]) if np.ndim(p[k]) else p[k]
    return A

def capture(model, yaw, pivot=PIVOT, scale=SCALE, size=(W, H), shell=True, pitch=PITCH, ao=AO):
    """March the whole creature once for this yaw. Nothing is mirrored or reused between yaws."""
    w, h = size; n = w*h*4; cam = S3.Camera(w, h, pivot, yaw=yaw, pitch=pitch, scale=scale, ss=2); A = pack(model['prims'])
    P = lambda a: a.ctypes.data_as(ct.c_void_p); r, u, f, L = [np.ascontiguousarray(a, dtype=float) for a in (cam.right, cam.up, cam.fwd, S3.LIGHT)]; D = ct.c_double
    args = (P(A), len(model['prims']), int(A['grp'].max())+1, ct.byref(model['shell']), int(shell), w, h, D(pivot[0]), D(pivot[1]), D(scale), P(r), P(u), P(f), P(L), D(ao))
    on_card = getattr(lib(), 'merged', None)      # the GPU can merge the four rays itself
    done = on_card(*args) if on_card else None
    if done is not None:
        return _resolve(cam, *_from_card(*done))
    z = lambda *s, t=float: np.zeros(s, t); hit = z(n, t=np.uint8); t = z(n); li = z(n); nc = z(n,3); aoo = z(n); grp = z(n, t=np.int32); ids = z(n, t=np.int32); loc = z(n,3); sc = z(n,6)
    lib().tr(*args, P(hit), P(t), P(li), P(nc), P(aoo), P(grp), P(ids), P(loc), P(sc))
    H4 = hit.astype(bool).reshape(h, w, 4); cnt = H4.sum(-1); cov = cnt >= 3; T = np.where(H4, t.reshape(h, w, 4), np.inf); k = T.argmin(-1)
    pick = lambda a: np.take_along_axis(a.reshape(h, w, 4, -1), k[..., None, None], 2)[:, :, 0]
    G = np.where(H4, grp.reshape(h, w, 4), -1); g = pick(grp)[..., 0]; same = H4 & (G == g[..., None]); m = np.maximum(same.sum(-1), 1)
    avg = lambda a: np.where(same, a.reshape(h, w, 4), 0).sum(-1)/m
    dep = np.where(cov, np.where(H4, t.reshape(h, w, 4), 0).sum(-1)/np.maximum(cnt, 1), np.inf)
    s = pick(sc)
    return _resolve(cam, cov, dep, g, pick(ids)[..., 0], pick(loc), avg(li), avg(aoo), np.where(same[..., None], nc.reshape(h, w, 4, 3), 0).sum(2), s, avg(sc[:,1]))

def _from_card(sums, picked, ids):
    """The card's sums and nearest-ray values, as the same buffers the NumPy merge makes."""
    cnt, m = sums[..., 0], sums[..., 1]; cov = cnt >= 3; v = picked.astype(float)
    dep = np.where(cov, sums[..., 2]/np.maximum(cnt, 1), np.inf)
    s = np.stack([v[..., 5], v[..., 5], v[..., 6], v[..., 7], v[..., 8], v[..., 9]], -1)     # sc[1] comes as its sum
    return cov, dep, picked[..., 0].astype(np.int32), ids, v[..., 2:5].copy(), sums[..., 3]/m, sums[..., 4]/m, sums[..., 5:8].copy(), s, sums[..., 8]/m

def _resolve(cam, cov, dep, g, pid, loc, light, ao, nn, s, seam):
    """Outline, creases and the normal, from the merged pixels."""
    pad = np.pad(cov, 1); border = cov & ~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
    dq = np.pad(np.where(cov, dep, 1e9), 1, constant_values=1e9); cr = np.zeros_like(cov)
    for sl in ((slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))):
        with np.errstate(invalid='ignore'): cr |= (dq[sl]-dep) > 3
    nn /= np.maximum(np.linalg.norm(nn, axis=-1, keepdims=True), 1e-6)
    return dict(cov=cov, depth=dep, light=light, ao=ao, normal=nn, grp=g, pid=pid, loc=loc, border=border, crease=cr & cov & ~border,
                scute=np.where(g == 99, s[..., 0], -1).astype(int), seam=seam, cen=s[..., 2], ring=s[..., 3], rim=s[..., 4], yl=s[..., 5], cam=cam)
