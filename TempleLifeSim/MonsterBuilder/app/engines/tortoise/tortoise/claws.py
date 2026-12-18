"""Independent claw profiles; geometry stays in each existing foot frame."""
import math
import numpy as np
CLAWS={'natural':'Natural (original)','blunt':'Rounded Crusher','spade':'Excavator Spade','talon':'Raptor Talon','spear':'Spear Nails','reaper':'Reaper Hooks','cleaver':'Siege Cleavers','crescent':'Moon Reapers','lance':'Earthpiercer','antler':'Crown of Thorns','ramhoof':'Worldbreaker'}
def attach_claw(add, owner, F, q, d, paw, ground, k, profile, grp):
    if profile in (None,'natural'):
        add(owner,F,1,q+d*1.3+np.array([0,.1,0]),q+d*(2.3+1.5*k)+np.array([0,-1.1,0]),2.35,1.35,grp=grp)
        return
    s=float(np.clip((paw[0]/6.9)**.45,.83,1.25)); s *= .70 if profile in ('crescent','lance','antler','ramhoof') else 1.; U=np.array([0.,1.,0.]); ang=math.atan2(d[0],d[2]); c,si=math.cos(ang),math.sin(ang)
    R=np.array([[c,0,si],[0,1,0],[-si,0,c]])
    def pt(z,y,r): return q+d*(z*s)+U*(max(q[1]+y*s,ground+r+.09)-q[1])
    def chain(points):
        for (z,y,r),(zz,yy,rr) in zip(points,points[1:]):
            a,b=pt(z,y,r*s),pt(zz,yy,rr*s);r1,r2=r*s,rr*s
            assert np.linalg.norm(b-a)>abs(r1-r2),profile
            add(owner,F,1,a,b,r1,r2,grp=grp)
    def plate(z,y,w,h,l,pitch=0):
        a=math.radians(pitch);ca,sa=math.cos(a),math.sin(a);rot=R@np.array([[1,0,0],[0,ca,-sa],[0,sa,ca]])
        radii=np.array([w,h,l])*s; yr=np.linalg.norm(rot[1,:]*radii)
        add(owner,F,0,pt(z,y,yr),radii,grp=grp,rot=rot)
    if profile=='blunt': plate(2.9,.15,2.15,2.5,3.0,-8)
    elif profile=='spade':
        plate(4.1,-.45,2.45,1.2,4.9,-3);plate(6.0,-.5,2.1,.85,2.8,0)
    elif profile=='talon': chain([(1.0,0,1.65),(3.9,2.7,1.8),(7.0,3.0,1.55),(9.0,1.35,1.0),(9.7,-1.4,.40)])
    elif profile=='spear': chain([(1.0,0,1.9),(4.6,.35,1.65),(12.6,-.4,.25)])
    elif profile=='reaper': chain([(1.0,0,1.75),(3.5,4.0,1.9),(6.8,6.2,1.6),(9.8,4.2,1.1),(10.5,.0,.35)])
    elif profile=='cleaver':
        plate(3.8,1.15,2.05,3.4,4.4,-8);chain([(4.5,.8,2.1),(8.8,.35,1.55),(11.0,-.75,.5)])
    # Special, intentionally exaggerated silhouettes. All remain foot-local.
    elif profile=='crescent':
        # Broad sickle arc, sweeping forward from a tall knuckle, then down.
        chain([(.2,.2,2.5),(3.8,4.8,3.1),(8.0,8.5,3.0),(12.7,8.8,2.55),(17.3,6.0,2.1),(20.0,2.2,1.4),(20.8,-.5,.65)])
    elif profile=='lance':
        # One dominant central spike per foot, flanked by shorter stabilizing nails.
        if abs(d[0])<.1:
            chain([(.2,.4,3.3),(5.0,2.8,3.1),(11.0,3.0,2.5),(23.0,1.2,1.0),(26.0,.4,.55)])
            plate(5.5,1.6,3.0,3.3,5.0,-4)
        else: chain([(.2,.1,2.3),(5.3,1.7,2.0),(11.0,.5,.65)])
    elif profile=='antler':
        # Branches are genuine joined SDF capsules, not lines on the sprite.
        chain([(.2,.3,2.65),(5.5,3.8,2.65),(10.0,7.1,2.2),(15.0,9.5,1.65),(19.0,8.0,.65)])
        chain([(5.5,3.8,2.45),(8.0,9.6,1.75),(11.3,14.0,.65)])
        chain([(10.0,7.1,2.0),(15.0,4.0,1.55),(20.5,3.5,.65)])
    elif profile=='ramhoof':
        # Heavy wedge-shaped battering claws. Thick, squat, conspicuous silhouette.
        plate(4.5,2.0,3.4,4.5,5.2,-8)
        plate(9.0,1.4,3.25,3.5,6.3,-6)
        chain([(7.5,1.5,3.0),(13.0,1.4,2.9),(17.0,.5,1.7)])
    else: raise ValueError(profile)
