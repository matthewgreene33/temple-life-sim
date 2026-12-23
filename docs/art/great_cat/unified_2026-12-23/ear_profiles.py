"""Layer 9 / external pinna geometry, independent of skull or material.
The basal attachment and all non-ear sockets stay fixed."""
import numpy as np
from great_cat import ry,rx,rz
PROFILES={
 'round': (2.53,2.55,1.76,48,0,0),
 'compact': (1.92,1.75,1.48,56,5,0),
 'broad': (3.32,2.55,1.80,39,0,0),
 'pointed': (2.40,2.60,1.55,25,0,2.25),
 'swept': (2.45,3.05,1.52,59,-32,1.85),
 'tufted': (2.55,2.80,1.65,32,-5,2.45),
}
def sculpt(he,hc,head,R,K,side,gape,profile,anchor=None):
    w,h,d,tilt,sweep,point=PROFILES[profile]
    a=side
    A=ry(a*28)@rx(sweep)@rz(-a*(tilt+11*np.clip(gape/44,0,1)))
    ear=np.array([a*6.05,4.47,-3.5] if anchor is None else anchor)
    center=ear+A[:,1]*(h-2.55)*.72
    rad=np.array([w,h,d])
    if profile=='round':
        cup=head+R@((ear+A[:,2]*1.47)*K)
        cut=[dict(kind=0,a=cup,b=np.array([1.88,1.83,1.36])*K,hasx=1,X=R@A,c=cup)]
        he(ear,rad,.48,'ear',A,cut=cut)
        he(ear+A[:,2]*.33,[1.53,1.59,.69],0,'ear_inner',A)
        return ear
    # Pinna cups are oriented with the ear; broad/compact have rounded rims.
    cup=head+R@((center+A[:,2]*(d*.835))*K)
    cut=[dict(kind=0,a=cup,b=np.array([w*.743,h*.718,d*.773])*K,hasx=1,X=R@A,c=cup)]
    he(center,rad,.48,'ear',A,cut=cut)
    if point:
        # Elongated triangular cartilage taper; physically joins the upper rim.
        base=center+A[:,1]*(h*.31)
        tip=center+A[:,1]*(h+point)+A[:,2]*(-.22)
        hc(base,tip,w*.70,.12,.62,'ear')
        # A smaller tapered recessed inner surface follows the pointed cup.
        he(center+A[:,1]*(h*.60)+A[:,2]*(d*.53),[w*.39,h*.82,d*.32],.08,'ear_inner',A)
        if profile=='tufted':
            end=tip+A[:,1]*2.35+A[:,2]*(-.75)
            hc(tip-A[:,1]*.52,end,.39,.045,.11,'ear_inner')
    he(center+A[:,2]*(d*.188),[w*.605,h*.624,d*.392],0,'ear_inner',A)
    return ear

