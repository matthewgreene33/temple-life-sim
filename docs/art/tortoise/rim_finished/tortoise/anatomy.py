"""Species anatomy. Candidates are data; `build` turns one into posed primitives, a shell and anchors.

Frames. Every primitive hangs on a named frame and its surface pattern is evaluated in that frame's own
coordinates, so relief and pigment travel with the part.
  body  : shell frame, origin at the centre of the rim plane          neckN : segment frames along the neck
  head  : origin at the cranium centre, +z out of the snout           <leg>_up/_lo/_foot : limb segments
  tailN : segment frames along the tail
Ground is y = 0, the creature faces +z, +x is screen-right at yaw 0 (same as the Mantis).
"""
import math
from dataclasses import dataclass, field, replace
import numpy as np
from . import engine, shell as SH
from .heads import NATURAL_HEADS, build_head
from .fantasy_heads import FANTASY_HEADS,build_fantasy_design
from .claws import attach_claw
V = lambda *a: np.array(a, float)
SKIN, CLAW, EYE, PLASTRON = 0, 1, 2, 3

@dataclass
class Frame:
    R: np.ndarray; c: np.ndarray             # columns of R are the local axes in world space
    def at(self, p): return self.R@np.asarray(p, float)+self.c

def rx(d): t=math.radians(d); c,s=math.cos(t),math.sin(t); return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def ry(d): t=math.radians(d); c,s=math.cos(t),math.sin(t); return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def rz(d): t=math.radians(d); c,s=math.cos(t),math.sin(t); return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def seg(a, b, ref):
    """Segment frame: +z runs a->b, +y is the side nearest `ref`."""
    z = b-a; z = z/np.linalg.norm(z); y = ref-z*(ref@z); y /= np.linalg.norm(y); return Frame(np.stack([np.cross(y, z), y, z], 1), np.asarray(a, float))

@dataclass
class Tortoise:
    name: str='A'; title: str=''
    shell: SH.ShellSpec=field(default_factory=SH.ShellSpec)
    rim: float=17.                           # height of the rim plane above the ground
    tilt: float=0.                           # nose-up pitch of the whole body
    # limbs: hip and knee in body / world units, radii down the column
    fhip: tuple=(14,-3,19); fknee: tuple=(23,8.5,27); ffoot: tuple=(22.5,0,31); frad: tuple=(8.6,7.6,6.4); fpaw: tuple=(6.9,3.6,7.2)
    hhip: tuple=(13,-3,-20); hknee: tuple=(22,11,-21); hfoot: tuple=(20.5,0,-25); hrad: tuple=(9.2,8.4,7.2); hpaw: tuple=(7.4,3.6,7.4)
    toe: float=20.                           # feet turn out by this many degrees
    claw: float=1.
    claw_profile: str | None=None
    leg_profile: str | None=None; leg_exact: bool=False; leg_shield: float=1.; leg_muscle: float=0.
    # neck: control points relative to the shell frame; head follows the last one
    neck: tuple=((0,-3,20),(0,-2.5,34),(0,5.5,45)); nrad: tuple=(8.6,7.2,6.4); wrinkle: float=.55
    neck_arc_texture: bool=False; wrinkle_spacing: float=4.6; neck_hood: float=0.; full_skin_wrinkles: bool=False
    head_scale: float=1.15; head_len: float=1.; head_w: float=1.; head_pitch: float=4.; beak: float=1.; brow: float=1.
    eye_style: str | None=None
    face_accessory: str | None=None
    face_accessory_material: str | None=None
    head: str='current'                      # see HEADS
    tail: tuple=((0,-2,-32),(2,-8,-41),(5,-12,-46)); trad: tuple=(4.6,2.8,1.)
    tailridge: float=0.
    tail_profile: str | None=None
    tail_length: float=1.
    tail_material: str | None=None
    scale: float=4.2; scale_amp: float=.28
    # Independent material slots, None preserves legacy or inherits shell.
    skin_material: str | None=None; shell_material: str | None=None
    scute_material: str | None=None; rim_material: str | None=None; claw_material: str | None=None

