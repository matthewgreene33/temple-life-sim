"""Shared slow lateral-sequence tortoise gait, with fixed-length IK and rigid shell."""
import math
import numpy as np
from . import anatomy as A, shell as SH
DUTY=.75
RESERVE=1.10
PHASE={'hl':0., 'fl':.25, 'hr':.5, 'fr':.75}
GAITS={'balanced':(11,3.5,.7),'elephantine':(10,3.0,.5),'sprawling':(13,2.7,2.),'titan':(10,3.6,.8),'stiltwalker':(16,5.0,.6),'burrower':(11,3.1,1.5),'draconic':(15,4.5,1.0),'pillar':(9,3.2,.4)}
def pose_at(t,profile,factor=1.):
    stride,lift,out=np.array(GAITS[profile])*factor;feet={}
    for name,delay in PHASE.items():
        q=(t-delay)%1.;sg=1 if name.endswith('l') else -1
        if q<DUTY:z=stride*(.5-q/DUTY);y=x=0.
        else:
            s=(q-DUTY)/(1-DUTY);z=stride*(s*s*(3-2*s)-.5);y=lift*math.sin(math.pi*s)**2;x=sg*out*math.sin(math.pi*s)**2
        feet[name]=(x,y,z)
    sway=.8*factor*math.sin(2*math.pi*t)
    return A.Pose(leg_reserve=RESERVE,body=(sway,.28*factor*math.cos(8*math.pi*t),0.),body_pitch=.65*factor*math.sin(4*math.pi*t),neck=(-.45*sway,.45*factor*math.sin(4*math.pi*t),.7*factor*math.sin(4*math.pi*t)),head_pitch=.8*factor*math.sin(4*math.pi*t),feet=feet)
def length_checks(T,pose):
    body=A.Frame(A.rz(pose.body_roll)@A.rx(-T.tilt-pose.body_pitch),A.V(0,T.rim,0)+A.V(*pose.body));records=[]
    for nm,hp,kn,ft,rad,paw in [('f',T.fhip,T.fknee,T.ffoot,T.frad,T.fpaw),('h',T.hhip,T.hknee,T.hfoot,T.hrad,T.hpaw)]:
        for side,sg in [('l',1),('r',-1)]:
            m=A.V(sg,1,1);hr=A.V(*hp)*m+A.V(0,T.rim,0);kr=A.V(*kn)*m;fr=A.V(*ft)*m+A.V(0,paw[1]*1.15,0)
            if T.leg_exact:fr[1]=max(fr[1],rad[2],paw[1]*1.25)
            reserve=pose.leg_reserve if T.leg_exact else 1.09;l1,l2=reserve*np.linalg.norm(kr-hr),reserve*np.linalg.norm(fr-kr)
            hip=body.at(A.V(*hp)*m);foot=fr+A.V(*pose.feet[nm+side]);d=np.linalg.norm(foot-hip);records.append((nm+side,d,l1,l2))
    return records
def fit_gait(T):
    for factor in np.linspace(1.,.08,47):
        if all(abs(a-b)+.025<d<(a+b)*.999 for t in np.arange(128)/128 for _,d,a,b in length_checks(T,pose_at(t,T.leg_profile,float(factor)))):return float(factor)
    raise ValueError('Cannot fit gait to '+T.leg_profile)
def root_travel(profile, factor, t):
    """Forward displacement in model units for a continuous (unwrapped) phase t.
    Match game movement to this rate to cancel stance-foot travel. Rendering
    stays root-relative, so looping sprite frames do not drift on the canvas.
    """
    return GAITS[profile][0]*factor*t/DUTY


def _carry_shell_accessory(rest, model):
    """Rigidly transport existing shell accessory geometry; never reroute roots per frame."""
    if not (rest.get('shell_center_accessory') or rest.get('minor_shell_accessory')): return
    a,b=rest['frames']['body'],model['frames']['body'];Q=b.R@a.R.T
    for p,owner in zip(rest['prims'],rest['owner']):
        if not (owner.startswith('plant_') or owner in ('shell_accessory','minor_shell')): continue
        q=dict(p,a=b.c+Q@(p['a']-a.c),E=p['E']@Q.T,R=p['R']@Q.T)
        if p['kind']==1:q['b']=b.c+Q@(p['b']-a.c)
        model['prims'].append(q);model['owner'].append(owner)
    if rest.get('shell_center_accessory'):model['shell_center_accessory']=rest['shell_center_accessory']
    if rest.get('minor_shell_accessory'):
        model['minor_shell_accessory']=rest['minor_shell_accessory']
        model['minor_shell_anchors']=rest.get('minor_shell_anchors',[])
    if 'plant_paths' in rest:model['plant_paths']=rest['plant_paths']


def model_at(rest,t,factor):
    T=rest['spec'];p=pose_at(t,T.leg_profile,factor);m=A.build(rest['anatomy_spec'],p);m['spec']=T
    S=SH.CShell.from_buffer_copy(bytes(rest['shell']));f=m['frames']['body'];S.Rm[:]=f.R.T.ravel();S.c[:]=f.c;m['shell']=S
    _carry_shell_accessory(rest,m)
    return m
