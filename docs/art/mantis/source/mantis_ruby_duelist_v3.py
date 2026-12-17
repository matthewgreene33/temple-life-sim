"""Reference-fitted Ruby Duelist revision 3; art-only, posed 3D geometry.
Requires mantis_ruby_duelist_fit.py. No reference pixels at render time.
"""
import numpy as np
import mantis_ruby_duelist_fit as V1
from beast_mantis import v,pose,arm_angles,render_part,W,H
from sdf3d import C,rot_x,rot_y,rot_z

PALETTES=V1.PALETTES
BG=V1.BG
LIGHT_FIT=(.51828928,-.19248394,.20163822,.15438403,-.2896312,.17656528)

class BladeSegment(V1.FlatBladeSegment):
    def sdf(self,p):
        # Conservative distance even when depth is slightly wider than the face.
        return super().sdf(p)/max(1.,self.flat)

def spiral_parts(anim,frame):
    shift,pitch,yaw,flick=pose(anim,frame);base=v(0,18,-4);turn=rot_y(yaw)@rot_x(pitch)
    skull=base+shift+turn@(v(0,46,14)-base);R=rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55)
    out=[]
    for s in (-1,1):
        root=v(s*4,4.35,.15);A=rot_z(s*flick)@rot_x(flick*.4)
        def tr(p):return skull+R@(root+A@(p-root))
        def loop(t):
            x=14.725+5.25*np.cos(t)-.15*np.sin(t);z=11.1+5.35*np.cos(t)+.075*np.sin(t);y=26.025+2.53*np.cos(t)+4.7*np.sin(t)
            return v(s*x,y,z)
        start=-2.3
        pts=[root,v(s*7.45,10.95,2.2),v(s*10.,14.5,5.),v(s*14.35,19.6,10.875),loop(start)]
        pts.extend(loop(t) for t in np.linspace(start,start+2*np.pi,22)[1:]);rad=[1.,1.24,1.178,.958125]+[.9125]*22
        for i,(a,b) in enumerate(zip(pts,pts[1:])):out.append(C('antennae',tr(a),tr(b),rad[i],rad[i+1]))
    return out

def scimitar_parts(base,anim,frame,s):
    name='arm_left' if s>0 else 'arm_right';old=base[name];w=old[2].args[1]
    _,pitch,yaw,_=pose(anim,frame);_,_,_,angle,hook=arm_angles(anim,frame,s)
    R=rot_y(yaw)@rot_x(pitch)@rot_y(s*hook)@rot_x(angle)
    def tr(p):return w+R@v(-s*p[0],p[1],p[2])
    grip=name+'_grip';steel=name+'_steel';out={name:list(old[:3]),grip:[],steel:[]}
    def rod(a,b,ra,rb):out[grip].append(C(grip,tr(a),tr(b),ra,rb))
    rod((0,1.5,-.5),(.8,-6.,.4),2.,1.65)
    rod((-3.5,-5.3,.7),(4.7,-5.8,1.9),1.45,1.6)
    rod((-3.5,-5.3,.7),(-4.1,-2.9,2.2),1.4,.58)
    rod((4.7,-5.8,1.9),(5.25,-3.6,3.8),1.45,.63)
    path=[(1.6,-6.7,1.4,2.),(3.75,-13.,1.8,2.55),(6.75,-18.6,2.,3.),(10.6,-23.2,1.65,3.),(13.4,-26.3,1.7,1.95),(15.1,-29.,2.,.12)]
    normal=R@v(0,0,1)
    for a,b in zip(path,path[1:]):out[steel].append(BladeSegment(steel,tr(a[:3]),tr(b[:3]),a[3],b[3],normal,flat=1.04))
    return out

def model(anim='idle',frame=0):
    p=V1.model(anim,frame);p['antennae']=spiral_parts(anim,frame)
    for s in (-1,1):p.update(scimitar_parts(p,anim,frame,s))
    return p

def ruby_light(n):
    a,x,y,z,down,face=LIGHT_FIT
    l=a+n[...,0]*x+n[...,1]*y+n[...,2]*z+down*np.maximum(0,-n[...,1])+face*np.maximum(0,n[...,2]-.7)
    return np.clip(np.floor(l*6).astype(int)+2,2,7)

def render(yaw,anim='idle',frame=0):
    p=model(anim,frame);dep=np.full((H,W),np.inf);rgb=np.full((H,W,3),BG,np.uint8)
    for k,ps in p.items():
        kind='emerald' if k=='eyes' else 'steel' if k.endswith('_steel') else 'brass' if k.endswith('_grip') else 'ruby'
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep);pal=np.array(PALETTES[kind]);pix=idx.copy()
        if kind=='ruby' and k!='antennae':pix=np.where(idx>1,ruby_light(n),idx)
        elif k=='antennae':
            pix=np.where((idx==1)&(n[:,:,1]>.25),4,idx);pix=np.where((idx==1)&(n[:,:,1]>.65),6,pix)
        rgb[m]=pal[pix[m]];dep[m]=d[m]
    return rgb

if __name__=='__main__':
    import argparse
    from pathlib import Path
    from PIL import Image
    from threadpoolctl import threadpool_limits
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--output',default='ruby_duelist_v2');parser.add_argument('--anim',choices=['idle','move','scythe','praying'],default='idle');parser.add_argument('--frame',type=int,choices=range(6),default=0);a=parser.parse_args()
    dest=Path(a.output);dest.mkdir(parents=True,exist_ok=True)
    with threadpool_limits(limits=1):
        for label,yaw in [('front',0),('right',90),('left',-90),('rear',180)]:Image.fromarray(render(yaw,a.anim,a.frame)).save(dest/(label+'.png'))
