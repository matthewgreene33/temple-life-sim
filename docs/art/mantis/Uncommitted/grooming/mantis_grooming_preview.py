"""Art-only procedural grooming experiment. Run from the accessory development
checkout (not the archived baseline). No permanent engine modifications.
All frames are newly raymarched via mantis.generator.render, not interpolated images.
"""
import os, sys, math, json, time
from pathlib import Path
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
os.environ['OPENBLAS_NUM_THREADS']='1'
os.environ['OMP_NUM_THREADS']='1'
import numpy as np
from PIL import Image
from scipy.optimize import brentq
import mantis
from mantis import generator as G
import beast_mantis as B
from sdf3d import rot_x,rot_y
from threadpoolctl import threadpool_limits
FPS=24
FRAMES=96
ANIM='groom_idle'
SPEC=G.Spec(body='classic',head='crowned',jaw='classic',antenna='feather',scythe='classic',eyes='jade',material='living_wood',accessories=('Spread wings',),inherit_accessory_materials=True,yaw=-25)
ORIG_POSE=B.pose
ORIG_ARM=B.arm_angles

def ease(x):
    x=np.clip(x,0.,1.); return x*x*(3-2*x)

def envelope(t): return ease((t-.18)/.18)*(1-ease((t-.77)/.18))

def pose(anim,frame):
    if anim!=ANIM: return ORIG_POSE(anim,frame)
    t=frame/6.; e=envelope(t); ph=2*math.pi*t*2
    # Keep feet planted, dip the head slightly and counterbalance the reach.
    return B.v(0,.24*math.sin(2*ph)-.65*e,.22*math.sin(ph)),1.25*math.sin(ph)+3.5*e,1.6*math.sin(ph),2.1*math.sin(2*ph)+1.3*e*math.sin(2*math.pi*(t-.36)/.205)

def joints(p,sign):
    a,b,sweep,c,h=p; s=sign
    e=B.v(s*3,34,8)+rot_x(a)@B.v(s*9,-15,7)
    w=e+rot_y(s*sweep)@rot_x(b)@B.v(s*6,22,10)
    R=rot_y(s*h)@rot_x(c)
    j=w+R@B.v(-s*8,-11,7); tip=w+R@B.v(-s*13,-21,4)
    return w,j,tip

# Approach the opposing blade surface along its length instead of crossing the arms.
# Both scythes retain their original length and radius. Solve inward sweep against
# sampled 3D centreline separation at the contact pose.
def separation(p,q):
    a=np.asarray(joints(p,1)); b=np.asarray(joints(q,-1)); u=np.linspace(0,1,21)
    def sample(x):
        pts=np.concatenate([x[0]+(x[1]-x[0])*u[:,None],x[1]+(x[2]-x[1])*u[:,None]])
        rad=np.r_[2.2-.6*u,1.6-1.35*u]
        return pts,rad
    x,r=sample(a);y,s=sample(b)
    return np.min(np.linalg.norm(x[:,None]-y[None,:],axis=-1)-r[:,None]-s[None,:])

def full_pair(t):
    stroke=math.sin(2*math.pi*(t-.36)/.205)
    # One blade moves in counterphase to the other, like rubbing the forelegs.
    # The asymmetric pitch moves the contact up and down the cutting edge.
    p=np.array([-16+5*stroke,9-5*stroke,-43.,-5+7*stroke,34.])
    q=np.array([-16-5*stroke,9+5*stroke,-43.,-5-7*stroke,34.])
    def f(delta):
        P=p.copy();Q=q.copy();P[2]+=delta;Q[2]+=delta
        return separation(P,Q)-.35
    # The first approach from the outside, not a solution after interpenetration.
    # Find a bracket from open to close; deterministic across frames.
    xs=np.linspace(23,-12,19)
    delta=0.
    for lo,hi in zip(xs[:-1],xs[1:]):
        if f(lo)>=0 and f(hi)<=0:
            delta=brentq(f,hi,lo,xtol=.001);break
    else: delta=xs[int(np.argmin([abs(f(x)) for x in xs]))]
    p[2]+=delta;q[2]+=delta
    return p,q

def arm_angles(anim,frame,sign):
    if anim!=ANIM: return ORIG_ARM(anim,frame,sign)
    t=frame/6.; e=envelope(t); rest=np.asarray(ORIG_ARM('idle',2*frame,sign))*0.55
    if e<1e-9:return tuple(rest)
    p,q=full_pair(t)
    return tuple(rest*(1-e)+(p if sign>0 else q)*e)

# Legacy helpers import pose/arm_angles directly. Replace every alias in this
# process only, so every geometry/attachment uses the same procedural motion.
for mod in list(sys.modules.values()):
    if mod is None: continue
    d=vars(mod)
    if d.get('pose') is ORIG_POSE:d['pose']=pose
    if d.get('arm_angles') is ORIG_ARM:d['arm_angles']=arm_angles

def render(i):
    with threadpool_limits(limits=1):
        f=G.render(replace(SPEC,anim=ANIM,frame=6*i/FRAMES))
        return i,f.rgb

if __name__=='__main__':
    out=Path('/mnt/data/mantis_grooming_frames');out.mkdir(exist_ok=True)
    ids=[0,24,34,42,50,60,74,88] if '--preview' in sys.argv else list(range(FRAMES))
    start=time.monotonic()
    with ProcessPoolExecutor(max_workers=6) as pool:
        for i,rgb in pool.map(render,ids):
            Image.fromarray(rgb).save(out/f'{i:03}.png');print(i,round(time.monotonic()-start,1),flush=True)
    print('complete',flush=True)
