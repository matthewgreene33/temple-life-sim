"""Art-only dorsal attachments; posed model-space SDF geometry."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_compound_study import board
from sdf3d import rot_x,rot_y
FORMS=('Folded wings','Carapace','Dorsal spines','Raised crest')
YAW=(0,90,-90,180)
def accessory(parts,anim,frame,kind):
    _,pitch,yaw,_=G.pose(anim,frame); tail=rot_y(-yaw*.45)@rot_x(pitch*.36);body=parts['body'];out=[]
    def at(i,x,y,z):return body[i].args[0]+tail@G.v(x,y,z)
    def spike(a,b,r):out.append(G.C('accessory',a,b,r,.18))
    def plate(a,b,w,h,vert=False):
        axis=G.norm(b-a);cross=tail@G.v(1,0,0) if vert else G.norm(np.cross(G.v(0,1,0),axis));up=G.norm(np.cross(axis,cross));cross=np.cross(up,axis);R=np.stack([cross,up,axis],axis=1);c=(a+b)/2
        out.append(G.E('accessory',c,(w,h,np.linalg.norm(b-a)/2),xform=R,center=c))
    if kind==FORMS[0]:
        for s in (-1,1):
            a=at(0,s*2,5,2);b=at(6,s*4,4,-9);plate(a,b,4.6,1.05);spike(a+tail@G.v(s*.8,1,0),b+tail@G.v(0,.9,0),.48)
    elif kind==FORMS[1]:
        for i in range(1,6):
            c,r=body[i].args;p=at(i,0,r[1]*.55,0);out.append(G.E('accessory',p,(r[0]*1.37,r[1]*.68,3.15),xform=tail,center=p))
    elif kind==FORMS[2]:
        for i in range(7):
            c,r=body[i].args;spike(at(i,0,r[1]*.72,0),at(i,0,r[1]+10-i*.9,-3.8),2.2-i*.16)
        for s in (-1,1):
            for i in (1,3,5):
                c,r=body[i].args;spike(at(i,s*r[0]*.7,2,0),at(i,s*(r[0]+4),5,-3),1.55)
    else:
        for i in range(5):
            c,r=body[i].args;plate(at(i,0,r[1]*.5,1),at(i,0,r[1]+16-2*i,-5),.85,3.5-i*.32,True)
    return out

def render(yaw):
    with threadpool_limits(limits=1):
        p=G.model('idle',0,anatomy=True);caps={k:G.capture(ps,yaw) for k,ps in p.items()};out=[]
        G.P['wing']=G.pal('263523','455a36','627746','82965b','a7b67b','d3dca9','eef2cf')
        G.P['shell']=G.pal('242c15','424d25','65743b','85984d','b0bd69','d2d98b','ecefba')
        for form in FORMS:
            out.append(G.compose(caps,[(G.capture(accessory(p,'idle',0,form),yaw),'wing' if form==FORMS[0] else 'shell',1.)],'natural'));print(form,yaw,flush=True)
        return out
if __name__=='__main__':
    dest=Path('../review')
    with ProcessPoolExecutor(max_workers=4) as ex:rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    for i in (0,2):board(rows[i:i+2],[f'{chr(65+j)} / {FORMS[j]}' for j in range(i,i+2)],['Front','Right','Left','Rear'],f'MANTIS / ACCESSORIES {i//2+1}','Actual 3D attachments - 3x native pixels',dest/f'accessories_{i//2+1}.png')
    np.savez_compressed(dest/'accessories_native.npz',rows=rows)