@dataclass
class Pose:
    """Offsets from the standing rest pose. Feet stay where they are planted unless moved explicitly."""
    body: tuple=(0,0,0); body_pitch: float=0.; neck: tuple=(0,0,0); head_yaw: float=0.; head_pitch: float=0.
    jaw_open: float=0.; body_roll: float=0.
    foot_yaw: dict=field(default_factory=dict)
    foot_pitch: dict=field(default_factory=dict)
    leg_reserve: float=1.
    feet: dict=field(default_factory=lambda: dict(fl=(0,0,2.5), fr=(0,0,-2.5), hl=(0,0,-2.), hr=(0,0,2.)))

def ik(h, f, l1, l2, pole):
    d = f-h; L = np.linalg.norm(d); L2 = min(L, (l1+l2)*.9995); u = d/L; x = (l1*l1-l2*l2+L2*L2)/(2*L2); r = math.sqrt(max(l1*l1-x*x, 0)); q = pole-u*(pole@u); return h+u*x+q/np.linalg.norm(q)*r

def catmull(P, rad, n):
    P = np.array(P, float); Q = np.vstack([2*P[0]-P[1], P, 2*P[-1]-P[-2]]); out = []; rr = []
    for i in range(len(P)-1):
        for t in np.linspace(0, 1, n, endpoint=False):
            a,b,c,d = Q[i:i+4]; out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3)); rr.append(rad[i]*(1-t)+rad[i+1]*t)
    return np.array(out+[P[-1]]), rr+[rad[-1]]

# Heads share one frame, one neck joint and one overall size. Units are head units (multiplied by head_scale).
HEADS = {
 'current': None,
 'elder':    dict(skull=(5.8,4.5,6.9), snout=(4.4,3.6,6.6), brow=((3.9,3.0,2.9),(2.1,1.1,3.1),14,5), eye=((4.1,.9,3.6),(2.0,2.2,2.5)), cheek=(2.9,3.2,4.3),
                  jaw=(3.3,2.3,5.4,-3.7), beak=((0,-.9,7.3),(3.3,2.7,2.9)), hook=((0,-1.5,8.9),(0,-3.5,9.4),1.7,.95), chin=((0,-4.1,5.9),(2.2,1.3,2.3)), mouth=-2.3, edge=6.5, nostril=(1.05,.55,9.2), browline=(2.95,.18)),
 'sage':     dict(skull=(5.3,4.3,7.2), snout=(4.0,3.0,7.4), brow=((3.6,2.85,3.1),(1.8,1.0,3.5),10,8), eye=((3.8,.8,3.7),(1.9,2.1,2.5)), cheek=(2.5,2.9,4.5),
                  jaw=(3.0,2.0,6.0,-3.5), beak=((0,-1.0,8.1),(2.8,2.4,3.0)), hook=((0,-1.5,9.9),(0,-3.8,10.5),1.4,.8), chin=((0,-3.8,6.6),(1.9,1.2,2.5)), mouth=-2.2, edge=7.1, nostril=(.9,.35,10.0), browline=(2.8,.24)),
 'guardian': dict(skull=(6.4,4.7,6.7), snout=(4.9,4.3,6.0), brow=((4.3,3.2,2.9),(2.5,1.4,3.1),18,3), eye=((4.55,.95,3.6),(2.1,2.2,2.5)), cheek=(3.5,3.8,4.4),
                  jaw=(4.0,2.9,5.0,-3.8), beak=((0,-.9,6.8),(4.0,3.1,2.9)), hook=((0,-1.8,8.4),(0,-4.1,8.9),2.1,1.25), chin=((0,-4.4,5.3),(2.7,1.5,2.4)), mouth=-2.5, edge=6.0, nostril=(1.3,.75,8.8), browline=(3.1,.12)),
}
HEADS.update(NATURAL_HEADS)
HEADS.update(FANTASY_HEADS)

