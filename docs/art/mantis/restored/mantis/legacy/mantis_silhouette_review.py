"""Natural Mantis silhouette proposals using existing model-space SDF geometry."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_bone_body_review import form_model, FORMS
from mantis_compound_study import board
from sdf3d import rot_y,rot_x
NEW=[('D / Armored bruiser',1.10,1.26,.76,0.,1.62,1.70),('E / Leaf abdomen',1.92,.44,1.16,0.,.92,.93),('F / Arched abdomen',.97,1.06,1.03,12.,1.02,1.12)]
YAW=(0,90,-90,180)
def build(anim,frame,form):
    label,w,h,l,arch,chest,legs=form
    p=form_model(anim,frame,(label,w,h,l))
    _,pitch,yaw,_=G.pose(anim,frame)
    tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
    for i in range(7):
        orig=p['body'][i];center,r=orig.args;t=i/6
        c=center+tail@G.v(0,arch*t*t,0)
        rot=tail@rot_x(np.degrees(np.arctan2(2*arch*t,24*l)))
        p['body'][i]=G.E('body',c,r,xform=rot,center=c)
    for i in range(7,len(p['body'])):
        old=p['body'][i];a,b,ra,rb=old.args
        m=chest if i<9 else legs
        p['body'][i]=G.C('body',a,b,ra*m,rb*m,blend=old.blend)
    return p

def render(yaw):
    with threadpool_limits(limits=1):
        base=G.model('idle',0,anatomy=True)
        caps={name:G.capture(prims,yaw) for name,prims in base.items() if name!='body'}
        out=[]
        for form in NEW:
            parts=build('idle',0,form)
            c={'body':G.capture(parts['body'],yaw),**caps}
            out.append(G.compose(c,[],'natural'))
            print(form[0],yaw,flush=True)
        return out

def main(dest):
    dest=Path(dest);dest.mkdir(parents=True,exist_ok=True)
    old=np.load(dest/'body_review_native.npz')['natural']
    with ProcessPoolExecutor(max_workers=4) as ex:
        new=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    allrows=np.concatenate([old,new]);labels=[f[0] for f in FORMS]+[f[0] for f in NEW]
    for s in (0,3):
        board(allrows[s:s+3],labels[s:s+3],['Front','Right','Left','Rear'],f'MANTIS / BODY FORMS {s//3+1}', 'Natural chitin - actual SDF geometry - 3x native pixels',dest/f'silhouettes_{s//3+1}.png')
    np.savez_compressed(dest/'silhouette_native.npz',natural=allrows)
if __name__=='__main__':
    import sys
    main(sys.argv[1])
