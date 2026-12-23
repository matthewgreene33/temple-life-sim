"""Mixed-cat face pigment pass. All masks follow the hinged SDF rig, not pixels."""
import numpy as np

# Short warm 6-band ramps keep tiny face facets from flashing near white.
FOREHEAD=np.array([[64,41,29],[111,70,42],[159,105,57],[195,140,79],[222,169,100],[233,185,117]],np.uint8)
WHISKER=np.array([[79,58,42],[115,90,62],[151,124,85],[183,155,109],[210,183,135],[229,205,160]],np.uint8)
FACIAL_FUR=('head','muzzle','jaw','ear','cheek_ruff')

def apply(idx,P,n,own,head,R,units,gape):
    skin=np.isin(own,FACIAL_FUR)
    if not np.any(skin): return idx
    # Physical muzzle/eye/nose components below retain their own material.
    u=((P[skin]-head)@R)/units
    hx,hy,hz=u.T; ax=np.abs(hx)
    owner=own[skin]; nn=n[skin]@R
    pigment=np.full(len(u),12,dtype=idx.dtype)
    # One pad per side, a connecting short lower bridge and one continuous chin.
    # The SDF blend tips can have a neighbouring primitive's owner: include a
    # small anatomically bounded transition into head flesh, not noise or light.
    pad=(owner=='muzzle')|((owner=='head')&(hz>6.0)&(hy < -.65)&(ax<5.75))
    ang=np.deg2rad(gape);c=np.cos(ang);s=np.sin(ang)
    r=np.array([[1.,0,0],[0,c,-s],[0,s,c]])
    hinge=np.array([0,-1.7,-3.5]);jaw_y=((u-hinge)@r+hinge)[:,1]
    chin=(owner=='jaw')&(jaw_y < -3.6)&(hz>2.3)
    pigment[pad|chin]=13
    # Paired tear stripe: starts next to the inner lid, curves outside the
    # whisker pad, tapers toward the side of the mouth. No mask on the eyeball.
    v=np.clip((1.2-hy)/4.45,0,1)
    xline=5.10-.85*v
    zline=5.65+2.55*v
    width=.52+.36*np.sin(np.pi*v)
    tear=(((ax-xline)/width)**2 + ((hz-zline)/1.50)**2 < 1.)&(hy<1.48)&(hy>-3.3)&(owner!='ear')
    pigment[tear]=11
    # Four deliberately spaced bilateral marks, larger than a native pixel.
    # No fractional noise/cutoff: every camera sees the same actual markings.
    for cx,cy,cz,rx,ry,rz in [(2.5,5.8,1.2,.78,.95,1.38),(4.65,4.45,1.6,.89,.9,1.20),(6.85,2.2,.1,.88,.9,1.19),(7.55,.05,-1.8,.72,.95,1.15)]:
        spot=((ax-cx)/rx)**2+((hy-cy)/ry)**2+((hz-cz)/rz)**2 < 1.
        pigment[spot&(owner=='head')]=11
    pigment[(owner=='ear')&(nn[:,2]<-.56)]=11
    idx[skin]=pigment
    return idx
