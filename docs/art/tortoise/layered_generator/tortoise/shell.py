"""Shell architecture: profile -> scutes -> relief -> anchors.

Shell frame (metres-free model units): origin = centre of the rim plane, +x = creature's left
at yaw 0 screen-right, +y up, +z toward the head. Everything below is stored in this frame, so
scutes keep one identity and one shape whatever the pose or camera does.

Scute identities are stable integers:
  0..4   vertebral V1 (neck) .. V5 (tail)
  5..8   costal C1..C4, right-hand side (+x);  9..12 costal C1..C4, other side (-x)
  13     nuchal (over the neck); 14..24 marginal M1..M11 on +x; 25 supracaudal; 26..36 M11..M1 on -x
"""
from dataclasses import dataclass, asdict
import ctypes as ct, math
import numpy as np
MS = 64

@dataclass
class ShellSpec:
    # --- profile
    W: float=29.; Lf: float=36.; Lb: float=37.; H: float=31.   # half width, front, back, dome height
    n: float=2.25      # plan outline: 2 ellipse, >2 squarer
    a: float=2.3; b: float=2.1      # dome meridian: higher = fuller shoulders
    egg: float=-.06    # >0 wider toward the head, <0 wider toward the tail
    shift: float=0.    # >0 leans the apex back
    tiered: bool=False  # experimental continuous meridian; off preserves legacy geometry
    # --- rim
    flare: float=.06; fh: float=6.     # outward flare and how high it reaches
    liftf: float=5.; liftb: float=2.5; lfs: float=.45; lbs: float=.55   # arches over neck and tail
    thick: float=2.2; skirt: float=1.6; legarch: float=0.
    mw: float=7.8      # marginal scute height
    serr: float=1.2    # how far each marginal edge juts
    # --- scute relief
    bulge: float=1.3; groove: float=1.0; gw: float=.85
    pyr: float=0.; pyroff: float=0.; ring: float=.16; ringsp: float=5.2    # ringsp = growth rings per plate
    # --- ridges
    keel: float=0.; lkeel: float=0.
    wear: float=.25
    vwidth: float=0.   # power weight on vertebrals: wider / narrower midline plates
    costal_u: float=.60
    # --- independent switches; the profile, size and anchors are the same in every combination
    layout: int=0     # 0 legacy, 1 giant, 2 shingle, 3 pyramid, 4 rubble, 5 mosaic
    shingle: float=0.  # asymmetric plate relief, not separate overlapping solids
    scutes: bool=True      # the 13 large plates on the dome
    rimseg: bool=True      # the 24 segments round the edge

class CShell(ct.Structure):
    _fields_ = [('Rm',ct.c_double*9),('c',ct.c_double*3)]+[(k,ct.c_double) for k in
        ('W','Lf','Lb','H','n','a','b','egg','shift','flare','fh','liftf','liftb','lfs','lbs','thick','skirt','legarch','mw',
         'bulge','groove','gw','pyr','pyroff','ring','ringsp','serr','keel','lkeel','wear','scutes','rimseg','tiered','shingle')]+\
        [('ni',ct.c_int),('nm',ct.c_int),('s',(ct.c_double*3)*MS),('w',ct.c_double*MS),('inr',ct.c_double*MS)]

NAMES = [f'V{i+1}' for i in range(5)]+[f'C{i+1}+' for i in range(4)]+[f'C{i+1}-' for i in range(4)]+\
        ['nuchal']+[f'M{i+1}+' for i in range(11)]+['supracaudal']+[f'M{i}-' for i in range(11,0,-1)]

def outline(sp, th):
    """Rim point at plan angle th (0 = head, +90deg = +x)."""
    s, c = math.sin(th), math.cos(th); L = sp.Lf if c > 0 else sp.Lb
    k = (abs(s)**sp.n+abs(c)**sp.n)**(-1/sp.n); z = c*k
    return np.array([s*k*sp.W*(1+sp.egg*z)*(1+sp.flare), 0., z*L*(1+sp.flare)])

