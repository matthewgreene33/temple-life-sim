"""Art-only Thousand-Eyed geometry. All anchors follow the posed Mantis.
Run beside beast_mantis.py and sdf3d.py; no runtime assets are replaced.
"""
import numpy as np
from beast_mantis import pose, v, arm_angles
from sdf3d import E, rot_x, rot_y, layer_sdf

def eye_geometry(parts, anim, frame, full, view):
    shift,pitch,yaw,_=pose(anim,frame)
    tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
    turn=rot_y(yaw)@rot_x(pitch)
    sockets, eyes=[],[]
    def mount(host, center, normal, size, up):
        normal=normal/np.linalg.norm(normal)
        # Locate the actual surface of the posed host, rather than guessing
        # the radius of an overlapping capsule or ellipsoid.
        lo,hi=0.,20.
        for _ in range(16):
            mid=(lo+hi)/2
            if layer_sdf(host,(center+normal*mid)[None,:])[0]<0:lo=mid
            else:hi=mid
        anchor=center+normal*(lo+hi)/2
        tangent=np.cross(up,normal);tangent/=np.linalg.norm(tangent)
        R=np.stack([tangent,np.cross(normal,tangent),normal],axis=1)
        socket_center=anchor-normal*.24
        sockets.append(E('eye_sockets',socket_center,(size*1.04,size*1.09,size*.43),
                         xform=R,center=socket_center))
        eye_center=anchor+normal*(size*.31)
        radii=np.array([size*.91,size,size*.82])
        # Pseudopupil: ommatidia facing the viewer appear dark. Evaluate on
        # the 3D ray-hit surface, not by painting the resulting sprite.
        def compound(p,n,li):
            q=(p-eye_center)@R/radii
            grain=(np.cos(q[:,0]*13+q[:,1]*7)*np.cos(q[:,1]*15))>.48
            facing=n@view
            dark=(facing>.976)&(q[:,2]>.20)
            return np.where(dark,li*.58,li*(1-.08*grain))
        eyes.append(E('extra_eyes',eye_center,radii,xform=R,center=eye_center,shade=compound))
    abdomen=parts['body'][:7]
    chest=parts['body'][7:9]
    for s in (-1,1):
        for i in ([0,2,4] if full else [1,4]):
            c,r=abdomen[i].args
            n=tail@v(s*.86,.48,-.17)
            mount(abdomen,c,n,3.35 if i<4 else 2.95,tail@v(0,1,0))
        # Place the upper thorax pair high and apart; avoid the congested
        # front of the chest. Keep the lower pair only for the dense hide.
        a,b,ra,rb=chest[0].args
        for t in ([.78] if not full else [.45,.86]):
            mount(chest,a+(b-a)*t,turn@v(s*.89,.05,.45),2.9,turn@v(0,1,0))
        if full:
            arm=parts['arm_left' if s>0 else 'arm_right']
            a,b,ra,rb=arm[2].args;axis=(b-a)/np.linalg.norm(b-a)
            _,b_angle,sweep,_,_=arm_angles(anim,frame,s)
            fore=turn@rot_y(s*sweep)@rot_x(b_angle)
            n=fore@v(s,0,.2);n-=axis*(n@axis)
            mount(arm[1:3],a+(b-a)*.18,n,2.9,axis)
    # A large rear-facing eye is visible from the back, and the dorsal
    # pair reads in elevated camera views. No overlapping front clusters.
    c,r=abdomen[6].args
    mount(abdomen,c,tail@v(0,.36,-.93),3.05,tail@v(0,1,0))
    if full:
        c,r=abdomen[2].args
        mount(abdomen,c,tail@v(0,1,.06),3.25,tail@v(0,0,1))
    return sockets,eyes
