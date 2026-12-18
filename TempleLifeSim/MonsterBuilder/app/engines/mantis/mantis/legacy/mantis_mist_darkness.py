"""Art-only mixed mist/shadow volume preview. Both effects originate in model space.
Run with the Mantis material-gallery source and mantis_volumetric_mist.py.
"""
import numpy as np
from scipy.special import erf
import mantis_material_gallery as G
import mantis_volumetric_mist as M

def shadows(parts, anim, frame):
    shift,pitch,yaw,_=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    turn=G.rot_y(yaw)@G.rot_x(pitch)
    phase=2*np.pi*frame/6
    result=[]
    # Tight curling shadow tendrils rise from the two sides of the body.
    for s in (-1,1):
        for i in (1,4):
            c,r=parts['body'][i].args
            for t in np.linspace(0,1,12):
                angle=t*3.9+i*.7+phase*.3
                center=c+tail@G.v(s*(r[0]*.77+2.8*t+2.2*np.sin(angle)),
                                   r[1]*.50+13*t, -5*t+2.2*np.cos(angle))
                result.append((center,np.array([2.4-1.4*t,2.8-1.5*t,2.5-1.2*t]),
                               .19*(1-.74*t),tail))
    a,b,ra,rb=parts['body'][7].args
    for s in (-1,1):
        for t in np.linspace(0,1,12):
            center=a+(b-a)*(.68+.26*t)+turn@G.v(s*(3.8+4.7*t+1.8*np.sin(t*5+s)), 
                                             9*t, -2+3.5*np.cos(t*4+s))
            result.append((center,np.array([2.1-1.0*t,2.5-1.1*t,2.2-1.1*t]),
                           .16*(1-.68*t),turn))
    return result

def volume_bins(parts,base,yaw,anim='idle',frame=0):
    # Clip each density integral against real raymarched surface depth.
    depth=np.full((G.H,G.W),np.inf)
    for c in base.values():
        y,x=c['y'],c['x'];h,w=c['dp'].shape
        d=depth[y:y+h,x:x+w]
        np.minimum(d,c['dp'],out=d)
    cam=G.Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=1)
    org,dirs=cam.rays()
    depth=depth.ravel()
    edges=np.arange(320.,485.,4.)
    all_bins=[]
    for clouds in (M.wisps(parts,anim,frame),shadows(parts,anim,frame)):
        bins=np.zeros((len(org),len(edges)-1),dtype=np.float32)
        for center,radii,strength,R in clouds:
            # Gaussian density integrated over small world-depth intervals.
            q=((org-center)@R)/radii
            d=(dirs@R)/radii
            A=np.sum(d*d,axis=1); B=np.sum(q*d,axis=1)
            t=-B/A; nearest=q+d*t[:,None]
            r2=np.sum(nearest*nearest,axis=1)
            mask=r2<10
            if not np.any(mask): continue
            z=np.minimum(edges[None,:],depth[mask,None])
            z=(z-t[mask,None])*np.sqrt(A[mask,None]/2)
            interval=np.diff(erf(z),axis=1)
            k=strength*np.exp(-r2[mask]/2)*np.sqrt(np.pi/(2*A[mask]))
            bins[mask]+=k[:,None]*interval
        all_bins.append(bins)
    return all_bins

def render(base,bins,mat,mist_strength,shadow_strength):
    rgb=G.compose(base,[],mat).reshape(-1,3).astype(np.float32)
    m,s=bins
    mist=np.array([211,231,232],dtype=np.float32)
    dark=np.array([44,27,65],dtype=np.float32)
    # Composite both participating media in depth order, not fixed layer order.
    for j in range(m.shape[1]-1,-1,-1):
        a=m[:,j]*mist_strength
        b=s[:,j]*shadow_strength
        k=a+b
        color=(a[:,None]*mist+b[:,None]*dark)/np.maximum(k[:,None],1e-9)
        alpha=1-np.exp(-k)
        rgb=rgb*(1-alpha[:,None])+color*alpha[:,None]
    return np.rint(rgb).clip(0,255).astype(np.uint8).reshape(G.H,G.W,3)

def main(dest):
    from pathlib import Path
    from threadpoolctl import threadpool_limits
    import mantis_compound_study as S
    dest=Path(dest)
    dest.mkdir(parents=True,exist_ok=True)
    yaws=(0,90,-90,180)
    with threadpool_limits(limits=1):
        parts=G.model('idle',0,anatomy=True)
        base={yaw:{name:G.capture(ps,yaw) for name,ps in parts.items()} for yaw in yaws}
        volumes={yaw:volume_bins(parts,base[yaw],yaw) for yaw in yaws}
        cases=[
          ('A / Darkness hide + Mist','darkness',.82,1.05),
          ('B / Mist hide + Darkness','mist',.92,1.13),
          ('C / Natural chitin + both','natural',.82,.95),
          ('D / Stone + both','stone',.82,.95),
        ]
        for i in range(0,len(cases),2):
            rows=[[render(base[yaw],volumes[yaw],mat,m,s) for yaw in yaws]
                  for _,mat,m,s in cases[i:i+2]]
            S.board(rows,[c[0] for c in cases[i:i+2]],['Front','Right','Left','Rear'],
                    'MANTIS / MIST + DARKNESS','Two depth-composited model-space volumes • 3×',
                    str(dest/f'mantis_mist_darkness_{i//2+1}.png'))
if __name__=='__main__':
    import sys
    main(sys.argv[1] if len(sys.argv)>1 else '.')