def mature_head(f, E, C):
    E((0,.2,-1.5), f['skull'], blend=3.)
    a, b, z, = f['snout']; C((0,-.1,2.6),(0,-.9,z), a, b, blend=2.2)
    (bx,by,bz), br, roll, dip = f['brow']; (ex,ey,ez), er = f['eye']
    for sg in (1,-1):
        E((sg*3.9,-1.7,-2.4), f['cheek'], blend=1.8)
        E((sg*(ex-.3),ey-2.6,ez-.1),(1.8,.9,2.5), blend=.9)                    # lower lid
        E((sg*bx,by,bz), br, rot=rz(-sg*roll)@rx(dip), blend=.8)                # brow shelf, dips toward the beak
    a, b, z, y = f['jaw']; C((0,y,-1.8),(0,y+.2,z), a, b, own='jaw', blend=.7)
    E(*f['chin'], own='beak', blend=.5); E(*f['beak'], own='beak', blend=.45)
    a, b, r1, r2 = f['hook']; C(a, b, r1, r2, own='beak', blend=.9)
    for sg in (1,-1): E((sg*ex,ey,ez), er, own='eyes', grp=EYE)

def build(T, pose=None):
    pose = pose or Pose(); prims, owner, frames = [], [], {}
    body = Frame(rz(pose.body_roll)@rx(-T.tilt-pose.body_pitch), V(0,T.rim,0)+V(*pose.body)); frames['body'] = body
    def add(own, fr, kind, *g, grp=SKIN, blend=0., pat=0, amp=0., size=3., rot=None):
        R = fr.R if rot is None else fr.R@rot
        p = dict(kind=kind, grp=grp, blend=blend, pat=pat, pamp=amp, psize=size, R=fr.R.T, E=R.T)
        if kind == 0: p.update(a=fr.at(g[0]), b=V(*g[1]), o=V(*g[0]))
        else: p.update(a=fr.at(g[0]), b=fr.at(g[1]), r1=g[2], r2=g[3], o=V(*g[0]))
        prims.append(p); owner.append(own); return p
    s = T.shell; sc, sa = T.scale, T.scale_amp
    # ---- trunk inside the shell, and the plastron
    add('torso', body, 0, (0,1,0), (s.W*.80, 8.5, (s.Lf+s.Lb)*.40))
    add('plastron', body, 0, (0,-2.2,-3), (s.W*.66, 4.6, (s.Lf+s.Lb)*.36), grp=PLASTRON)
    for sg in (1,-1): add('plastron', body, 0, (sg*s.W*.58,-1.0,-3), (s.W*.34, 3.6, s.Lf*.36), grp=PLASTRON, blend=3.)
    # ---- limbs: fixed segment lengths, planted feet
    for nm, hp, kn, ft, rad, paw, fore in (('f',T.fhip,T.fknee,T.ffoot,T.frad,T.fpaw,True),('h',T.hhip,T.hknee,T.hfoot,T.hrad,T.hpaw,False)):
        for side, sg in (('l',1),('r',-1)):
            own = nm+side+'_leg'; m = V(sg,1,1); hr = V(*hp)*m+V(0,T.rim,0); kr = V(*kn)*m; fr_ = V(*ft)*m+V(0,paw[1]*1.15,0)
            l1, l2 = 1.09*np.linalg.norm(kr-hr), 1.09*np.linalg.norm(fr_-kr);   # 9% bend in reserve
            hip = body.at(V(*hp)*m); foot = fr_+V(*pose.feet.get(nm+side,(0,0,0)))
            if T.leg_exact:
                # Rest knee is an explicit anatomical anchor. Use the same two lengths for IK.
                fr_[1]=max(fr_[1],rad[2],paw[1]*1.25)
                foot=fr_+V(*pose.feet.get(nm+side,(0,0,0)))
                l1,l2=pose.leg_reserve*np.linalg.norm(kr-hr),pose.leg_reserve*np.linalg.norm(fr_-kr)
                knee=kr if pose.leg_reserve==1. and np.allclose(hip,hr) and np.allclose(foot,fr_) else ik(hip,foot,l1,l2,kr-(hr+fr_)/2)
            else: knee = ik(hip, foot, l1, l2, kr-(hr+fr_)/2)
            ref = V(sg*.35,0,1) if fore else V(sg*.8,0,.5)
            up, lo = seg(hip, knee, ref+V(0,.3,0)), seg(knee, foot, ref); frames[own+'_up'], frames[own+'_lo'] = up, lo; L1, L2 = l1, np.linalg.norm(foot-knee)
            add(own, up, 1, (0,0,0), (0,0,L1), rad[0], rad[1], blend=2.5, pat=1, amp=sa*.8, size=sc)
            add(own, lo, 1, (0,0,0), (0,0,L2), rad[1], rad[2], blend=2.2, pat=3 if fore else 1, amp=sa*(1.5 if fore else 1), size=sc)
            if fore and T.leg_shield:
                k=T.leg_shield
                add(own, lo, 0, (0,rad[1]*.28*k,L2*.45), (rad[1]*.98*k, rad[1]*.80*k, L2*.62), blend=2., pat=3, amp=sa*1.5, size=sc)
            if T.leg_muscle:
                k=T.leg_muscle
                add(own,up,0,(0,rad[0]*.18,L1*.34),(rad[0]*(.88+.23*k),rad[0]*(.85+.25*k),max(rad[0]*.72,L1*.48)),blend=1.6,pat=1,amp=sa,size=sc)
            F = Frame(ry(sg*(T.toe if fore else T.toe*1.25)+pose.foot_yaw.get(nm+side,0.))@rx(pose.foot_pitch.get(nm+side,0.)), foot); frames[own+'_foot'] = F
            add(own, F, 0, (0,-paw[1]*.25,.8), (paw[0], paw[1], paw[2]), blend=2.6, pat=1, amp=sa*.8, size=sc)
            n = 3
            for i in range(n):
                t = math.radians((i-(n-1)/2)*(132/n)); d = V(math.sin(t),0,math.cos(t)); q = d*V(paw[0]-1.2,0,paw[2]-.9)+V(0,-paw[1]*.45,.8); k = T.claw
                if T.leg_exact:
                    # Keep the existing claw shape and count, but place toe roots at the ground contact plane.
                    # Wide/tall pads need an inset root to keep the toe attached to the curved pad.
                    inset=1.-.16*min(1.,max(0.,(paw[1]-3.5)/3.5))
                    q=d*V((paw[0]-1.2)*inset,0,(paw[2]-.9)*inset)+V(0,2.45-fr_[1],.8)
                add(own, F, 0, q, (2.6,2.3,2.6), blend=1.6)
                attach_claw(add,own+'_claws',F,q,d,paw,-fr_[1],k,T.claw_profile,CLAW)
    # ---- tail
    if T.tail_profile is not None:
        from .tails import attach_tail
        attach_tail(T,body,frames,add,catmull,seg,V)
    else:
        P, rr = catmull([body.at(p) for p in T.tail], T.trad, 4)
        for i in range(len(P)-1):
            f = seg(P[i], P[i+1], V(0,1,0)); frames[f'tail{i}'] = f; L = np.linalg.norm(P[i+1]-P[i]); add('tail', f, 1, (0,0,0), (0,0,L), rr[i], rr[i+1], blend=1.6, pat=1, amp=sa*.6, size=sc*.8)
            if T.tailridge and 0 < i: add('tail', f, 0, (0,rr[i]*.85,L*.5), (1.1,T.tailridge*rr[i]*.45,L*.42), blend=.5)
    # ---- neck
    nk = [body.at(p) for p in T.neck]; k = len(nk)
    nk = [p+V(*pose.neck)*(i/(k-1))**1.2 for i, p in enumerate(nk)]; P, rr = catmull(nk, T.nrad, 4)
    arc = 0.
    for i in range(len(P)-1):
        f = seg(P[i], P[i+1], V(0,1,0)); frames[f'neck{i}'] = f; L = np.linalg.norm(P[i+1]-P[i]); f2 = f
        add('neck', f2, 1, (0,0,0), (0,0,L), rr[i], rr[i+1], blend=2.2, pat=(5 if T.wrinkle else 0) if T.neck_arc_texture else 2, amp=T.wrinkle, size=T.wrinkle_spacing)
        if T.neck_arc_texture: prims[-1]['o']=V(0,0,arc)
        arc+=L
    if T.neck_hood:
        # Broad lateral cobra mantle. Attached in neck-local coordinates, not a shell accessory.
        i=int((len(P)-1)*.76); f=frames[f'neck{i}']; h=T.neck_hood
        add('neck',f,0,(0,0,0),(11.8*h,5.2*h,12.5*h),blend=2.5)
    # ---- head
    h = T.head_scale; hd = Frame(ry(pose.head_yaw)@rx(T.head_pitch+pose.head_pitch)@np.eye(3), P[-1]+V(0,1.2*h,3.2*h)); frames['head'] = hd; D = h*V(T.head_w,1,T.head_len)
    def E(c, r, own='head', rot=None, **kw): return add(own, hd, 0, V(*c)*D, V(*r)*D, rot=rot, **kw)
    def C(a, b, r1, r2, own='head', **kw): return add(own, hd, 1, V(*a)*D, V(*b)*D, r1*h, r2*h, **kw)
    face = HEADS[T.head]
    if T.eye_style is not None:
        from .eyes import fitted_face
        if not face or not face.get("natural"): raise ValueError("Independent eyes require a supported natural or supernatural head")
        face = fitted_face(face,T.eye_style)
    if T.head == 'current':
        E((0,.3,-1.2),(6.1,4.9,6.6), blend=3., pat=4, amp=.12, size=5.2)
        C((0,-.1,3.2),(0,-.9,7.4),4.5,3.3, blend=2.4)
        for sg in (1,-1):
            E((sg*3.9,-1.5,-2.2),(3.0,3.3,4.2), blend=2.)                                                     # jaw muscle
            E((sg*3.75,3.05,2.9),(2.2*T.brow,1.25*T.brow,3.7), rot=rz(-sg*14)@rx(2), blend=.9)                                    # brow shelf
            E((sg*3.9,-1.2,4.1),(1.9,.95,2.5), blend=.8)                                                       # lower lid
        C((0,-3.3,-1.5),(0,-3.0,6.2),3.5,2.3, own='jaw', blend=.9)
        C((0,-.3,8.2),(0,-.3-1.9*T.beak,9.0),2.3,1.15, own='beak', blend=1.1)
        for sg in (1,-1): E((sg*4.05,1.25,4.2),(2.2,2.35,2.75), own='eyes', grp=EYE)
    elif face.get("natural"):
        hinge=V(0,face['mouth']-.25,-3.6)*D
        jr=rx(pose.jaw_open)
        jaw=Frame(hd.R@jr,hd.at(hinge-jr@hinge)); frames['jaw']=jaw
        def articulated_E(c,r,own='head',rot=None,**kw):
            if own=='jaw': return add(own,jaw,0,V(*c)*D,V(*r)*D,rot=rot,**kw)
            return E(c,r,own=own,rot=rot,**kw)
        def articulated_C(a,b,r1,r2,own='head',**kw):
            if own=='jaw':return add(own,jaw,1,V(*a)*D,V(*b)*D,r1*h,r2*h,**kw)
            return C(a,b,r1,r2,own=own,**kw)
        build_head(face,articulated_E,articulated_C,EYE)
        if face.get('fantasy'):build_fantasy_design(face,articulated_E,articulated_C)
    else: mature_head(face, E, C)
    # Independent skin relief: hard beaks, eyes, claws and plastron excluded.
    if T.full_skin_wrinkles and T.wrinkle:
        for p, own in zip(prims, owner):
            if p['grp'] != SKIN or own in ('beak','eyelid'): continue
            if own == 'neck': pat, strength, spacing = 6, 1., T.wrinkle_spacing
            elif own.endswith('_leg'): pat, strength, spacing = 7, .85, T.wrinkle_spacing*.90
            elif own in ('head','jaw'): pat, strength, spacing = 8, .52, T.wrinkle_spacing*.71
            elif own == 'tail': pat, strength, spacing = 9, .64, T.wrinkle_spacing*.70
            else: pat, strength, spacing = 10, .85, T.wrinkle_spacing
            p.update(pat=pat,pamp=T.wrinkle*strength,psize=spacing)
    if T.face_accessory not in (None,'none'):
        from .face_accessories import sculpt
        sculpt(T,face,prims,owner,frames,D,add)
    S = SH.build(s, engine.lib(), body.R, body.c)
    return dict(prims=prims, owner=owner, frames=frames, shell=S, spec=T, D=D, face=face, jaw_open=pose.jaw_open)

