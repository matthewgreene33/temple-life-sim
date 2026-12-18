"""Reconstructed Mantis anatomy catalogue, art review only.
Based on the archived approved four-facing reference boards. Not the lost
original source; requires visual reapproval. Uses the shared motion skeleton.
Run beside the archived beast_mantis.py and sdf3d.py review renderer.
"""
import numpy as np
from beast_mantis import model as neutral_model, pose, arm_angles, v
from sdf3d import E, C, rot_x, rot_y, rot_z

# skull radii, jaw root height, jaw tip, eye anchor, eye radii, antenna root
HEADS = {
    'classic': ((8,4.8,5), 0, (0,-5,4), (7,1,2), (3.8,4.3,3.8), (3,3,1)),
    'arrowhead': ((6.5,4.3,4.9), 0, (0,-7,4.7), (7,2,2), (3.4,3.9,3.5), (3,3,1)),
    'shield': ((9.2,5.1,5.6), 0, (0,-6.3,4), (8.1,-.1,2.7), (3.2,3.5,3.3), (4,4,1)),
    'crowned': ((7,4.7,5.3), 0, (0,-5.3,4), (6.7,.7,2.2), (3.3,3.8,3.4), (4,3.7,1)),
    'longface': ((5.8,5.3,5), -1, (0,-8,4.9), (6,1.3,2.5), (3.5,4,3.5), (3,4,1)),
    'hammerhead': ((12,3.1,4), 0, (0,-6,3), (11,0,2), (3.2,3.5,3.3), (5,2,1)),
    'conehead': ((5.1,6,4.8), -1, (0,-6.8,3.5), (5.8,-1,2), (3.6,4.1,3.6), (3,4,1)),
    'hooded': ((8.1,4.7,5.7), 0, (0,-5,4), (7.1,-1.3,3), (3.4,3.5,3.4), (4,3.3,0)),
    'broadjaw': ((7.1,5.3,5.4), -2, (0,-7,4), (6.8,2,2), (3.3,3.7,3.4), (3.7,4,1)),
    'domed': ((7,8.5,6), -2, (0,-8.7,4), (7,-3.2,2.3), (3.6,4,3.6), (4,6,0)),
}
JAW_PATHS = {
    'classic': [(2,0,0,1.4),(.8,-2.8,1,.55)],
    'hooked': [(2,0,0,1.45),(4,-3,2,1.15),(4,-6,3,.85),(2.5,-7,4,.15)],
    'serrated': [(2,0,0,1.45),(4,-3,2,1.4),(4,-7,4,.95),(3,-8,4.5,.25)],
    'crusher': [(2,0,0,1.8),(4.5,-3,2,2.2),(4,-6,3,1.9),(2.5,-7,3.5,.8)],
    'needle': [(2,0,0,1.1),(2.5,-3,2,.8),(2.7,-10,5,.15)],
    'stag': [(2,0,0,1.4),(5,-4,2,1.2),(6,-7,4,.9),(4,-10,5,.3)],
    'tusk': [(2,0,0,1.5),(4,-3,2,1.45),(7,-5,5,.8),(8,-3,7,.15)],
    'shovel': [(2,0,0,1.65),(4,-3,3,2.25),(4,-7,5,2),(2.5,-8,5.5,1.1)],
    'crescent': [(2,0,0,1.7),(6,-3,2,2),(7,-7,4,1.5),(4,-11,5,.8),(1,-10,6,.12)],
    'antler_jaw': [(2,0,0,1.6),(5,-3,2,1.3),(7,-7,4,.9),(6,-11,6,.15)],
}
ANTENNAE=('classic','whip','hook','club','feather','fork','beaded','spiral')
SCYTHES=('classic','saw','sickle','cleaver','hook','fork','thorn','sword','scimitar')
# Eye RGB ramp endpoints and pattern. Slot 8 iris, 9 dark pupil, 12 round
# pupil, 13 facet, 14 shine. Pattern is computed on the 3D eye surface.
EYES = {
    'slit': ('b87523','ffe783','slit'), 'round': ('8b581b','ffe78a','round'),
    'compound': ('a47620','ffe273','compound'), 'socket': ('241a21','62535a','socket'),
    'glow': ('c59b39','fffbd0','glow'), 'fire': ('ad3218','fff59b','fire'),
    'frost': ('3a79a4','e9ffff','frost'), 'thunder': ('53439f','fff3b0','thunder'),
    'mist': ('658f9b','e8f9f4','mist'), 'jade': ('245e39','bbf4ab','round'),
    'ink': ('141321','655e7c','glow'), 'plague': ('646c21','e1e973','compound'),
    'ruby_slit': ('a11d39','ffb1bc','slit'), 'sapphire_facets': ('174c93','bceaff','facets'),
    'amethyst': ('693d92','e6c6ff','facets'), 'ringed': ('357d79','ffda83','ringed'),
    'horizontal_pupil': ('995d25','fff2bb','horizontal'), 'cross_pupil': ('336d4a','deffd7','cross'),
    'spiral': ('61426c','ffe2a4','spiral'), 'opal': ('8a92ad','fef5da','opal'),
    'bloodshot': ('8d2936','ffebd5','bloodshot'), 'eclipse': ('a93919','fff0a3','eclipse'),
    'amber_mosaic': ('87511e','ffcb66','facets'), 'star_pupil': ('3a6f9b','fff8cd','star'),
}

