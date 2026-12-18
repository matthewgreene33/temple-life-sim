"""Art-only scythe-mounted SDF attachments. Follow posed blade coordinates."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_compound_study import board
from sdf3d import rot_x,rot_y
FORMS=('Wrist crown','Serrated spine','Blade fin','Recurved hooks')
YAW=(0,90,-90,180)

def accessory(parts,anim,frame,kind,side_sign=None):
    _,pitch,yaw,_=G.pose(anim,frame);turn=rot_y(yaw)@rot_x(pitch);out=[]
    def cone(a,b,ra,rb=.2):out.append(G.C('scythe_accessory',a,b,ra,rb))
    def oval(c,r,R):out.append(G.E('scythe_accessory',c,r,xform=R,center=c))
    for s in (-1,1) if side_sign is None else (side_sign,):
        arm=parts['arm_left' if s>0 else 'arm_right'];w,j,_,_=arm[3].args;_,tip,_,_=arm[4].args
        _,_,_,c,hook=G.arm_angles(anim,frame,s);R=turn@rot_y(s*hook)@rot_x(c)
        axis=G.norm(j-w);side=G.norm(R@G.v(s,0,0)-axis*np.dot(R@G.v(s,0,0),axis));normal=G.norm(np.cross(axis,side))
        def at(t):return w+(j-w)*t if t<=1 else j+(tip-j)*(t-1)
        if kind==FORMS[0]:
            p=w+axis*1.4;orient=np.stack([side,normal,axis],axis=1);oval(p,(4.5,3.7,2.5),orient)
            for k in (-1,1):
                root=p+normal*k*1.7+side*2;end=root+side*4.8-axis*4.6+normal*k*1.1;cone(root,end,1.9,.18)
        elif kind==FORMS[1]:
            for i,t in enumerate((.18,.48,.78,1.08,1.38)):
                root=at(t)+side*(1.35 if t<1 else .65);h=5.8-i*.68;cone(root,root+side*h-axis*2.8,1.55-i*.15,.18)
        elif kind==FORMS[2]:
            stations=[(.13,1.3,2.0),(.39,2.7,3.1),(.70,3.0,3.5),(1.02,2.6,3.0),(1.36,1.5,1.9),(1.67,.45,.8)]
            for t,off,r in stations:
                p=at(t)+side*off;orient=np.stack([side,normal,axis],axis=1);oval(p,(r,.95,2.85),orient)
            for (t,off,r),(t2,off2,r2) in zip(stations,stations[1:]):cone(at(t)+side*off,at(t2)+side*off2,.75,.55)
        elif kind==FORMS[3]:
            for t,h in ((.20,7.0),(.92,5.8)):
                a=at(t)+side*.8;b=a+side*h-axis*1.3;d=b+axis*3.8+side*.9;e=d-axis*.5-side*2.6
                cone(a,b,1.9,1.4);cone(b,d,1.4,1.0);cone(d,e,1.,.16)
    return out

def render(yaw):
    with threadpool_limits(limits=1):
        p=G.model('idle',0,anatomy=True);caps={k:G.capture(ps,yaw) for k,ps in p.items()};out=[]
        G.P['guard']=G.pal('263119','43512a','66753b','87964e','b3bc70','d3db97','f0f3c1')
        for form in FORMS:
            out.append(G.compose(caps,[(G.capture(accessory(p,'idle',0,form),yaw),'guard',1.)],'natural'));print(form,yaw,flush=True)
        return out
if __name__=='__main__':
    dest=Path('../review')
    with ProcessPoolExecutor(max_workers=4) as ex:rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    for i in (0,2):board(rows[i:i+2],[f'{chr(73+j)} / {FORMS[j]}' for j in range(i,i+2)],['Front','Right','Left','Rear'],f'MANTIS / SCYTHE ACCESSORIES {i//2+1}','Actual posed SDF attachments - 3x native pixels',dest/f'scythe_accessories_{i//2+1}.png')
    np.savez_compressed(dest/'scythe_accessories_native.npz',rows=rows)