def A():
    """Mountain Elder: the balanced giant. High, full dome, columnar legs, calm raised head."""
    return Tortoise('A','Mountain Elder',shell=SH.ShellSpec(W=30.5,H=29.5,a=2.5,shift=.04,liftf=8.5,lfs=.35))
def B():
    """Saddleback Sage: front of the shell swept up like a collar, long upright neck, tall forelegs."""
    s = SH.ShellSpec(W=25.5,Lf=35,Lb=35,H=25.5,n=2.15,a=2.2,b=2.0,egg=-.24,shift=.10,flare=.06,fh=6,liftf=17,liftb=1.5,lfs=.10,lbs=.6,mw=7.8,serr=1.5,bulge=1.2,ring=.15)
    return Tortoise('B','Saddleback Sage',shell=s,rim=21.5,tilt=3,fhip=(12,-1,20),fknee=(22,13,26),ffoot=(19,0,28),frad=(8,6.8,5.7),fpaw=(6.3,3.5,6.6),hhip=(12,-3,-18),hknee=(19.5,13,-19),hfoot=(17.5,0,-23),hrad=(8.6,7.6,6.6),hpaw=(6.8,3.5,6.9),
        neck=((0,-2,17),(0,2.5,35),(0,15,46),(0,29,48.5)),nrad=(8.8,6.8,5.5,5.1),head_scale=1.12,head_len=1.06,head_w=.94,head_pitch=8)
