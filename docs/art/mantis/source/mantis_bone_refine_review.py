"""Review revised skeletal B/C/E and a bone-anchored flame overlay. Art only."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_bone_body_review import form_model, FORMS
from mantis_silhouette_review import build, NEW
from mantis_bone_skeletal import skeletal_model
from mantis_compound_study import board
YAW=(0,90,-90,180)

def flame_on_bone(bone,frame=0):
    # Roots are actual vertebrae or elbow/wrist joints, not deleted skin.
    sources=[(bone['body'][2*i+1].args[0],h) for i,h in ((1,7),(3,9),(5,6))]
    for arm in ('arm_left','arm_right'):
        sources.append((bone[arm][7].args[0],9))
        sources.append((bone[arm][8].args[0],8))
    outer=[]; core=[]
    for i,(p,h) in enumerate(sources):
        phase=frame*np.pi/3+i*1.7; s=1 if i%2 else -1
        h=h*(1+.12*np.sin(phase)); bend=s*(1.4+.8*np.sin(phase))
        root=p+G.v(0,.6,0); mid=root+G.v(bend*.3,h*.4,.2);tip=root+G.v(bend,h,.8)
        outer.extend([G.C('flame',root,mid,1.85,1.48),G.C('flame',mid,tip,1.48,.15),G.C('flame',root+G.v(s*.5,1,0),root+G.v(s*2.5,h*.61,.3),.9,.12)])
        core.append(G.C('hot',root+G.v(0,.5,0),root+G.v(bend*.27,h*.48,.6),.95,.09))
    return [(outer,'flame_glow',1.),(core,'gold',1.)]

def render(yaw):
    G.P['bone']=G.pal('49352b','8e7459','ac9069','c0a477','dfc79c','f3e3bd','fff4d9')
    with threadpool_limits(limits=1):
        out=[];cache={};fire=None
        for f,p in [('broad',form_model('idle',0,FORMS[1])),('tapered',form_model('idle',0,FORMS[2])),('leaf',build('idle',0,NEW[1]))]:
            bone=skeletal_model(p,'idle',0,'paired',form=f)
            if not cache:cache={name:G.capture(prs,yaw) for name,prs in bone.items() if name!='body'}
            caps={'body':G.capture(bone['body'],yaw),**cache}
            out.append(G.compose(caps,[],'bone'))
            print(f,yaw,flush=True)
            if f=='broad':
                fire=G.compose(caps,[(G.capture(ps,yaw),mat,alpha) for ps,mat,alpha in flame_on_bone(bone)],'bone')
                print('fire',yaw,flush=True)
        return out+[fire]
if __name__=='__main__':
    import sys
    dest=Path(sys.argv[1]);dest.mkdir(parents=True,exist_ok=True)
    with ProcessPoolExecutor(max_workers=4) as ex: rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    board(rows[:3],['B / Expanded rib cage','C / Extended articulated ribs','E / Flattened skeletal fan'],['Front','Right','Left','Rear'],'MANTIS / BONE REFINEMENT','True model-space ribs - 3x native pixels',dest/'bone_refinement.png')
    board(rows[3:],['B / Living Bone + Fire'],['Front','Right','Left','Rear'],'MANTIS / BONE + FIRE','Flames rooted in actual skeletal joints - 3x native pixels',dest/'bone_fire.png')
    np.savez_compressed(dest/'bone_refinement_native.npz',bone=rows)
