"""Candidate reference-fitted head geometry, art review only.
Fit in neutral pose against four reference silhouettes; all geometry moves in
head-local coordinates. No reference pixels used by the runtime builder.
"""
import numpy as np
from beast_mantis import v, pose
from sdf3d import E,C,rot_x,rot_y,rot_z
import mantis_anatomy as A
FITTED = {
    'classic': (7.95, 4.55, 4.55, 0.1, -0.25, 0.0, 1.0, 5.2, -4.8, 4.2, 1.75, 7.0, 1.1, 2.2, 3.85, 4.15, 3.65, 3.0, 3.0, 1.25),
    'arrowhead': (6.5, 5.45, 4.15, 0.2, -0.2, 0.55, 1.0, 4.475, -5.85, 4.5, 1.3, 6.75, 2.95, 2.25, 3.2, 3.9, 3.25, 2.5, 4.35, 1.1),
    'shield': (9.35, 4.95, 4.55, -0.5, 0.0, 0.8, 1.8, 5.2, -5.85, 4.35, 2.2, 8.25, 0.95, 3.35, 3.2, 3.2, 3.55, 4.0, 4.35, 0.15, 2.95, 3.4, -1.4, 2.5, 10.65, 2.75, -1.4, 0.6),
    'crowned': (7.0, 4.7, 3.55, 0.0, -0.8, 0.6, 1.25, 4.55, -5.15, 4.35, 1.85, 6.5, 0.5, 2.85, 2.95, 3.8, 3.3, 2.6, 5.1, 1.2, 3.55, 3.8, -0.75, 2.0, 5.5, 10.3, -1.1, 0.3),
    'longface': (6.05, 5.0, 4.85, 0.0, 0.0, -0.7, 1.0, 3.77, -7.05, 4.9, 1.75, 5.85, 1.6, 2.75, 2.9, 4.25, 3.5, 2.45, 4.15, 1.25),
    'hammerhead': (12.25, 3.7, 2.95, 0.6, -0.8, 0.0, 1.15, 4.4, -4.4, 4.25, 1.75, 11.0, 0.5, 2.15, 3.55, 3.35, 3.45, 4.8, 3.4, 1.35),
    'conehead': (6.15, 5.55, 3.55, 0.6, -0.8, -0.55, 1.65, 4.265, -4.8, 4.3, 1.65, 6.05, 0.75, 2.95, 3.6, 4.1, 3.6, 3.0, 4.0, 1.0, 0.0, 3.35, -0.35, 3.6, 0.0, 13.05, -2.65, 0.45),
    'hooded': (8.9, 4.25, 8.4, 1.4, -1.65, -0.6, 0.7, 5.2, -5.45, 5.25, 1.3, 6.75, 0.1, 4.65, 3.3, 3.05, 3.45, 4.0, 4.7, 3.35, 3.65, 3.1, -1.2, 3.25, 10.4, 3.9, -7.95, 0.35, 0.0, 2.55, -4.9, 4.5, 0.0, 8.6, -5.8, 0.4),
    'broadjaw': (7.1, 5.4, 5.55, 0.0, 0.55, -0.6, 2.4, 4.615, -6.2, 5.15, 3.05, 6.35, 2.35, 2.2, 3.45, 3.55, 3.65, 2.9, 4.3, 1.35, 5.15, -1.1, 1.0, 2.6, 6.45, -5.0, 3.15, 2.2),
    'domed': (7.45, 9.45, 6.0, 1.1, -0.15, -2.35, 2.6, 5.0, -7.3, 2.6, 1.15, 6.65, -1.2, 3.85, 3.95, 3.8, 3.9, 3.6, 7.15, 1.4),
}

