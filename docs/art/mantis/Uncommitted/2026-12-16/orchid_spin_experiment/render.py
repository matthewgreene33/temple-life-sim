"""Opt-in art experiment; run with approved mantis_natural_commit on PYTHONPATH.
No modification to the installed engine. All frames raymarched independently.
"""
import os, sys, json, math
from pathlib import Path
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
os.environ['OPENBLAS_NUM_THREADS']='1'; os.environ['OMP_NUM_THREADS']='1'
sys.path.insert(0,os.environ.get('MANTIS_SOURCE','/mnt/data/mantis_natural_commit'))
from mantis import generator as G, effects as F
import numpy as np
from PIL import Image
D=Path(__file__).resolve().parent
SPEC=G.Spec(**json.loads((D/'spec.json').read_text())['spec'])
FPS=4; N=16
ORIGINAL_EYE=G.eye_tile
ORIGINAL_SHADOW=F.Both.shadows
# The original swirl's six semantic slots: outline, stripe, stripe edge,
# back, light, highlight. Use actual Orchid palette tones for these slots.
P=G.M.NC.PALETTES['orchid']
ORCHID_SWIRL=np.array([P[0][1], P[1][2], P[1][5], P[0][5], P[0][6], P[0][7]],np.uint8)

def spiral_tile(c,prims,style,phase=0.,orchid=False):
    if style!='spiral': return ORIGINAL_EYE(c,prims,style)
    yy,xx=c['px']; I=c['idx'][yy,xx]; rgb=np.zeros((*c['cov'].shape,3),np.uint8)
    U=np.zeros((len(I),3))
    for j,p in enumerate(prims):
        m=c['pid']==j; q=c['P'][m]-np.asarray(p.args[0]); q=q if p.xform is None else q@p.xform; U[m]=q/np.asarray(p.args[1])
    sg=np.where(c['pid']==0,-1.,1.); Uw=U.copy(); U=U*np.c_[sg,np.ones(len(sg)),np.ones(len(sg))]
    x,y,z=U.T; t=np.radians(28.); u=x*np.cos(t)-z*np.sin(t); f=x*np.sin(t)+z*np.cos(t); R=np.hypot(u,y)
    w=np.cos(2*np.arctan2(y,u*sg)+8.9*R-phase)
    sh=(I==6)&(Uw[:,0]<.2)&(Uw[:,1]>.35); front=f>=0
    tone=np.select([I==1,front&(w>.35),sh&(front|(Uw[:,1]<.55)),~front,w>-.5],[0,1,5,3,2],4)
    rgb[yy,xx]=(ORCHID_SWIRL if orchid else G.SWIRL)[tone]
    return rgb,c['dp']

def looping_shadows(parts,anim,frame):
    # Match baseline at frame zero. Replace nonperiodic phase drift with
    # periodic sway, keeping the original cloud radii, anchors and density.
    S=F.Both.G; shift,pitch,yaw,_=S.pose(anim,frame)
    tail=S.rot_y(-yaw*.45)@S.rot_x(pitch*.36); turn=S.rot_y(yaw)@S.rot_x(pitch)
    phase=2*np.pi*frame/6; result=[]
    for s in (-1,1):
        for i in (1,4):
            c,r=parts['body'][i].args
            for t in np.linspace(0,1,12):
                angle=t*3.9+i*.7+1.0*np.sin(phase)
                center=c+tail@S.v(s*(r[0]*.77+2.8*t+2.2*np.sin(angle)),r[1]*.50+13*t,-5*t+2.2*np.cos(angle))
                result.append((center,np.array([2.4-1.4*t,2.8-1.5*t,2.5-1.2*t]),.19*(1-.74*t),tail))
    a,b,ra,rb=parts['body'][7].args
    for s in (-1,1):
        for t in np.linspace(0,1,12):
            center=a+(b-a)*(.68+.26*t)+turn@S.v(s*(3.8+4.7*t+1.8*np.sin(t*5+s)),9*t,-2+3.5*np.cos(t*4+s))
            result.append((center,np.array([2.1-1.0*t,2.5-1.1*t,2.2-1.1*t]),.16*(1-.68*t),turn))
    return result

def job(i):
    # Two idle cycles, one full physical rotation of the two-arm spiral.
    phase=4*math.pi*i/N
    G.eye_tile=lambda c,p,s:spiral_tile(c,p,s,phase,True)
    F.Both.shadows=looping_shadows
    f=G.render(replace(SPEC,yaw=-25,anim='idle',frame=12*i/N),keep_layers=True)
    Image.fromarray(f.rgb).save(D/f'frame_{i:02}.png')
    print('render',i,flush=True)
    return f.rgb

if __name__=='__main__':
    with ProcessPoolExecutor(max_workers=4) as pool: imgs=list(pool.map(job,range(N)))
    # Common crop, never recenter individual frames.
    m=np.any(np.any(np.array(imgs)!=G.BG,axis=-1),axis=0); yy,xx=np.where(m)
    box=(max(0,xx.min()-5),max(0,yy.min()-5),min(G.W,xx.max()+6),min(G.H,yy.max()+6))
    size=((box[2]-box[0])*4,(box[3]-box[1])*4)
    frames=[Image.fromarray(a).crop(box).resize(size,Image.Resampling.NEAREST) for a in imgs]
    frames[0].save(D/'orchid_spinning_eyes_4fps.gif',save_all=True,append_images=frames[1:],duration=250,loop=0,disposal=2,optimize=False)
    frames[0].save(D/'preview.png')
    print('complete',size,flush=True)
