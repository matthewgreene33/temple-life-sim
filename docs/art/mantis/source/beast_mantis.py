# Geometry/pose functions transcribed from codex/mantis-layers/assets/tools/beast_mantis.py.
from math import sin,cos,tau
import numpy as np
from sdf3d import C,E,Camera,render_layers,rot_x,rot_y,rot_z
W,H=240,192;PIVOT=(120,138);SCALE=1.4;NF=6
FACINGS={'down':0,'left':-90,'right':90,'up':180}
ANATOMY_LAYERS=('body','head','eyes','mandibles','antennae','arm_left','arm_right')
def v(x,y,z):return np.array([x,y,z],dtype=float)
def pose(anim,frame):
    phase=tau*frame/NF;sway,lift=sin(phase),sin(2*phase)
    if anim=='idle':return v(0,.45*lift,.5*sway),3*sway,3*sway,4*lift
    if anim=='move':return v(1.4*sway,-1+cos(2*phase),0),8+3*lift,6*sway,5*sway
    pitch=(-5,-14,-12,15,10,2)[frame];yaw=(6,20,26,-12,-24,-6)[frame] if anim=='scythe' else 0
    shift=(-1,-4,-4,4,3,0)[frame];compress=(-1,-4,-5,-2.4,-3.5,-1)[frame]
    return v(0,compress,shift),pitch,yaw,(3,9,11,-12,-8,1)[frame]
def leg(sign,rear,shift,anim,frame):
    z=-7 if rear else 0;rest=v(sign*2,17,z);stride=sign*(-3 if rear else 3)
    knee=v(sign*19,28,-16) if rear else v(sign*15,24,7);foot=v(sign*26,1,-26) if rear else v(sign*23,1,13)
    knee[2]+=stride;foot[2]+=1.6*stride;upper=np.linalg.norm(knee-rest);lower=np.linalg.norm(knee-foot);hip=rest+shift
    if anim=='move':
        i=(frame+(3 if stride<0 else 0))%NF;foot[2]+=(6,2,-2,-6,-3,3)[i]-1.6*stride;foot[1]+=(0,0,0,0,5,4)[i]
    axis=foot-hip;length=np.linalg.norm(axis);axis/=length;along=(upper**2-lower**2+length**2)/(2*length);bend=knee-hip;bend-=axis*(bend@axis);height=np.sqrt(max(0,upper**2-along**2));joint=hip+along*axis+height*bend/np.linalg.norm(bend)
    return hip,joint,foot
def arm_angles(anim,frame,sign):
    wave=sin(tau*frame/NF)
    if anim=='idle':return 0,-4*wave,0,4*wave,0
    if anim=='move':return -8*sign*wave,6*sign*wave,0,10*sign*wave,0
    if anim=='praying':return [(-3,-3,-6,0,8),(7,-12,-13,4,20),(-4,-4,-13,-6,14),(-56,57,-10,-80,15),(-25,29,-8,-35,14),(-6,8,-2,-6,3)][frame]
    if sign<0:return 0,-10*wave,0,14*wave,0
    return [(-6,1,8,-10,0),(-16,13,34,-38,16),(-32,37,40,-65,24),(-53,58,-5,-75,5),(-31,49,-23,-34,-8),(-7,13,-11,-9,0)][frame]
