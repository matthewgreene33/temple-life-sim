"""Four further art-only attachments, true model-space SDF geometry."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_compound_study import board
from sdf3d import rot_x,rot_y
FORMS=('Spread wings','Shoulder guards','Forked tail','Petal frills')
YAW=(0,90,-90,180)
def accessory(parts,anim,frame,kind):
    _,pitch,yaw,_=G.pose(anim,frame);tail=rot_y(-yaw*.45)@rot_x(pitch*.36);turn=rot_y(yaw)@rot_x(pitch);body=parts['body'];out=[]
    def at(i,x,y,z):return body[i].args[0]+tail@G.v(x,y,z)
    def cone(a,b,ra,rb=.2):out.append(G.C('accessory',a,b,ra,rb))
    def plate(a,b,width,thickness,normal):
        axis=G.norm(b-a);cross=G.norm(np.cross(normal,axis));up=G.norm(np.cross(axis,cross));R=np.stack([cross,up,axis],axis=1);c=(a+b)/2
        out.append(G.E('accessory',c,(width,thickness,np.linalg.norm(b-a)/2),xform=R,center=c))
    if kind==FORMS[0]:
        for s in (-1,1):
            a=at(0,s*2,4,1);b=at(3,s*27,23,-12);n=tail@G.v(-s*.5,.64,.55)
            plate(a,b,7.6,.95,n);c=at(4,s*23,9,-13);plate(a,c,6.5,1.,n)
            for tip in (b,c):cone(a+tail@G.v(0,.7,.6),a+(tip-a)*.87+tail@G.v(0,.7,.6),.7,.28)
    elif kind==FORMS[1]:
        for s in (-1,1):
            a=parts['arm_left' if s>0 else 'arm_right'][0].args[0];b=a+turn@G.v(s*10,5,-3)
            plate(a+turn@G.v(0,1,0),b,4.5,2.7,turn@G.v(s*.6,.7,.25));cone(b-turn@G.v(s*1.2,1,0),b+turn@G.v(s*4,3,-3),2.3,.22)
            p=a+turn@G.v(s*3,-3,-2);plate(p,p+turn@G.v(s*4,-6,-3),3.2,1.7,turn@G.v(s,0,.5))
    elif kind==FORMS[2]:
        a=at(6,0,0,-2);b=at(6,0,6,-10);c=at(6,0,10,-16)
        cone(a,b,2.8,2.1);cone(b,c,2.1,1.7)
        for s in (-1,1):
            d=c+tail@G.v(s*6,4,-5);e=d+tail@G.v(s*4,6,1)
            cone(c,d,1.7,1.25);cone(d,e,1.25,.18);cone(d,d+tail@G.v(-s*2,4,-2),.9,.2)
    else:
        a,b,_,_=body[8].args;root=a+(b-a)*.70
        for s in (-1,1):
            for i,(x,y,z) in enumerate(((8,8,-4),(13,4,-3),(14,-2,-3),(9,-7,-4))):
                start=root+turn@G.v(s*2,-1,-1);tip=root+turn@G.v(s*x,y,z)
                plate(start,tip,3.6 if i in (1,2) else 3.0,.95,turn@G.v(0,.15,1))
            for i in (1,3):
                r=body[i].args[1];start=at(i,s*r[0]*.55,0,0);tip=at(i,s*(r[0]+6),4,-3);plate(start,tip,2.7,1.0,tail@G.v(0,1,.2))
    return out

def render(yaw):
    with threadpool_limits(limits=1):
        p=G.model('idle',0,anatomy=True);caps={k:G.capture(ps,yaw) for k,ps in p.items()};out=[]
        G.P['wing']=G.pal('263523','455a36','627746','82965b','a7b67b','d3dca9','eef2cf')
        G.P['shell']=G.pal('242c15','424d25','65743b','85984d','b0bd69','d2d98b','ecefba')
        for form in FORMS:
            out.append(G.compose(caps,[(G.capture(accessory(p,'idle',0,form),yaw),'wing' if form in (FORMS[0],FORMS[3]) else 'shell',1.)],'natural'));print(form,yaw,flush=True)
        return out
if __name__=='__main__':
    dest=Path('../review')
    with ProcessPoolExecutor(max_workers=4) as ex:rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    for i in (0,2):board(rows[i:i+2],[f'{chr(69+j)} / {FORMS[j]}' for j in range(i,i+2)],['Front','Right','Left','Rear'],f'MANTIS / ACCESSORIES {i//2+3}','Actual 3D attachments - 3x native pixels',dest/f'accessories_{i//2+3}.png')
    np.savez_compressed(dest/'accessories_2_native.npz',rows=rows)
