"""Shared length-preserving stationary and body-driven strike animation.
The rest spine (including the separately approved hood) is an input, not
redesigned. Segment flexion works in model space; the tail and body accessories
are attached by the caller after this deformation. Locomotion is unchanged.
"""
import numpy as np

IDLE=(10,7)
BITE=(8,12)
# Contact is the fourth index: gather, open, release, bite, recover, settle.
BITE_COIL=(0.,-.045,-.09,.47,.76,.30,.075,0.)
BITE_PITCH=(0.,-.09,-.20,.31,.48,.20,.045,0.)
BITE_GAPE=(0.,8.,36.,57.,20.,5.,0.,0.)
BITE_HEAD=(0.,-.045,-.10,.13,.22,.07,.015,0.)

def unit(x):return x/np.maximum(np.linalg.norm(x,axis=-1,keepdims=True),1e-10)
def smooth(x):x=np.clip(x,0.,1.);return x*x*(3-2*x)
def gauss(x,c,w):return np.exp(-((x-c)/w)**2)
def yaw_vec(x,a):
    c,s=np.cos(a),np.sin(a);z=x.copy()
    z[...,0]=c*x[...,0]+s*x[...,2];z[...,2]=-s*x[...,0]+c*x[...,2];return z
def pitch_vec(x,a):
    c,s=np.cos(a),np.sin(a);z=x.copy()
    z[...,1]=c*x[...,1]-s*x[...,2];z[...,2]=s*x[...,1]+c*x[...,2];return z

def animate(spine,forward,anim,i,transport):
    q,r,arc,bell,tan=spine;u=arc/arc[-1];mid=(u[1:]+u[:-1])*.5
    if i==0 or (anim=='bite' and i==BITE[0]-1):
        return spine,forward,0.,0.
    d=np.diff(q,axis=0);length=np.linalg.norm(d,axis=1)
    if anim=='idle':
        phase=2*np.pi*i/IDLE[0]
        # A low-amplitude muscular wave travels from raised neck to tail.
        # Subtract phase-zero value to retain approved exact rest at frame 0.
        field=.058*(np.sin(2*np.pi*1.4*mid+phase)-np.sin(2*np.pi*1.4*mid))
        field*=.2+.8*smooth(mid/.17)
        field*=1-.55*smooth((mid-.76)/.24)
        # Gentle inhalation spreads the coil and elevates the chest.
        breath=.5-.5*np.cos(phase)
        neck=smooth((u-.68)/.32)
        y=q[:,1]+breath*(.40*gauss(u,.49,.25)+2.8*neck)
        dy=np.clip(np.diff(y),-length*(1.-1e-9),length*(1.-1e-9));horiz=np.sqrt(np.maximum(length*length-dy*dy,0.))
        d=yaw_vec(d,field);h=np.linalg.norm(d[:,[0,2]],axis=1)
        d[:,0]*=horiz/np.maximum(h,1e-9);d[:,2]*=horiz/np.maximum(h,1e-9);d[:,1]=dy
        Q=q[0]+np.vstack([np.zeros(3),np.cumsum(d,axis=0)])
        # Keep the planted coil centered: mild internal movement, no root drift.
        support=(u>.16)&(u<.66)
        Q[:,[0,2]]-=np.mean((Q-q)[support][:,[0,2]],axis=0)
        gaze=yaw_vec(forward,.037*np.sin(phase));gaze=pitch_vec(gaze,-.025*np.sin(phase))
        flick=(0,0,0,.35,1.,.60,0,0,0,0)[i];gape=0.
    else:
        drive=BITE_COIL[i]
        # Push from a planted posterior section: rear loop rolls outward,
        # central curve opens, anterior loop advances. All turns flex; no
        # rigid translation. A smaller recoil winds back along the same arc.
        field=(-.32*gauss(mid,.14,.10)-.45*gauss(mid,.32,.12)
              -.30*gauss(mid,.48,.12)+.48*gauss(mid,.66,.14))*drive
        # Slight tail lag on release; the planted patch is just ahead of tip.
        lag=(0.,.018,-.012,-.045,.045,.025,-.010,0.)[i]
        field+=lag*gauss(mid,.095,.065)
        d=yaw_vec(d,field)
        # Raised anterior arc transfers momentum into the skull. Selectively
        # bend the upper joint less to keep the head/hood socket coherent.
        neck=smooth((mid-.71)/.20);tip=smooth((mid-.95)/.05)
        pitch=BITE_PITCH[i]*neck*(1-.60*tip)
        d=pitch_vec(d,pitch)
        Q=q[0]+np.vstack([np.zeros(3),np.cumsum(d,axis=0)])
        j=int(np.argmin(abs(u-.055)));Q+=q[j]-Q[j]
        # Keep grounded body at the same height; only upper arc bends downward.
        gaze=yaw_vec(forward,.07*drive);gaze=pitch_vec(gaze,BITE_HEAD[i])
        flick=0.;gape=BITE_GAPE[i]
    T=unit(np.gradient(Q,axis=0));B=transport(tan,T,bell)
    return (Q,r,arc,B,T),unit(gaze),gape,flick