def unit(x):
    x=np.asarray(x,float); return x/max(np.linalg.norm(x),1e-9)

def chain(out,name,points,transform=lambda x:x,blend=0.):
    for a,b in zip(points,points[1:]):
        out.append(C(name,transform(v(*a[:3])),transform(v(*b[:3])),a[3],b[3],blend=blend))

def eye_shader(center,R,radii,pattern):
    radii=np.asarray(radii,float)
    def shade(p,n,li):
        q=(p-center)@R/radii
        x,y,z=q.T; r=np.sqrt(x*x+y*y); a=np.arctan2(y,x)
        visible=z>.18
        masks={
            'slit': (abs(x)<.18)&(abs(y)<.85), 'round': r<.33,
            'horizontal': (abs(y)<.17)&(abs(x)<.82),
            'cross': ((abs(x)<.15)&(abs(y)<.8))|((abs(y)<.15)&(abs(x)<.8)),
            'spiral': (np.cos(a-r*10)> .70)&(r<.93),
            'ringed': (abs(r-.48)<.13), 'socket': r<.85,
            'eclipse': ((x-.28)**2+y*y<.52**2),
            'star': (r<.23+.27*np.cos(a*5)),
            'bloodshot': (r<.34)|((np.cos(a*7+r*3)>.93)&(r>.45)),
        }
        out=li.copy()
        if pattern in masks: out=np.where(visible&masks[pattern],19.,out)
        if pattern in ('facets','compound','opal','frost','thunder','fire','mist'):
            cell=np.sin(x*13+y*5)*np.cos(y*12-x*3)
            out=np.where(cell>.52,23.,out)
            if pattern=='compound':out=np.where(visible&(r<.23),22.,out)
            if pattern=='opal':out=np.where(cell<-.52,24.,out)
        if pattern=='glow':out=np.maximum(out,.73)
        return out
    return shade

