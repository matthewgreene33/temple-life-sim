"""Natural tail profiles. Anatomy, socket, and render ownership remain independent."""
from dataclasses import replace
from .tail_data import Tail
import numpy as np

# All profiles enter the same buried posterior joint, then diverge outside the rim.
# Coordinates are body-local (x,y,z); positive y is up, negative z is aft.
TAILS = {
 'blunt': Tail('Giant Stub',((0,-3,-27),(0,-5,-34),(1,-8,-41),(1.5,-9,-44)),(4.6,4.2,3.1,2.0)),
 'cone': Tail('Box Taper',((0,-3,-27),(0,-5,-35),(0,-8,-42),(0,-10,-50)),(4.6,4.0,2.6,.55)),
 'hook': Tail('Upturned Hook',((0,-3,-27),(0,-5,-35),(2,-8,-43),(4,-6,-49),(4,-1.0,-52)),(4.5,3.6,2.6,1.65,.7)),
 'flat': Tail('Broad Flat Taper',((0,-3,-27),(0,-5,-35),(0,-8,-43),(1,-9,-51),(1,-9,-57)),(4.6,4.,3.4,2.3,.7),flatten=1.42),
 'slider': Tail('Slider Whip',((0,-3,-27),(0,-5,-35),(2,-8,-44),(5,-10,-54),(3,-9,-65),(-1,-8,-69)),(4.4,3.0,2.1,1.55,1.1,.72)),
 'sweep': Tail('Side Sweep',((0,-3,-27),(0,-6,-36),(5,-9,-44),(13,-10,-48),(21,-10,-49),(25,-8,-53)),(4.6,3.8,2.9,2.1,1.45,.56)),
 'spur': Tail('Horn-Tipped Tail',((0,-3,-27),(0,-5,-34),(0,-8,-40),(2,-10,-45),(3,-10,-49)),(4.6,3.8,2.9,1.85,.9),'spur'),
 'snapper': Tail('Snapper Ridge',((0,-3,-27),(0,-6,-35),(1,-8,-45),(3,-9,-55),(5,-10,-64),(6,-9,-73)),(5.1,4.8,4.2,3.35,2.1,.65),'knobs'),
 'alligator': Tail('Alligator Sawback',((0,-3,-27),(0,-5,-35),(0,-7,-45),(1,-8,-55),(4,-9,-67),(9,-8,-77)),(5.5,5.0,4.1,3.4,2.25,.65),'saw'),
}

NATURAL_TAILS=tuple(TAILS)
from .wild_tails import WILD_TAILS
TAILS.update(WILD_TAILS)

def apply_tail(body, profile=None, shell_back=37.,shell_shift=0.):
    if profile is None: return body
    t=TAILS[profile]
    # Keep the joint in the trunk and keep the contour above the ground on low legs.
    if profile in WILD_TAILS:
        # Compact exposed reach; same buried joint and readable upright silhouette.
        # Extra depth on long-wagon shells moves only the exposed geometry aft.
        length=.64
        off=max(0.,float(shell_back)-37.)
        # Rear-leaning saddle dome occupies the upper space entered by the wisp hook.
        if profile=="spirit_wisp":off+=max(0.,(shell_shift-.15)*28.)
        def fit(p,r):
            x,y,z=p
            exit_t=np.clip((-z-27.)/10.,0.,1.)
            depth=max(0.,-z-37.)
            return (x*(.65+.35*length),max(y,-body.rim+r+2.5),z+depth*(1.-length)-off*exit_t)
        points=tuple(fit(p,r) for p,r in zip(t.points,t.radii))
        return replace(body,tail_profile=profile,tail=points,trad=t.radii,tailridge=0.,tail_length=length)
    points=tuple((x,max(y,-body.rim+radius+2.1),z) for (x,y,z),radius in zip(t.points,t.radii))
    return replace(body, tail_profile=profile,tail=points,trad=t.radii,tailridge=0.)

def attach_tail(T,body,frames,add,catmull,seg,V):
    profile=TAILS[T.tail_profile]
    if T.tail_profile in WILD_TAILS:
        from .wild_tails import attach_wild
        return attach_wild(T,body,frames,add,catmull,seg,V)
    # Smooth spline with bounded blend. All solids belong to the tail and tail segment frames.
    P,rr=catmull([body.at(p) for p in T.tail],T.trad,3)
    # Arc-based positions keep ridge spacing meaningful when curvature/control count changes.
    arc=0.; next_ridge=12.
    for i in range(len(P)-1):
        f=seg(P[i],P[i+1],V(0,1,0));frames[f'tail{i}']=f;L=float(np.linalg.norm(P[i+1]-P[i]))
        r0,r1=rr[i],rr[i+1];r=(r0+r1)*.5
        if profile.flatten>1.:
            # Continuous core with wide, low ellipsoidal flesh along it.
            add('tail',f,1,(0,0,0),(0,0,L),r0*.77,r1*.77,blend=.65,pat=1,amp=T.scale_amp*.6,size=T.scale*.8)
            add('tail',f,0,(0,0,L*.5),(r*profile.flatten,r*.78,L*.64+r*.60),blend=.72,pat=1,amp=T.scale_amp*.6,size=T.scale*.8)
        else:
            add('tail',f,1,(0,0,0),(0,0,L),r0,r1,blend=.80,pat=1,amp=T.scale_amp*.6,size=T.scale*.8)
        if profile.treatment in ('knobs','saw') and arc+L>=next_ridge and r>1.15:
            local=max(0.,min(L,next_ridge-arc))
            if profile.treatment=='knobs':
                add('tail',f,0,(0,r*.83,local),(r*.64,r*.64,2.0),blend=.30)
                next_ridge+=6.
            else:
                # A natural, tapering articulated dorsal scute row, swept aft.
                add('tail',f,1,(0,r*.56,local),(0,r*1.73,local+1.4),max(.75,r*.54),.40,blend=.25)
                next_ridge+=5.2
        arc+=L
    if profile.treatment=='spur':
        f=frames[f'tail{len(P)-2}'];L=float(np.linalg.norm(P[-1]-P[-2]))
        add('tail',f,1,(0,0,L-2.2),(0,.35,L+2.7),1.8,.95,grp=1,blend=.35)
        add('tail',f,1,(0,.35,L+2.7),(0,2.2,L+5.0),.95,.48,grp=1,blend=.25)
