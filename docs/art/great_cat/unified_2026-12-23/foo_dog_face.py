"""Opt-in guardian-lion facial relief on the existing Great Cat skull.
World axes: +Z muzzle, +Y crown. No raster paint; all optional solids stay
on the animated head frame. Returns emitted counts to help check toggles.
"""
import numpy as np
from great_cat import ry,rz

OWNERS=('foo_brow','foo_brow_ridge','foo_whisker','foo_whisker_ridge','foo_nose','foo_nostril')

def pigment(idx,owner):
    """Default natural-gold review; callers can supply their own ornament finish."""
    for family,slot in zip(OWNERS,(8,9,8,9,10,2)):
        idx[owner==family]=slot
    return idx

def sculpt(s,head,R,K,*,brows=True,whiskers=True,nose=True):
    def at(p):return head+R@(np.asarray(p,dtype=float)*K)
    def ell(p,r,owner,blend=.16,basis=None,cut=None):
        s.ell(at(p),np.asarray(r)*K,blend*K,owner,R if basis is None else R@basis,cut)
    def line(a,b,r0,r1,owner,blend=.12):
        s.cone(at(a),at(b),r0*K,r1*K,blend*K,owner)
    def ribbon(points,widths,owner):
        for a,b,wa,wb in zip(points,points[1:],widths,widths[1:]):
            line(a,b,wa,wb,owner)
    def bez(ctrl,rs,steps,owner):
        ctrl=np.asarray(ctrl,float);ts=np.linspace(0,1,steps+1)
        w=[(1-ts)**3,3*(1-ts)**2*ts,3*(1-ts)*ts**2,ts**3]
        ribbon((np.asarray(w).T@ctrl).tolist(),np.interp(ts,[0,.33,.67,1.],rs),owner)
    def mirror(a,points):
        return [np.asarray(p)*[a,1,1] for p in points]
    init=len(s.pr);bcount=wcount=ncount=0
    if brows:
        for a in (-1,1):
            # Long eyebrow rises from just above the bridge toward the temple.
            # The actual eye sits at (±6.3, .85, 5.5); leave its entire iris clear.
            bez(mirror(a,[(1.2,2.65,7.1),(3.2,2.6,7.9),(6.35,3.5,6.15),(8.1,5.15,1.8)]),
                [.86,1.15,1.11,.69],9,'foo_brow')
            # One terminal scroll per eyebrow, in a lateral/front-facing plane.
            c=np.array([a*6.5,5.5,2.75]);U=np.array([a*.60,0.,-.8]);V=np.array([0.,1.,0.])
            t=np.linspace(0,2*np.pi*1.23,16);rr=np.linspace(2.25,.25,len(t))
            pp=[c+U*r*np.cos(u)+V*r*np.sin(u) for u,r in zip(t,rr)]
            ribbon(pp,np.linspace(.83,.43,len(t)),'foo_brow')
            # Raised inner vein over the long eyebrow, following same gesture.
            bez(mirror(a,[(1.25,3.15,7.67),(3.55,3.18,8.12),(6.18,4.02,6.42),(7.55,4.95,3.24)]),
                [.32,.43,.42,.11],7,'foo_brow_ridge')
        bcount=len(s.pr)-init
    if whiskers:
        for a in (-1,1):
            # These are a sculpture's moustache: flowing raised ribbons of fur
            # emerge from the pad and curl up the cheeks, never crossing the mouth.
            path=[(2.25,-1.92,10.4),(5.35,-2.3,10.45),(7.70,-1.95,7.42),(8.3,-.92,4.05)]
            bez(mirror(a,path),[.67,.91,.84,.52],9,'foo_whisker')
            path=[(8.3,-.92,4.05),(8.75,-.25,2.7),(8.45,.9,1.2),(7.85,1.5,.42)]
            bez(mirror(a,path),[.52,.57,.42,.13],5,'foo_whisker')
            bez(mirror(a,[(3,-1.78,10.93),(5.75,-2.12,10.75),(7.98,-1.62,7.1),(8.55,-.72,4.0)]),
                [.23,.35,.38,.19],8,'foo_whisker_ridge')
            # Lower companion ridge curls toward the back from the outer pad.
            bez(mirror(a,[(3.6,-2.82,10.22),(6.0,-3.26,9.50),(8.0,-2.50,6.6),(8.55,-1.39,3.90)]),
                [.31,.43,.37,.11],7,'foo_whisker_ridge')
        wcount=len(s.pr)-init-bcount
    if nose:
        # Broad saddle + split alar wings; recesses are actual ellipsoid SDF cuts.
        ell([0,-.39,10.72],[2.85,1.18,1.32],'foo_nose',.24)
        ell([0,-1.13,11.17],[1.49,1.00,.95],'foo_nose',.18)
        for a in (-1,1):
            basis=ry(a*16)@rz(-a*12)
            hole=[a*2.11,-.61,12.08]
            cut=dict(kind=0,a=at(hole),b=np.array([.64,.51,.75])*K,hasx=1,X=R@basis,c=at(hole))
            ell([a*2.23,-.56,10.97],[1.38,1.05,1.12],'foo_nose',.17,basis,[cut])
            ell([a*2.11,-.61,11.47],[.55,.43,.18],'foo_nostril',0.,basis)
        ncount=len(s.pr)-init-bcount-wcount
    return dict(brows=bcount,whiskers=wcount,nose=ncount)
