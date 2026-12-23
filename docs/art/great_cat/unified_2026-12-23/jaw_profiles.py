"""Layer 8: lower mandibular contour in head-local coordinates.
Only flesh is profiled; hinge, dental arcade, lip and skull stay fixed.
Natural is the untouched original."""
import numpy as np
PROFILES={
 'natural': (1.,1.),
 'deep': (1.04,1.90),
 'broad': (1.32,1.22),
 'tapered': (.86,.73),
}
def shape(profile,pos,rad):
    if profile=='natural': return pos,rad
    width,depth=PROFILES[profile]
    p=np.asarray(pos,dtype=float).copy()
    r=np.asarray(rad,dtype=float).copy()
    # Preserve proximal condyle and the special sealed canine envelope.
    if abs(p[2]-7.18)<.01: return p,r
    w=float(np.clip((p[2]+2.5)/6.0,0,1))
    # Narrow only the outer bulk, not the dental support inside it.
    p[0]*=1+(width-1)*w*.48
    r[0]*=1+(width-1)*w
    dy=r[1]*(depth-1)*w
    r[1]+=dy
    p[1]-=dy
    return p,r