def C():
    """Stone Bastion: broad and low, squared plan, flared serrated skirt, enormous forearms, head carried low."""
    s = SH.ShellSpec(W=35,Lf=38,Lb=39,H=24.5,n=2.7,a=3.0,b=2.2,egg=-.03,flare=.10,fh=6.5,liftf=8.5,liftb=3.5,lfs=.4,lbs=.5,mw=8.2,serr=3.,bulge=1.5,ring=.2,groove=1.15,costal_u=.60)
    return Tortoise('C','Stone Bastion',shell=s,rim=15.5,fhip=(17,-4,21),fknee=(26,7,28.5),ffoot=(26,0,33),frad=(9.8,9.,7.6),fpaw=(8.1,3.9,8),hhip=(16.5,-4,-22),hknee=(25,8,-23),hfoot=(25,0,-27),hrad=(10,9,7.8),hpaw=(8.2,3.8,8),claw=1.2,
        neck=((0,-4,22),(0,-4,36),(0,2,48)),nrad=(9.4,8.2,7.5),head_scale=1.28,head_w=1.12,head_len=.96,brow=1.15,scale=4.8,scale_amp=.34)
def D():
    """Ridgeback Ancient: three rows of peaked plates, jagged rear rim, hooked beak, heavy ridged tail."""
    s = SH.ShellSpec(W=30,Lf=36,Lb=39,H=22.5,n=2.3,a=2.3,b=1.9,egg=-.14,shift=.12,flare=.08,fh=6,liftf=8.5,liftb=2,lfs=.35,mw=8.2,serr=3.2,bulge=.9,pyr=5.6,keel=1.4,lkeel=.5,ring=.2,groove=1.1)
    return Tortoise('D','Ridgeback Ancient',shell=s,rim=16.5,tilt=2,fhip=(14,-3,19),fknee=(23,8,27.5),ffoot=(23.5,0,32),frad=(8.6,7.7,6.4),hhip=(13.5,-3,-20),hknee=(22.5,11,-22),hfoot=(20.5,0,-27),claw=1.45,
        neck=((0,-3.5,20),(0,-3,34),(0,4,46)),nrad=(8.8,7.5,6.8),head_scale=1.25,head_w=1.04,head_len=1.1,beak=1.7,brow=1.3,head_pitch=6,
        tail=((0,-2,-32),(1,-7,-45),(6,-12,-56),(14,-14,-64)),trad=(5.4,4.2,2.6,.9),tailridge=1.2,scale=4.4,scale_amp=.34)
def simple(f):
    """Simplified surface: same skeleton and shell profile, no fine relief, bolder head, eyes and claws."""
    def g():
        T = f(); sh = replace(T.shell, ring=0., groove=.7, bulge=T.shell.bulge*.8, serr=T.shell.serr*.8)
        hk = (T.hknee[0]-1.8, T.hknee[1]-2.2, T.hknee[2])      # hind knee tucked a little further under the rim
        return replace(T, shell=sh, hknee=hk, scale=6.6, scale_amp=0., wrinkle=0., head_scale=T.head_scale*1.16, claw=T.claw*1.25)
    g.__doc__ = f.__doc__; return g
CANDIDATES = {k: simple(f) for k, f in dict(A=A, B=B, C=C, D=D).items()}
