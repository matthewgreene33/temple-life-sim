"""Art-only secondary Darkness: depth-clipped shadow wisps rooted in bones."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.special import erf
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_bone_body_review import form_model, FORMS
from mantis_bone_skeletal import skeletal_model
from mantis_compound_study import board

def shadows(bone,frame=0):
    sources=[(bone['body'][2*i+1].args[0],h) for i,h in ((1,10),(3,12),(5,8))]
    for arm in ('arm_left','arm_right'):
        sources.extend([(bone[arm][7].args[0],12),(bone[arm][8].args[0],10)])
    clouds=[]
    for i,(p,h) in enumerate(sources):
        phase=i*2.2+frame*np.pi/3; s=(-1)**i
        for t in np.linspace(0,1,12):
            c=p+G.v(s*(2.7*np.sin(t*4+phase)-2.7*np.sin(phase))*t+2*s*t,h*t,3*t*np.cos(t*3+phase))
            r=np.array([2.2-1.35*t,2.6-1.3*t,2.2-1.3*t])
            clouds.append((c,r,.23*(1-.76*t)))
    return clouds

def render(yaw):
    G.P['bone']=G.pal('49352b','8e7459','ac9069','c0a477','dfc79c','f3e3bd','fff4d9')
    with threadpool_limits(limits=1):
        bone=skeletal_model(form_model('idle',0,FORMS[1]),'idle',0,'paired',form='broad')
        caps={k:G.capture(ps,yaw) for k,ps in bone.items()}
        rgb=G.compose(caps,[],'bone').reshape(-1,3).astype(float)
        depth=np.full((G.H,G.W),np.inf)
        for c in caps.values():
            x,y=c['x'],c['y'];h,w=c['dp'].shape
            d=depth[y:y+h,x:x+w];np.minimum(d,c['dp'],out=d)
        org,dirs=G.Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=1).rays()
        edges=np.arange(320.,485.,4.)
        bins=np.zeros((len(org),len(edges)-1),np.float32)
        for center,radii,strength in shadows(bone):
            q=(org-center)/radii;d=dirs/radii
            A=np.sum(d*d,axis=1);B=np.sum(q*d,axis=1);t=-B/A
            near=q+d*t[:,None];r2=np.sum(near*near,axis=1);mask=r2<10
            z=(np.minimum(edges[None,:],depth.ravel()[mask,None])-t[mask,None])*np.sqrt(A[mask,None]/2)
            k=strength*np.exp(-r2[mask]/2)*np.sqrt(np.pi/(2*A[mask]))
            bins[mask]+=k[:,None]*np.diff(erf(z),axis=1)
        for j in range(bins.shape[1]-1,-1,-1):
            k=bins[:,j];a=1-np.exp(-k)
            dark=np.array([24,17,33]);rim=np.array([105,67,136]);t=np.exp(-k*3)[:,None]
            col=dark+(rim-dark)*t
            rgb=rgb*(1-a[:,None])+col*a[:,None]
        print('darkness',yaw,flush=True)
        return np.rint(rgb).clip(0,255).astype(np.uint8).reshape(G.H,G.W,3)
if __name__=='__main__':
    import sys
    dest=Path(sys.argv[1]);dest.mkdir(exist_ok=True,parents=True)
    with ProcessPoolExecutor(max_workers=4) as ex: rows=[list(ex.map(render,(0,90,-90,180)))]
    board(rows,['B / Living Bone + secondary Darkness'],['Front','Right','Left','Rear'],'MANTIS / BONE + DARKNESS','Depth-clipped shadow wisps anchored to bones - 3x native pixels',dest/'bone_darkness.png')
    np.savez_compressed(dest/'bone_darkness_native.npz',bone=np.asarray(rows))
