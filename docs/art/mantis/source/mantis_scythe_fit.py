"""Reference-fitted scythe anatomy. Wrist-local SDF geometry, independently colored
arm, blade and grip layers. Fitting parameters are plain 3D numbers, not sprites.
The Classic arm stays exactly the original builder. Crescent remains excluded.
"""
from pathlib import Path
import json
import numpy as np
from beast_mantis import pose,arm_angles,v,model as base_model
from sdf3d import C,rot_x,rot_y
from mantis_ruby_duelist_v3 import BladeSegment
DATA=json.loads(Path(__file__).with_name('scythe_fit.json').read_text())
SCYTHES=('classic','saw','sickle','cleaver','hook','fork','thorn','sword','scimitar')
def blade_parts(base,style,anim,frame,s):
    name='arm_left' if s>0 else 'arm_right';old=base[name]
    if style=='classic':return {name:list(old)}
    if style not in DATA:raise ValueError('Unknown or rejected scythe')
    w=old[2].args[1];_,pitch,yaw,_=pose(anim,frame);_,_,_,angle,hook=arm_angles(anim,frame,s)
    R=rot_y(yaw)@rot_x(pitch)@rot_y(s*hook)@rot_x(angle)
    def tr(p):return w+R@v(-s*p[0],p[1],p[2])
    d=DATA[style];pts=d['points'];out={name:list(old[:3])}
    for ai,bi,k,flat in d['edges']:
        a,b=pts[int(ai)],pts[int(bi)];layer=name+{1:'',2:'_steel',3:'_grip'}[int(k)]
        aa,bb=tr(a),tr(b);ra,rb=a[3],b[3];d=np.linalg.norm(aa-bb)
        if d<=abs(ra-rb):raise ValueError('Invalid tapered blade segment')
        p=C(layer,aa,bb,ra,rb) if abs(flat-1.)<1e-7 else BladeSegment(layer,aa,bb,ra,rb,R@v(0,0,1),flat=flat,blend=0.)
        out.setdefault(layer,[]).append(p)
    return out

def model(anim='idle',frame=0,scythe='classic'):
    p=base_model(anim,frame,anatomy=True)
    for s in (-1,1):p.update(blade_parts(p,scythe,anim,frame,s))
    return p
