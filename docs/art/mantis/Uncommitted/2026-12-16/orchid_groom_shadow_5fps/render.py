"""Experimental Orchid eye-spin and grooming with shoulder-anchored volumetric darkness.
Run with MANTIS_SOURCE pointing at mantis_natural_commit. No engine file writes.
"""
import spiral_base as base
import groom_pose as groom
from pathlib import Path
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image
from threadpoolctl import threadpool_limits
import hashlib
G,F=base.G,base.F
D=Path(__file__).resolve().parent
N=20; FPS=5

def shadows(parts,anim,frame):
    S=F.Both.G
    shift,pitch,yaw,_=S.pose(anim,frame)
    tail=S.rot_y(-yaw*.45)@S.rot_x(pitch*.36)
    turn=S.rot_y(yaw)@S.rot_x(pitch)
    ph=2*np.pi*frame/6
    out=[]
    for s in (-1,1):
        for i in (1,4):
            c,r=parts['body'][i].args
            for t in np.linspace(0,1,12):
                angle=t*4.8+i*.7+ph+s*.35
                center=c+tail@S.v(s*(r[0]*.77+2.8*t+3.4*t*np.sin(angle)),r[1]*.50+(13+2*np.sin(ph+i))*t,-5*t+3.4*t*np.cos(angle))
                out.append((center,np.array([2.4-1.4*t,2.8-1.5*t,2.5-1.2*t]),.19*(1-.74*t),tail))
        a,b,ra,rb=parts['body'][7].args
        for t in np.linspace(0,1,12):
            angle=t*5+s+ph
            center=a+(b-a)*(.68+.26*t)+turn@S.v(s*(3.8+4.7*t+2.5*t*np.sin(angle)),9*t,-2+3.5*t*np.cos(angle))
            out.append((center,np.array([2.1-1.0*t,2.5-1.1*t,2.2-1.1*t]),.16*(1-.68*t),turn))
        arm=parts['arm_left' if s>0 else 'arm_right']
        a,b,_,_=arm[0].args
        root=a+.23*(b-a)+turn@S.v(-s*.65,-1.1,.75)
        for t in np.linspace(0,1,14):
            angle=t*5.7-ph+s*.65
            center=root+turn@S.v(s*(5.9*t+2.9*t*np.sin(angle)),(-3.5*np.sin(np.pi*t)+9*t*t)+1.7*t*np.cos(angle),4.3*t+3.5*t*np.cos(angle))
            rad=np.array([2.5-1.45*t,2.7-1.45*t,2.4-1.35*t])
            out.append((center,rad,.23*(1-.75*t),turn))
    return out

def job(i):
    with threadpool_limits(limits=1):
        phase=4*np.pi*i/N
        G.eye_tile=lambda c,p,s:base.spiral_tile(c,p,s,phase,True)
        F.Both.shadows=shadows
        f=G.render(replace(base.SPEC,yaw=-25,anim=groom.ANIM,frame=6*i/N))
        Image.fromarray(f.rgb).save(D/f'frame_{i:02}.png')
        print('render',i,flush=True)
        return f.rgb

if __name__=='__main__':
    with ProcessPoolExecutor(max_workers=4) as pool: imgs=list(pool.map(job,range(N)))
    m=np.any(np.any(np.array(imgs)!=G.BG,axis=-1),axis=0); yy,xx=np.where(m)
    box=(max(0,xx.min()-5),max(0,yy.min()-5),min(G.W,xx.max()+6),min(G.H,yy.max()+6))
    size=((box[2]-box[0])*4,(box[3]-box[1])*4)
    frames=[Image.fromarray(a).crop(box).resize(size,Image.Resampling.NEAREST) for a in imgs]
    dest=D/'orchid_groom_shadow_5fps.gif'
    frames[0].save(dest,save_all=True,append_images=frames[1:],duration=200,loop=0,disposal=2,optimize=False)
    frames[8].save(D/'preview.png')
    print('complete',size,'unique',len({hashlib.sha256(x.tobytes()).hexdigest() for x in imgs}),flush=True)