def model(anim='idle',frame=0,*,anatomy=False):
    shift,pitch,yaw,flick=pose(anim,frame);base=v(0,18,-4);turn=rot_y(yaw)@rot_x(pitch)
    parts={name:[] for name in ANATOMY_LAYERS};body=parts['body']
    def chest(point):return base+shift+turn@(point-base)
    def oval(center,radii,name='body'):parts[name].append(E(name,center,radii))
    def cone(name,a,b,ra,rb,**kwargs):parts[name].append(C(name,a,b,ra,rb,**kwargs))
    tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
    for i,radius in enumerate((5,6,6.6,6.4,5.6,4.2,2.6)):oval(base+shift+tail@v(0,i*1.1,-1-i*4),(radius,radius*.86,5))
    body.append(C('body',base+shift,chest(v(0,37,9)),4.6,3.4,blend=1));body.append(C('body',chest(v(0,34,7)),chest(v(0,44,13)),4.6,2.7))
    skull=chest(v(0,46,14));gaze=rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55)
    def head(x,y,z):return skull+gaze@v(x,y,z)
    oval(skull,(8,4.8,5),'head');cone('head',head(0,0,1),head(0,-5,4),5,2,blend=1)
    for s in (-1,1):
        oval(head(s*7,1,2),(3.8,4.3,3.8),'eyes');cone('mandibles',head(s*2,-4,4),head(s*.8,-7,5),1.4,.55)
        root=head(s*3,3,1);mid=root+gaze@rot_z(flick*s)@v(s*7,11,2);tip=mid+gaze@rot_x(2*flick)@rot_z(flick*s)@v(s*7,5,5)
        cone('antennae',root,mid,1,.8);cone('antennae',mid,tip,.8,.58)
        for rear in (False,True):
            hip,knee,foot=leg(s,rear,shift,anim,frame);body.extend([C('body',hip,knee,2.6,1.7),C('body',knee,foot,1.55,.85),C('body',foot,foot+v(s*3,-.4,4),1,.5)])
        name='arm_left' if s>0 else 'arm_right';arm=parts[name];a,b,sweep,c,hook=arm_angles(anim,frame,s)
        shoulder=chest(v(s*3,34,8));elbow=shoulder+turn@rot_x(a)@v(s*9,-15,7);fore=turn@rot_y(s*sweep)@rot_x(b);bulge=elbow+fore@v(s*4,11,6);wrist=elbow+fore@v(s*6,22,10);blade=turn@rot_y(s*hook)@rot_x(c);joint=wrist+blade@v(-s*8,-11,7);claw=wrist+blade@v(-s*13,-21,4)
        arm.extend([C(name,shoulder,elbow,2.6,1.9),C(name,elbow,bulge,2.1,3.7),C(name,bulge,wrist,3.7,2),C(name,wrist,joint,2.2,1.6),C(name,joint,claw,1.6,.25)])
        for i in range(3):
            tooth=wrist+blade@v(-s*(7+i*1.5),-9-i*2.8,6);arm.append(C(name,tooth,tooth+blade@v(s*2,-3,-3),1,.25))
    return parts

def render_part(name,prims,yaw):
    cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=2);bounds=[]
    for p in prims:
        if p.kind=='ellipsoid':points=[(p.args[0],max(p.args[1]))]
        else:
            a,b,r,t=p.args;points=[(a,r),(b,t)]
        for point,radius in points:
            xy=cam.to_cam(point)[:2]*[SCALE,-SCALE]+PIVOT;pad=SCALE*radius+3;bounds.extend([xy-pad,xy+pad])
    x,y=np.floor(np.min(bounds,axis=0)).astype(int);x2,y2=np.ceil(np.max(bounds,axis=0)).astype(int)
    cam=Camera(x2-x,y2-y,(PIVOT[0]-x,PIVOT[1]-y),yaw=yaw,pitch=24,scale=SCALE,ss=2)
    tile,normal,depth=render_layers(prims,cam,[name])[name];j,i=np.nonzero(tile)
    if min((i+x).min(),(j+y).min(),W-1-(i+x).max(),H-1-(j+y).max())<1:raise ValueError(f'Clipped {name} facing {yaw}')
    idx=np.zeros((H,W),np.uint8);n=np.zeros((H,W,3),np.float32);d=np.full((H,W),np.inf);idx[y+j,x+i],n[y+j,x+i],d[y+j,x+i]=tile[j,i],normal[j,i],depth[j,i]
    return idx,n,d
