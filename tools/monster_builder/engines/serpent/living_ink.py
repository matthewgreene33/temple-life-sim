"""Serpent adapter of the approved Mantis Living Ink B material.

Source: docs/art/mantis/restored/mantis/legacy/mantis_living_ink.py
on claude/great-tortoise. Wet palette and specular equation are preserved.
Mantis' gravity-driven tapered three-piece drips and ground pools are
re-anchored to the posed serpent spine, hood and jaw instead of limbs.
"""
import numpy as np

WET=np.array([(0,0,0)]+[tuple(bytes.fromhex(x)) for x in
    ('10151b','101820','192832','29414b','46646c','86a4ab','e0edf0')],np.uint8)
def shade(nc,light):
    half=light+np.array([0.,0.,1.]);half/=np.linalg.norm(half)
    li=np.clip(.52+.62*(nc@light),0,1)-.14*np.maximum(0,-nc[...,1])+.06*np.maximum(0,nc[...,2]-.7)
    spec=np.maximum(0,nc@half)
    reflection=np.maximum(0,nc[...,1]*.68+nc[...,2]*.73)
    shade_value=.075+.25*np.clip(li,0,1)+.37*reflection**5+.39*spec**13
    idx=np.clip(np.floor(shade_value*5).astype(int)+2,2,6)
    idx=np.where(spec>.963,7,idx)
    return WET[idx]
def rivulets(theta,u,qy):
    streak=np.sin(theta*3.2+.50*np.sin(u*.28+qy*.4)+.6)
    return (streak>.57)&(np.sin(u*.25+theta)>-.52)

def geometry(prim,own,q,r,arc,tan,bell,phase,full,cone,ell,unit):
    """Append only actual model-space tapered capsules and ellipsoids.
    Anchors derive from the same posed body/rib/jaw primitives as the render.
    """
    drip='ovl_ink'
    def hang(p,length,rr,offset):
        p=np.array(p,float)
        length=min(length*(1+.13*np.sin(phase+offset)),p[1]-.65)
        # Serpent lacks raised limbs: give the liquid neck/drop a slightly
        # wider silhouette at 1.4px/unit while retaining Mantis proportions.
        rr*=1.28
        if length<1.8:return
        mid=p+np.array([.12*np.sin(offset),-length*.56,0.])
        tip=p+np.array([.25*np.sin(offset),-length,0.])
        cone(p,mid,rr*1.10,rr*.43,drip,.20)
        cone(mid,tip,rr*.43,rr*.65,drip,.10)
        ell(tip,(rr*.77,rr*1.01,rr*.74),drip,.16,np.eye(3),True)
    # Raised neck/upper-coil flanks. The vertical (gravity) direction is
    # projected into the cross-section, ensuring attachment as the spine poses.
    for target,sg,length,rr in (
        ((.70,-1,6.5,1.35),(.77,1,7.5,1.28),(.82,-1,6.2,1.35),(.85,1,5.2,1.18))
        if full else ((.77,1,4.9,1.12),(.82,-1,4.5,1.15))):
        j=int(np.argmin(abs(arc/arc[-1]-target)))
        T=tan[j];D=unit(np.array([0.,-1.,0.])-T*np.dot([0.,-1.,0.],T))
        X=unit(np.cross(T,D))
        if np.linalg.norm(D)<.01:continue
        v=unit(.60*D+.80*sg*X)
        p=q[j]+v*r[j]*.83
        hang(p,length,rr,j+sg)
    # Actual raised hood membrane attachment; front face and edge, never a
    # detached screen-space decal. Folded movement anchors follow its ribs.
    hood=[x for x,o in zip(prim,own) if o=='hood']
    if hood:
        for t,sg,ll,rr in (((.27,-1,9.4,1.40),(.43,1,8.6,1.38),(.62,-1,6.2,1.15)) if full else ((.36,1,4.8,1.15),(.48,-1,4.4,1.05))):
            H=hood[min(len(hood)-1,int(t*len(hood)))];A=H['X'];R=H['b']
            # Bend toward the viewer-facing membrane for attached rivulets.
            p=H['a']+A@(R*np.array([sg*.90,-.23,-.20]))
            hang(p,ll,rr,t*13+sg)
    # Jaw anchor uses the transformed real jaw ellipsoid, including its hinge.
    jaw=[x for x,o in zip(prim,own) if o=='jaw']
    if jaw:
        A=jaw[-1];X=A['X'];R=A['b']
        for sg in ((-1,1) if full else (-1,)):
            p=A['a']+X@(R*np.array([sg*.62,-.62,.12]));hang(p,7.1 if full else 4.8,1.20,sg+3.)
    # Thin attached-effect pools follow fixed body coordinates on the ground;
    # place outside the local coil rather than under its opaque belly.
    for target,sg,rr in (((.24,-1,5.0),(.45,1,4.3),(.60,-1,3.8)) if full else ((.24,-1,3.7),(.60,-1,3.1))):
        j=int(np.argmin(abs(arc/arc[-1]-target)));T=tan[j]
        side=unit(np.cross([0.,1.,0.],T));p=q[j]+side*sg*(r[j]+rr*.65);p[1]=.15
        A=np.column_stack([T if abs(T[1])<.01 else unit(np.array([T[0],0,T[2]])),[0.,1.,0.],side])
        # Rigid y-up ellipsoid; create independent SDF pools and small satellite blobs.
        ell(p,(rr,.29,rr*.68),'ink_pools',.12,A,True)
        if full:ell(p+side*sg*rr*.78+unit(np.array([T[0],0,T[2]]))*rr*.64,(rr*.39,.21,rr*.32),'ink_pools',.08,np.eye(3),True)
