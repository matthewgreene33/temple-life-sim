"""Procedural volumetric mist review layer; uses model-space camera rays.
No edits to the rendered animal silhouette, no painted screen-space effects.
"""
import numpy as np
import mantis_material_gallery as G

def wisps(parts, anim, frame):
    phase=2*np.pi*frame/6
    shift,pitch,yaw,_=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    turn=G.rot_y(yaw)@G.rot_x(pitch)
    clouds=[]
    # Three long curling streams loosely following the abdomen and flowing
    # backwards beyond it. Ellipsoidal density lobes overlap into soft ribbons.
    for s in (-1,1):
        c,r=parts['body'][2].args
        for t in np.linspace(0,1,19):
            offset=.9 if s>0 else -.6
            center=c+tail@G.v(s*(7.2+3.1*np.sin(t*5+offset+phase*.45)), 2+4.2*np.sin(t*5.5+offset)+4*t, 9-36*t)
            clouds.append((center,np.array([2.2+1.6*t,1.05+.72*t,2.6+1.4*t]), .125*(1-.73*t)*(1+.24*np.sin(t*20+offset)),tail))
    # Floating curled stream surrounding the thorax and shoulders.
    a,b,ra,rb=parts['body'][7].args
    for t in np.linspace(0,1,15):
        angle=t*2*np.pi+phase*.25
        center=a+(b-a)*(.43+.48*t)+turn@G.v(7.0*np.cos(angle),2.0*np.sin(angle)+2.0,7.0*np.sin(angle))
        clouds.append((center,np.array([2.8,1.35,3.0]),.088,turn))
    # Low mist pooling around legs, without covering the feet entirely.
    for s in (-1,1):
        for t in np.linspace(0,1,9):
            center=G.v(s*(9+8*t)+3*np.sin(t*5+s),3.5+1.5*np.sin(t*6+phase+s),11-39*t)+shift*.3
            clouds.append((center,np.array([3.8,1.15,5.0]),.064*(1-.55*t),np.eye(3)))
    return clouds

def render_mist(parts,base,yaw,mat,anim='idle',frame=0):
    rgb=G.compose(base,[],mat)
    depth=np.full((G.H,G.W),np.inf)
    for c in base.values():
        y,x=c['y'],c['x'];h,w=c['dp'].shape
        d=depth[y:y+h,x:x+w]
        np.minimum(d,c['dp'],out=d)
    # Integrate participating density along orthographic rays up to the
    # first opaque geometry. Both front and back wisps occlude correctly.
    cam=G.Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=1)
    org,dirs=cam.rays()
    optical=np.zeros(G.H*G.W)
    depth=depth.ravel()
    clouds=wisps(parts,anim,frame)
    # Analytic Gaussian line integrals clipped by solid depth. A smoothly
    # tapered cutoff limits the haze to the neighborhood of each wisp.
    from scipy.special import erf
    for center,radii,strength,R in clouds:
        q=((org-center)@R)/radii
        d=(dirs@R)/radii
        A=np.sum(d*d,axis=1); B=np.sum(q*d,axis=1)
        t=-B/A
        nearest=q+d*t[:,None]
        r2=np.sum(nearest*nearest,axis=1)
        mask=r2<10
        if not mask.any():continue
        z=(depth[mask]-t[mask])*np.sqrt(A[mask]/2)
        integral=np.exp(-r2[mask]/2)*np.sqrt(2*np.pi/A[mask])*(1+erf(z))*.5
        optical[mask]+=strength*integral
    alpha=1-np.exp(-optical*.80)
    alpha=np.minimum(alpha,.64)
    # Hand-pixel-art-like stepped opacity; no solid outlines on vapor.
    alpha=np.round(alpha*18)/18
    alpha[alpha<.07]=0
    alpha=alpha.reshape(G.H,G.W)
    mist=np.array([211,231,232],float)
    return np.rint(rgb*(1-alpha[...,None])+mist*alpha[...,None]).astype(np.uint8)
