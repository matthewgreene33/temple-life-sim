"""Art-only silhouette test using preserved Living Bone B adapter.
Abdomen sections vary in model space around their common root.
Head, arms, thorax, leg joints and foot targets are untouched.
"""
from pathlib import Path
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_bone_skeletal import skeletal_model
from mantis_compound_study import board
FORMS = [('A / Original',1.,1.,1.),('B / Broad abdomen',1.60,1.24,.90),('C / Long tapered abdomen',.77,.88,1.45)]
YAW=(0,90,-90,180)
def form_model(anim,frame,form):
    _,width,height,length=form
    parts=G.model(anim,frame,anatomy=True)
    _,pitch,yaw,_=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    root=parts['body'][0].args[0]
    for i in range(7):
        p=parts['body'][i];c,r=p.args
        q=(c-root)@tail;q[2]*=length
        taper=1-.18*i/6 if length>1 else 1.
        radius=(r[0]*width*taper,r[1]*height*taper,r[2]*length)
        if form==FORMS[0]:continue
        center=root+tail@q
        parts['body'][i]=G.E('body',center,radius,xform=tail,center=center)
    return parts

def run(dest):
    dest=Path(dest);dest.mkdir(parents=True,exist_ok=True)
    G.P['bone']=G.pal('49352b','6f523b','977b58','c0a477','dfc79c','f3e3bd','fff4d9')
    with threadpool_limits(limits=1):
        rows={mat:[] for mat in ('natural','bone')};cache={}
        for form in FORMS:
            parts=form_model('idle',0,form)
            for mat in rows:
                p=skeletal_model(parts,'idle',0,'paired') if mat=='bone' else parts
                imgs=[]
                for yaw in YAW:
                    caps={}
                    for name,prims in p.items():
                        k=(mat,name,yaw)
                        if name=='body' or k not in cache:
                            cap=G.capture(prims,yaw)
                            if name!='body':cache[k]=cap
                        else:cap=cache[k]
                        caps[name]=cap
                    imgs.append(G.compose(caps,[],mat))
                    print(form[0],mat,yaw,flush=True)
                rows[mat].append(imgs)
        for mat,imgs in rows.items():
            board(imgs,[f[0] for f in FORMS],['Front','Right','Left','Rear'],f'MANTIS / {mat.upper()} BODY FORMS','Actual posed SDF geometry - 3x native pixels',dest/f'{mat}_body_review.png')
        np.savez_compressed(dest/'body_review_native.npz',**{k:np.array(v) for k,v in rows.items()})
if __name__=='__main__':
    import sys
    run(sys.argv[1] if len(sys.argv)>1 else '.')
