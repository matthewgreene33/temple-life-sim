"""Art-only fit review: posed local attachment frames."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_compound_study import board
from mantis_bone_body_review import FORMS, form_model
from mantis_silhouette_review import NEW, build
import mantis_accessory_review as A
import mantis_accessory_review_2 as B
from sdf3d import rot_x,rot_y
YAW=(0,90,-90,180)
LABELS=[f[0] for f in FORMS+NEW]
ACCESSORIES=A.FORMS+B.FORMS

def body(index,anim='idle',frame=0):
    return form_model(anim,frame,FORMS[index]) if index<3 else build(anim,frame,NEW[index-3])

def forked_tail(parts,anim,frame):
    _,pitch,yaw,_=G.pose(anim,frame)
    tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
    last=parts['body'][6];c,r=last.args
    orient=last.xform if last.xform is not None else tail
    root=c+orient@G.v(0,0,-.4*r[2])
    out=[]
    def cone(a,b,ra,rb=.2):out.append(G.C('accessory',a,b,ra,rb))
    def at(x,y,z):return root+orient@G.v(x,y,z)
    b=at(0,6,-8);tip=at(0,10,-14)
    cone(root,b,2.8,2.1);cone(b,tip,2.1,1.7)
    for s in (-1,1):
        d=tip+orient@G.v(s*6,4,-5);e=d+orient@G.v(s*4,6,1)
        cone(tip,d,1.7,1.25);cone(d,e,1.25,.18);cone(d,d+orient@G.v(-s*2,4,-2),.9,.2)
    return out

def accessory(parts,anim,frame,kind):
    if kind=='Forked tail':return forked_tail(parts,anim,frame)
    return (A if kind in A.FORMS else B).accessory(parts,anim,frame,kind)

def render(yaw):
    with threadpool_limits(limits=1):
        G.P['shell']=G.pal('242c15','424d25','65743b','85984d','b0bd69','d2d98b','ecefba')
        base=body(0);cache={k:G.capture(ps,yaw) for k,ps in base.items() if k!='body'}
        rows=[]
        for i in range(6):
            p=body(i);caps={'body':G.capture(p['body'],yaw),**cache}
            cap=G.capture(forked_tail(p,'idle',0),yaw)
            rows.append(G.compose(caps,[(cap,'shell',1.)],'natural'))
            print(LABELS[i],yaw,flush=True)
        return rows

if __name__=='__main__':
    dest=Path('../review')
    with ProcessPoolExecutor(max_workers=4) as ex: rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    for s in (0,3):board(rows[s:s+3],LABELS[s:s+3],['Front','Right','Left','Rear'],f'MANTIS / FORKED TAIL FIT {s//3+1}','Actual SDF geometry - tail follows terminal abdomen frame - 3x',dest/f'tail_fit_{s//3+1}.png')
    np.savez_compressed(dest/'tail_fit_native.npz',rows=rows)
