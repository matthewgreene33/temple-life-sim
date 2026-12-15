"""Ruby Duelist reference preset. Art-only candidate; actual posed SDF geometry.
The original review board is a comparison target, never an input to model().
"""
import numpy as np
from beast_mantis import v,pose,arm_angles,model as neutral_model,render_part,W,H
from sdf3d import C,E,Prim,sd_round_cone,rot_x,rot_y,rot_z
from mantis_head_fit import head_parts

# Exact RGB swatches from the original archived Ruby Duelist review board.
PALETTES={
 'ruby':[(0,0,0),(51,14,32),(102,20,47),(158,29,67),(204,43,80),(239,82,110),(255,146,162),(255,227,223)],
 'emerald':[(0,0,0),(12,35,25),(13,70,39),(32,167,91),(75,225,139),(153,255,191),(224,255,230)],
 'steel':[(0,0,0),(51,57,68),(120,132,141),(151,165,174),(182,198,207),(214,232,240),(229,250,255)],
 'brass':[(0,0,0),(61,16,18),(156,114,67),(185,148,84),(215,177,102),(244,203,120),(255,230,155)],
}
BG=(48,57,61)
class FlatBladeSegment(Prim):
    """Tapered round cone flattened perpendicular to the blade face.
    World endpoints and unflattened radii retained for conservative bounds.
    The minimum scale is applied to the distance for safe sphere tracing.
    """
    def __init__(self,layer,a,b,ra,rb,normal,flat=.78,blend=.15):
        super().__init__('cone',layer,a,b,ra,rb,blend=blend)
        axis=(b-a)/np.linalg.norm(b-a);normal=normal-axis*np.dot(normal,axis);normal/=np.linalg.norm(normal)
        self.axis=axis;self.normal=normal;self.cross=np.cross(normal,axis);self.flat=flat
        self.origin=a;self.end=v(0,0,np.linalg.norm(b-a))
    def sdf(self,p):
        rel=p-self.origin
        q=np.stack([rel@self.cross,rel@self.normal/self.flat,rel@self.axis],axis=-1)
        return sd_round_cone(q,v(0,0,0),self.end,self.args[2],self.args[3])*self.flat

def antenna_parts(anim,frame):
    shift,pitch,yaw,flick=pose(anim,frame);base=v(0,18,-4);turn=rot_y(yaw)@rot_x(pitch)
    skull=base+shift+turn@(v(0,46,14)-base);R=rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55)
    out=[]
    for s in (-1,1):
        root=v(s*4,4.35,.15);A=rot_z(s*flick)@rot_x(flick*.4)
        def tr(p):return skull+R@(root+A@(p-root))
        # A genuinely three-dimensional tilted loop: circular in front, tilted in side and rear.
        def loop(t):
            x=14.25+5.0*np.cos(t);z=11.5+4.75*np.cos(t);y=26.8+2.12*np.cos(t)+4.45*np.sin(t)
            return v(s*x,y,z)
        start=-1.80
        pts=[root,v(s*7.1,9.8,3.0),v(s*9.7,14.3,6.1),v(s*13.2,19.5,9.5),loop(start)]
        pts.extend(loop(t) for t in np.linspace(start,start+2*np.pi,21)[1:]);rad=[1.0,.95,.88,.78]+[.74]*22
        for i,(a,b) in enumerate(zip(pts,pts[1:])):out.append(C('antennae',tr(a),tr(b),rad[i],rad[i+1]))
    return out

def scimitar_parts(base,anim,frame,s):
    name='arm_left' if s>0 else 'arm_right';old=base[name];w=old[2].args[1]
    _,pitch,yaw,_=pose(anim,frame);_,_,_,angle,hook=arm_angles(anim,frame,s)
    R=rot_y(yaw)@rot_x(pitch)@rot_y(s*hook)@rot_x(angle)
    def tr(p):return w+R@v(-s*p[0],p[1],p[2])
    grip=name+'_grip';steel=name+'_steel';out={name:list(old[:3]),grip:[],steel:[]}
    def rod(a,b,ra,rb):out[grip].append(C(grip,tr(a),tr(b),ra,rb))
    rod((0,1.8,0),(1.5,-6.0,1.1),1.8,1.45)
    rod((-2.8,-4.6,.8),(4.7,-6.3,1.0),1.15,1.25)
    for a,b in [((-2.8,-4.6,.8),(-3.5,-2.8,.8)),((4.7,-6.3,1.0),(5.3,-4.1,1.0))]:rod(a,b,1.3,.65)
    # Curve inward in the front view while keeping blade broad and flat.
    path=[(1.6,-6.4,2.0,1.95),(3.5,-13.0,2.8,2.5),(6.4,-18.6,3.1,3.1),(10.3,-23.2,2.9,3.15),(13.1,-26.3,2.5,2.15),(14.4,-29.0,2.0,.12)]
    normal=R@v(0,0,1)
    for a,b in zip(path,path[1:]):out[steel].append(FlatBladeSegment(steel,tr(a[:3]),tr(b[:3]),a[3],b[3],normal))
    return out

def model(anim='idle',frame=0):
    p=neutral_model(anim,frame,anatomy=True)
    p.update(head_parts('shield','jade','classic','classic',anim,frame,review_gold=True))
    p['antennae']=antenna_parts(anim,frame)
    for s in (-1,1):p.update(scimitar_parts(p,anim,frame,s))
    return p

def render(yaw,anim='idle',frame=0):
    parts=model(anim,frame);rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf)
    for k,ps in parts.items():
        # Keep surfaces clean and use model-normal highlights, not noisy facet speckle.
        if k not in ('eyes',) and not k.endswith(('_grip','_steel')):
            for p in ps:p.shade=lambda p,n,l:np.clip((l-.52)*1.26+.55,0,.999)
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep)
        pal=np.array(PALETTES['emerald' if k=='eyes' else 'steel' if k.endswith('_steel') else 'brass' if k.endswith('_grip') else 'ruby'])
        pix=idx.copy()
        if k=="antennae":
            pix=np.where((idx==1)&(n[:,:,1]>.25),4,idx);pix=np.where((idx==1)&(n[:,:,1]>.65),6,pix)
        if len(pal)==8 and k!="antennae":pix=np.where((idx==6)&(n[:,:,2]>.82),7,pix)
        rgb[m]=pal[pix[m]];dep[m]=d[m]
    return rgb

if __name__ == '__main__':
    import argparse
    from pathlib import Path
    from PIL import Image
    from threadpoolctl import threadpool_limits
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',default='ruby_duelist_review')
    parser.add_argument('--anim',choices=['idle','move','scythe','praying'],default='idle')
    parser.add_argument('--frame',type=int,choices=range(6),default=0)
    args=parser.parse_args()
    dest=Path(args.output);dest.mkdir(parents=True,exist_ok=True)
    with threadpool_limits(limits=1):
        for label,yaw in [('front',0),('right',90),('left',-90),('rear',180)]:
            Image.fromarray(render(yaw,args.anim,args.frame)).save(dest/(label+'.png'))