def build(sp, lib, R=np.eye(3), c=np.zeros(3)):
    """Compile a ShellSpec and its body pose into the C struct."""
    S = CShell()
    for k, v in asdict(sp).items():
        if hasattr(S, k): setattr(S, k, float(v))
    S.Rm[:] = np.asarray(R).T.ravel(); S.c[:] = c
    top = lambda x, z: np.array([x, lib.dome_y(ct.byref(S), x, z), z])
    pts, w = [], []
    # vertebrals: near-equal spacing along the dorsal arc, end plates a little longer
    for f in (.70, .36, -.01, -.385, -.72):
        z = f*(sp.Lf if f > 0 else sp.Lb); pts.append(top(0, z)); w.append(sp.vwidth)
    # costals: staggered half a plate, so vertebrals come out hexagonal as in life
    for sgn in (1, -1):
        for f, u in ((.50,.56),(.165,.64),(-.205,.64),(-.555,.54)):
            z = f*(sp.Lf if f > 0 else sp.Lb); pts.append(top(sgn*sp.W*sp.costal_u/.60*u, z)); w.append(0.)
    if sp.layout:
        pts,w=[],[]
        def seed(u,f,weight=0.):
            z=f*(sp.Lf if f>0 else sp.Lb)
            pts.append(top(u*sp.W,z)); w.append(weight)
        if sp.layout==1:
            for f in (.60,0.,-.60): seed(0,f,22.)
            for sign in (1,-1):
                for f in (.30,-.35): seed(sign*.71,f)
        elif sp.layout==2:
            for row,f in enumerate((.78,.48,.16,-.17,-.50,-.79)):
                for u in ((-.49,.49) if row%2==0 else (-.70,0,.70)):
                    if abs(f)>.65 and abs(u)>.55: u*=.70
                    seed(u,f)
        elif sp.layout==3:
            for f in (.62,.20,-.24,-.67): seed(0,f,8.)
            for sign in (1,-1):
                for f in (.42,-.04,-.50): seed(sign*.65,f)
        elif sp.layout==4:
            for u,f,wgt in ((-.09,.77,4),(.13,.36,24),(-.10,-.12,12),(.08,-.65,10),(-.49,.55,8),(.60,.57,-7),(-.73,.16,10),(.68,.20,0),(-.46,-.23,-10),(.43,-.15,9),(-.75,-.45,-2),(.72,-.46,7),(-.37,-.78,0),(.36,-.76,-9),(.20,.85,-14),(-.63,-.03,-14),(.55,-.65,-15)):
                seed(u,f,wgt)
        elif sp.layout==5:
            for row,f in enumerate((.83,.59,.30,0.,-.30,-.59,-.83)):
                us=(-.38,.0,.38) if abs(f)>.7 else ((-.72,-.36,0,.36,.72) if row%2==0 else (-.77,-.26,.26,.77))
                for u in us: seed(u,f)
        else: raise ValueError(f'unknown scute layout {sp.layout}')
    ni = len(pts)
    # marginals: equal arc length round the true rim
    th = np.linspace(0, 2*np.pi, 1441); P = np.array([outline(sp, t) for t in th]); arc = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    for i in range(24):
        q = P[np.searchsorted(arc, arc[-1]*i/24)].copy(); q[1] = lib.rim_lift(ct.byref(S), float(q[2]))+sp.mw*.45; pts.append(q); w.append(0.)
    S.ni, S.nm = ni, 24
    pts = np.array(pts)
    for i, p in enumerate(pts): S.s[i][:] = p; S.w[i] = w[i]; S.inr[i] = 1.
    # inradius: greatest seam distance anywhere on that plate, sampled on the real surface
    d, o = sample(lib, S, surface_points(sp, lib, S)); ids = o[:, 0].astype(int)
    for i in range(ni+24):
        m = ids == i; S.inr[i] = float(o[m, 1].max()) if m.any() else 4.
    for i in range(ni):                      # interior plates: distance from marginal band to the growth centre
        q = np.array(pts[i])@np.asarray(R).T+c; S.inr[i] = max(3., float(sample(lib, S, q[None])[1][0, 4])-(sp.mw if sp.rimseg else -2.5))
    return S

def surface_points(sp, lib, S, nt=180, nr=60):
    """Points on the bare dome in WORLD space (for inradius and attachment checks)."""
    out = []
    for t in np.linspace(0, 2*np.pi, nt, endpoint=False):
        o = outline(sp, t)/(1+sp.flare)
        for r in np.linspace(.02, .995, nr): x, z = o[0]*r, o[2]*r; out.append((x, lib.dome_y(ct.byref(S), x, z), z))
        for y in np.linspace(0, sp.mw, 6): q = outline(sp, t); out.append((q[0]*.995, lib.rim_lift(ct.byref(S), float(q[2]))+y, q[2]*.995))
    R = np.array(S.Rm[:]).reshape(3, 3); return np.array(out)@R+np.array(S.c[:])

def sample(lib, S, w):
    w = np.ascontiguousarray(w, float); d = np.zeros(len(w)); o = np.zeros((len(w), 6))
    lib.shell_sample(ct.byref(S), w.ctypes.data, len(w), d.ctypes.data, o.ctypes.data); return d, o

def anchors(sp, lib, S):
    """Shell attachment points in WORLD space: position, outward normal, scute name. Solved on the finished
    relief surface by marching inward, so an accessory rests on the plate itself, not on the bare dome."""
    R = np.array(S.Rm[:]).reshape(3, 3); C = np.array(S.c[:]); out = {}
    names = NAMES if not sp.layout else [f"plate_{i:02d}" for i in range(S.ni)]+NAMES[13:]
    for i, name in enumerate(names):
        p = np.array(S.s[i][:]); n = p-np.array([0, 2., p[2]*.55]) if i < S.ni else np.array([p[0], 2., p[2]]); n /= np.linalg.norm(n)
        q = (p+n*14)@R+C; nw = n@R
        for _ in range(120): q = q-nw*float(sample(lib, S, q[None])[0][0])*.6
        e = .3; g = np.array([sample(lib, S, (q+e*v)[None])[0][0]-sample(lib, S, (q-e*v)[None])[0][0] for v in np.eye(3)])
        out[name] = dict(pos=q, normal=g/np.linalg.norm(g), id=i)
    return out