def head_parts(style,eye,jaw,antenna,anim,frame):
    shift,pitch,yaw,flick=pose(anim,frame); origin=v(0,18,-4)
    turn=rot_y(yaw)@rot_x(pitch); center=origin+shift+turn@(v(0,46,14)-origin)
    R=rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55)
    def tr(p):return center+R@p
    radii,jy,tip,ea,er,ar=HEADS[style]
    out={k:[] for k in ('head','eyes','mandibles','antennae')}
    def oval(name,p,r):
        c=tr(v(*p));out[name].append(E(name,c,r,xform=R,center=c))
    oval('head',(0,0,0),radii)
    chain(out['head'],'head',[(0,jy,1,min(radii[0]*.65,5.2)),(*tip,1.75)],tr,1.)
    if style=='conehead':chain(out['head'],'head',[(0,3,0,3.6),(0,12,0,.2)],tr)
    for s in (-1,1):
        if style in ('crowned','shield','hooded','broadjaw'):
            paths={'crowned':[(s*4,2,0,2),(s*5.5,8,0,.3)],'shield':[(s*5,2,0,2.5),(s*10,3,0,.35)],'hooded':[(s*4,2,-1,3),(s*9,5,-4,.5)],'broadjaw':[(s*3,-2,1,2.6),(s*7,-5,2,.8)]}
            chain(out['head'],'head',paths[style],tr,.4)
        ec=tr(v(s*ea[0],ea[1],ea[2]));normal=unit(R@v(s*.75,0,.9))
        side=unit(np.cross(R@v(0,1,0),normal));eyeR=np.stack([side,np.cross(normal,side),normal],axis=1)
        out['eyes'].append(E('eyes',ec,er,xform=eyeR,center=ec,shade=eye_shader(ec,eyeR,er,EYES[eye][2])))
        # Jaws start on the chosen head's actual lower anchor, not world space.
        anchor=np.asarray(tip,float)+v(0,1.8,-.15)
        def jt(p):return tr(anchor+v(s*p[0],p[1],p[2]))
        chain(out['mandibles'],'mandibles',JAW_PATHS[jaw],jt)
        if jaw in ('serrated','antler_jaw'):
            for i in range(3):
                a=v(4.2,-3-i*1.8,2.2+i*.7) if jaw=='serrated' else v(4.8+i*.7,-3-i*1.9,2+i*.7)
                b=a+v(-1.7,0,.6) if jaw=='serrated' else a+v(2.2,1.2,.8)
                chain(out['mandibles'],'mandibles',[(*a,.65),(*b,.12)],jt)
        root=v(s*ar[0],ar[1],ar[2]);A=rot_z(s*flick)@rot_x(flick*.4)
        def at(p):return tr(root+A@v(s*p[0],p[1],p[2]))
        paths={
          'classic':[(0,0,0,1),(7,11,2,.8),(14,16,7,.58)],
          'whip':[(0,0,0,1),(6,12,2,.8),(13,20,5,.62),(22,22,9,.32)],
          'hook':[(0,0,0,1),(7,11,2,.8),(12,17,4,.7),(16,16,6,.55),(17,12,8,.4)],
          'club':[(0,0,0,1),(6,10,2,.8),(12,16,5,.65)],
          'feather':[(0,0,0,1),(5,9,2,.9),(12,19,6,.55)],
          'fork':[(0,0,0,1),(6,10,2,.8),(11,15,4,.7),(17,18,7,.4)],
          'beaded':[(0,0,0,1),(6,9,2,.75),(13,19,7,.5)],
        }
        if antenna=='spiral':
            points=[(0,0,0,1),(5,9,2,.82),(10,12,4,.7)]
            for a in np.linspace(-np.pi/2,1.9*np.pi,15):
                x=11+4.7*np.cos(a); y=16+4*np.sin(a); z=4
                nz=x*1.05 if y>=12 else z+x*.4;ny=y+np.tan(np.radians(24))*(nz-z)
                points.append((x,ny,nz,.65))
        else:points=paths[antenna]
        chain(out['antennae'],'antennae',points,at)
        if antenna in ('club','beaded'):
            positions=[points[-1][:3]] if antenna=='club' else [(3,4.5,1),(6,9,2),(9.5,14,4.5),(13,19,7)]
            for p in positions:
                c=at(v(*p));r=1.65 if antenna=='club' else 1.15
                out['antennae'].append(E('antennae',c,(r,r*1.25,r)))
        if antenna in ('feather','fork'):
            for i,t in enumerate((.35,.52,.7,.86) if antenna=='feather' else (.55,.8)):
                p=v(12*t,19*t,6*t);length=4.2 if antenna=='feather' else 6
                chain(out['antennae'],'antennae',[(*p,.7),(*(p+v(-length,4,1)),.2)],at)
    return out

