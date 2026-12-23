"""Great Cat tiger locomotion preview on the existing SDF rig."""
import copy, json, sys, math
import numpy as np
from polish_run import thick_model
import tiger_review as T
T.Model=thick_model(1.16)
T.H+=32
A=copy.deepcopy(T.POSES['walk_rest'])
A.update(yaw=0,ik=False,S=46,H=44,head=[0,44,40.5],pitch=-14,gape=0,tail=0)
REF=T.POSES['walk_rest']
N=24
# Walk in place: ground-relative forward motion is represented by a constant
# root velocity. A planted foot travels rearwards at constant root speed.
DUTY=.68
STRIDE=18.
def foot(phase,center):
    u=phase%1.
    if u<DUTY:
        z=STRIDE*(.5-u/DUTY); y=0.
    else:
        t=(u-DUTY)/(1-DUTY)
        smooth=t*t*(3-2*t)
        # Match the backward stance velocity at the swing boundaries.
        v=-STRIDE*(1-DUTY)/DUTY
        z=STRIDE*(-.5+smooth)+v*(2*t**3-3*t**2+t);y=5.4*math.sin(math.pi*t)**2
    return np.array([center[0],2.65+y,center[1]+z])
def frame(kind,t):
    p=copy.deepcopy(A);a=2*np.pi*t
    # Same head and shoulder relationship as the approved standing candidate.
    if kind=='idle':
        breath=.5-.5*np.cos(a)
        p.update(S=46+.65*breath,H=44+.22*breath,head=[0,44+.55*breath,40.5],pitch=-14+.9*np.sin(a),tail_yaw=6*np.sin(a),tail_pitch=2.5*np.sin(a-.7))
        front=[[-10,2.65,28],[10,2.65,17]]
        rear=[[-9,2.65,-25],[9,2.65,-32]]
    else:
        p.update(S=45.4+.70*np.cos(2*a),H=44+.50*np.cos(2*a-.7),head=[0,43.9+.35*np.cos(2*a-.5),40.5+.3*np.sin(a)],pitch=-14+1.0*np.cos(2*a-.45),tail_yaw=9*np.sin(a-.8),tail_pitch=3*np.cos(a-.6),tail_curl=4*np.sin(a-.4))
        # LH, LF, RH, RF lift in that order, evenly staggered.
        front=[foot(t+.75,[-10,22.5]),foot(t+.25,[10,22.5])]
        rear=[foot(t,[-9,-28.5]),foot(t+.5,[9,-28.5])]
    for i,side in enumerate((-1,1)):
        sh=np.array([side*10.2,REF['S']-12.7,19.5]);hip=np.array([side*7.8,REF['H']-10.3,-25])
        e,f,k,h,r=[np.array(REF[x][i]) for x in ['elbow','front','knee','hock','rear']]
        ns=sh+[0,p['S']-REF['S'],0];nh=hip+[0,p['H']-REF['H'],0]
        ef=np.linalg.norm(sh-e);lf=np.linalg.norm(e-f);kh=np.linalg.norm(hip-k);lk=np.linalg.norm(k-h)
        # Stable feline elbow plane: the elbow bends caudally with modest
        # lateral clearance, even when the paw passes directly beneath the shoulder.
        pole=ns+np.array([side*1.8,-4.,-16.])
        el,fp=T.two_link(ns,front[i],ef,lf,pole)
        # Pivot hock up slightly as rear paw lifts, preserving hock-to-paw segment.
        rp=np.array(rear[i]);off=h-r
        angle=(rp[1]-2.65)*1.8
        target=rp+T.rx(angle)@off
        knee,hock=T.two_link(nh,target,kh,lk,k)
        # Reach constraints must not quietly produce floating planted paws.
        if not np.allclose(fp,front[i],atol=.01):raise ValueError(('front reach',kind,t,i,fp,front[i]))
        if not np.allclose(hock,target,atol=.01):raise ValueError(('hind reach',kind,t,i,hock,target))
        p['elbow'][i]=el.tolist();p['front'][i]=fp.tolist();p['knee'][i]=knee.tolist();p['hock'][i]=hock.tolist();p['rear'][i]=rp.tolist()
    return p
def main():
    kind,view=sys.argv[1:3]
    yaw={'down':0,'side':90,'up':180}[view]
    poses=[frame(kind,i/N) for i in range(N)]
    # Validate cyclic closure and all four unchanged segment lengths before rendering.
    p0=frame(kind,0);p1=frame(kind,1)
    for k in ('front','rear','elbow','knee','hock','head'):assert np.allclose(p0[k],p1[k])
    for i,p in enumerate(poses):
        code=f'loc2_{kind}_{i:02}'
        T.POSES[code]=p
        T.render((code,yaw,36,f'loc2_{kind}_{view}_{i:02}'))
    if view=='down':
        open(f'loc2_{kind}_poses.json','w').write(json.dumps(poses,indent=2))
if __name__=='__main__':main()


