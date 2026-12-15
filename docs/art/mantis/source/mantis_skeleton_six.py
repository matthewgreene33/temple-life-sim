"""Render the six approved body forms as actual Living Bone B geometry."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_bone_body_review import form_model,FORMS
from mantis_silhouette_review import build,NEW
from mantis_bone_skeletal import skeletal_model
from mantis_compound_study import board
YAW=(0,90,-90,180)
def render(yaw):
    G.P['bone']=G.pal('49352b','8e7459','ac9069','c0a477','dfc79c','f3e3bd','fff4d9')
    with threadpool_limits(limits=1):
        out=[];cache={}
        for i,f in enumerate(FORMS+NEW):
            p=form_model('idle',0,f) if i<3 else build('idle',0,f)
            bone=skeletal_model(p,'idle',0,'paired')
            if not cache:cache={name:G.capture(prs,yaw) for name,prs in bone.items() if name!='body'}
            caps={'body':G.capture(bone['body'],yaw),**cache}
            out.append(G.compose(caps,[],'bone'))
            print(f[0],yaw,flush=True)
        return out
if __name__=='__main__':
    import sys
    dest=Path(sys.argv[1]);dest.mkdir(parents=True,exist_ok=True)
    with ProcessPoolExecutor(max_workers=4) as ex: rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    labels=[f[0] for f in FORMS+NEW]
    for s in (0,3):board(rows[s:s+3],labels[s:s+3],['Front','Right','Left','Rear'],f'MANTIS / LIVING BONE FORMS {s//3+1}','Actual SDF geometry - 3x native pixels',dest/f'skeleton_six_{s//3+1}.png')
    np.savez_compressed(dest/'skeleton_six_native.npz',bone=rows)