# Blade paths relative to wrist, in the original attack frame. Rejected
# crescent scythe is deliberately absent. Sword/scimitar are separate layers.
BLADES={
 'saw':[(0,0,0,2.25),(6,-10,5,2.15),(12,-22,4,.25)],
 'sickle':[(0,0,0,2),(3,-10,8,1.9),(8,-20,7,1.4),(16,-25,4,.2)],
 'cleaver':[(0,0,0,2.6),(6,-10,4,4.2),(11,-20,3,3.1),(14,-23,2,.5)],
 'hook':[(0,0,0,2.2),(4,-11,8,2),(10,-20,7,1.75),(15,-19,4,.5),(15,-14,2,.15)],
 'fork':[(0,0,0,2.4),(5,-11,7,1.9),(13,-23,4,.25)],
 'thorn':[(0,0,0,2.2),(7,-11,7,2),(13,-22,4,.25)],
}

def blade_parts(base,style,anim,frame,s):
    name='arm_left' if s>0 else 'arm_right'; old=base[name]
    if style=='classic':return {name:list(old)}
    shift,pitch,yaw,_=pose(anim,frame);turn=rot_y(yaw)@rot_x(pitch)
    _,_,_,angle,hook=arm_angles(anim,frame,s)
    R=turn@rot_y(s*hook)@rot_x(angle);wrist=old[2].args[1]
    def tr(p):return wrist+R@v(-s*p[0],p[1],p[2])
    out={name:list(old[:3])}
    if style in BLADES:
        chain(out[name],name,BLADES[style],tr,.3)
        if style in ('saw','thorn','fork'):
            for i in range(4 if style=='saw' else 3):
                p=v(4+i*2.25,-7-i*3.1,5.6);d=v(3,-1.7,-.5) if style=='saw' else v(-3,1.5,1)
                if style!='fork':chain(out[name],name,[(*p,.95),(*(p+d),.15)],tr)
            if style=='fork':chain(out[name],name,[(3,-7,4,1.4),(3,-16,1,1.2),(7,-24,0,.2)],tr)
    else:
        # Grip and hilt are independently recolorable. Short inward blade
        # based on the accepted scimitar silhouette; pose clipping unverified.
        grip=name+'_grip';steel=name+'_steel';out[grip]=[];out[steel]=[]
        chain(out[grip],grip,[(0,1,0,1.6),(2,-4,1,1.3)],tr)
        chain(out[grip],grip,[(-1,-4,1,1),(5,-4,1,1)],tr)
        if style=='sword':chain(out[steel],steel,[(2,-5,1,1.55),(8,-21,3,1.45),(10,-26,3,.12)],tr)
        else:chain(out[steel],steel,[(2,-5,1,1.65),(5,-12,5,2.1),(10,-18,5,1.7),(14,-20,3,.15)],tr)
    return out

def model(anim='idle',frame=0,*,head='classic',eye='compound',jaw='classic',antenna='classic',scythe='classic'):
    """Compose independently selectable anatomy on one shared animation pose."""
    if head not in HEADS or eye not in EYES or jaw not in JAW_PATHS or antenna not in ANTENNAE or scythe not in SCYTHES:
        raise ValueError('Unknown or rejected anatomy variant')
    base=neutral_model(anim,frame,anatomy=True)
    result={**base,**head_parts(head,eye,jaw,antenna,anim,frame)}
    for s in (-1,1):result.update(blade_parts(base,scythe,anim,frame,s))
    return result
