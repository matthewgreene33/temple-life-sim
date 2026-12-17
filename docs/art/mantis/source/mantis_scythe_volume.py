"""Wrist-local SDF volumes reconstructed offline. Not screen-space overlays.
The generated cache stores 3D occupancy corrections to the editable blade paths.
Run the reconstruction build script to regenerate it from the archived boards.
"""
import json,base64,zlib
from pathlib import Path
from functools import lru_cache
import numpy as np
from scipy.ndimage import distance_transform_edt,map_coordinates,gaussian_filter
from sdf3d import Prim,layer_sdf,rot_y,rot_x
from beast_mantis import pose,arm_angles,model as neutral_model
import mantis_scythe_fit as F
CACHE=Path(__file__).with_name('scythe_volumes')
class Volume(Prim):
    def __init__(self,k,field,low,step,w,R,s):
        self.field=field;self.low=low;self.step=step;self.w=w;self.R=R;self.s=s
        self.high=low+(np.array(field.shape)-1)*step
        c=(low+self.high)/2;c[0]*=-s;center=w+R@c;rad=(self.high-low)/2
        # Bounding sphere radius accounts for rotations in all poses.
        bound=np.linalg.norm(rad)
        super().__init__('ellipsoid',k,center,(bound,bound,bound))
    def sdf(self,p):
        q=(p-self.w)@self.R;q[:,0]*=-self.s
        a=(q-self.low)/self.step;c=np.clip(a,0,np.array(self.field.shape)-1)
        out=map_coordinates(self.field,c.T,order=1,mode='nearest',prefilter=False)
        ext=np.linalg.norm((a-c)*self.step,axis=1)
        return (out+ext)*.82

def field_from_occ(occ,step):
    field=(distance_transform_edt(~occ)-distance_transform_edt(occ))*step
    field=np.sign(field)*np.maximum(0.,np.abs(field)-step*.5)
    return gaussian_filter(field,.5).astype(np.float32)

@lru_cache(maxsize=9)
def fields(style):
    data=json.loads((CACHE/(style+'_vol.json')).read_text());p=F.model(scythe=style);w=p['arm_left'][2].args[1];out={}
    for k,v in data.items():
        low=np.array(v['low']);step=v['step'];shape=tuple(v['shape']);ps=p[k][3:] if k=='arm_left' else p[k]
        pts=low+np.indices(shape,dtype=np.float32).reshape(3,-1).T*step
        pts[:,0]*=-1;pts+=w
        prior=np.concatenate([layer_sdf(ps,pts[i:i+25000]) for i in range(0,len(pts),25000)]).reshape(shape)<=0
        delta=np.unpackbits(np.frombuffer(zlib.decompress(base64.b64decode(v['delta'])),np.uint8),count=int(np.prod(shape))).reshape(shape).astype(bool)
        occ=prior^delta;out[k]=(field_from_occ(occ,step),low,step)
    return out

def blade_parts(base,style,anim,frame,s):
    p=F.blade_parts(base,style,anim,frame,s)
    if style=='classic':return p
    name='arm_left' if s>0 else 'arm_right';w=base[name][2].args[1];_,pitch,yaw,_=pose(anim,frame);_,_,_,a,h=arm_angles(anim,frame,s);R=rot_y(yaw)@rot_x(pitch)@rot_y(s*h)@rot_x(a)
    for k,(field,low,step) in fields(style).items():
        key=k.replace('arm_left',name);p[key]=list(base[name][:3]) if key==name else []
        p[key].append(Volume(key,field,low,step,w,R,s))
    return p

def model(anim='idle',frame=0,scythe='classic'):
    p=neutral_model(anim,frame,anatomy=True)
    for s in (-1,1):p.update(blade_parts(p,scythe,anim,frame,s))
    return p