def head_parts(style, eye, jaw, antenna, anim='idle', frame=0, *, review_gold=False):
    if style not in FITTED:
        return A.head_parts(style,eye,jaw,antenna,anim,frame)
    p=FITTED[style];r=p[:3];sy,sz,jy,jz,jr,ty,tz,tr=p[3:11];ex,ey,ez,erx,ery,erz,ax,ay,az=p[11:20]
    shift,pitch,yaw,flick=pose(anim,frame);origin=v(0,18,-4);turn=rot_y(yaw)@rot_x(pitch)
    center=origin+shift+turn@(v(0,46,14)-origin);R=rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55)
    def at(x):return center+R@np.asarray(x)
    out={k:[] for k in ('head','eyes','mandibles','antennae')}
    def ell(k,c,r,**kwargs):
        c=at(c);out[k].append(E(k,c,r,xform=R,center=c,**kwargs))
    def cone(k,a,b,ra,rb,blend=0.):
        a=at(a);b=at(b)
        # Round cone requires a valid tangent envelope.
        d=np.linalg.norm(b-a);ra=min(ra,rb+d*.98);rb=min(rb,ra+d*.98)
        out[k].append(C(k,a,b,ra,rb,blend=blend))
    ell('head',(0,sy,sz),r);cone('head',(0,jy,jz),(0,ty,tz),jr,tr,blend=.35)
    if style=='hooded' and len(p)>28:
        a,b=p[28:32],p[32:36];cone('head',(0,a[1],a[2]),(0,b[1],b[2]),a[3],b[3],blend=.35)
    old=A.head_parts(style,eye,jaw,antenna,anim,frame)
    for s in (-1,1):
        if len(p)>20 and (style!='conehead' or s==1):
            a,b=p[20:24],p[24:28];cone('head',(s*a[0],a[1],a[2]),(s*b[0],b[1],b[2]),a[3],b[3])
        ec=at((s*ex,ey,ez));er=(erx,ery,erz)
        normal=A.unit(R@v(s*.75,0,.9));side=A.unit(np.cross(R@v(0,1,0),normal));eyeR=np.stack([side,np.cross(normal,side),normal],axis=1)
        # Keep the eye volume calibrated; orient only its pattern toward the face.
        shade=None if review_gold else A.eye_shader(ec,eyeR,er,A.EYES[eye][2])
        ell('eyes',(s*ex,ey,ez),er,shade=shade)
        if jaw=='classic':cone('mandibles',(s*2,ty+1,tz),(s*.8,ty-2,tz+1),1.4,.55)
        if antenna=='classic':
            root=at((s*ax,ay,az));mid=root+R@rot_z(flick*s)@v(s*7,11,2);tip=mid+R@rot_x(2*flick)@rot_z(flick*s)@v(s*7,5,5)
            out['antennae']+= [C('antennae',root,mid,1,.8),C('antennae',mid,tip,.8,.58)]
    # Keep other variants available and translate them to the new local mounts.
    # Their designs still require their own visual review.
    _,_,oldtip,_,_,oldar=A.HEADS[style]
    for k,new,prior in [('mandibles',(0,ty,tz),oldtip),('antennae',(ax,ay,az),oldar)]:
        if (k=='mandibles' and jaw=='classic') or (k=='antennae' and antenna=='classic'):continue
        for primitive in old[k]:
            loc=(primitive.args[0]-center)@R;s=1 if loc[0]>=0 else -1
            delta=np.array(new)-np.array(prior);delta[0]*=s;delta=R@delta
            if primitive.kind=='cone':
                a,b,ra,rb=primitive.args;out[k].append(C(k,a+delta,b+delta,ra,rb,blend=primitive.blend))
            else:
                c,radii=primitive.args;out[k].append(E(k,c+delta,radii,xform=primitive.xform,center=primitive.center+delta))
    return out

def model(anim='idle',frame=0,*,head='classic',eye='compound',jaw='classic',antenna='classic',scythe='classic'):
    parts=A.model(anim,frame,head=head,eye=eye,jaw=jaw,antenna=antenna,scythe=scythe)
    parts.update(head_parts(head,eye,jaw,antenna,anim,frame));return parts
