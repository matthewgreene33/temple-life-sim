"""Living Bone study: turn posed anatomical anchors into skeletal parts.
This is a Mantis-specific adapter, not a universal skeletal mesh.
All bones are actual raymarched geometry. No screen-space edits.
"""
import numpy as np
import mantis_material_gallery as G

def skeletal_model(parts,anim,frame,style='open',form='classic'):
    result={k:list(v) for k,v in parts.items()}
    shift,pitch,yaw,flick=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    turn=G.rot_y(yaw)@G.rot_x(pitch)
    b=[]
    def oval(out,name,c,r,R=None):
        out.append(G.E(name,c,r,xform=R,center=c))
    def rod(out,name,a,z,ra,rb=None):
        out.append(G.C(name,a,z,ra,ra if rb is None else rb))
    def joint(out,name,p,r):
        oval(out,name,p,(r,r,r))
    def longbone(out,name,a,z,r):
        # Joint knobs with a narrower shaft, rather than recolored chitin.
        d=z-a;length=np.linalg.norm(d)
        if length<.4:return
        rod(out,name,a+d*.13,z-d*.13,r*.66,r*.56)
        joint(out,name,a,r)
        joint(out,name,z,r*.86)
    abdomen=parts['body'][:7]
    for i in range(6):
        c,r=abdomen[i].args;z,rz=abdomen[i+1].args
        rod(b,'body',c,z,1.45 if i<4 else 1.15,1.35 if i<4 else .75)
        oval(b,'body',c,(2.15 if i<4 else 1.65,1.95 if i<4 else 1.45,1.25),abdomen[i].xform if abdomen[i].xform is not None else tail)
    # Shape-specific ribs retain the original open skeletal construction.
    indices = {'broad': (0,1,3,5), 'tapered': (0,1,2,3,4,5),
               'leaf': (0,2,3,5)}.get(form,(0,2,4))
    for i in indices:
        c,r=abdomen[i].args
        orient=abdomen[i].xform if abdomen[i].xform is not None else tail
        width,height,sweep,thick,arc = 1.,1.,.9,1.03 if i<4 else .86,2.44
        if form=='broad':
            width,height,sweep,thick,arc=1.25,1.25,1.1,1.32 if i<4 else 1.05,2.72
        elif form=='tapered':
            width,height,sweep,thick,arc=1.13,1.12,1.2,1.12 if i<4 else .9,2.48
        elif form=='leaf':
            width,height,sweep,thick,arc=1.23,1.12,-2.4,1.22 if i<4 else .97,2.25
        for s in (-1,1):
            path=[c+orient@G.v(s*r[0]*width*np.sin(t),r[1]*height*np.cos(t),sweep*np.sin(t))
                  for t in np.linspace(0,arc,9)]
            for a,z in zip(path,path[1:]):rod(b,'body',a,z,thick)
            joint(b,'body',path[-1],thick*.85)
    # A tapered sternum and neck, linked by substantial joint ends.
    a,z,ra,rb=parts['body'][7].args
    longbone(b,'body',a,z,2.8*ra/4.6)
    a,z,ra,rb=parts['body'][8].args
    longbone(b,'body',a,z,2.55*ra/4.6)
    # Four walking legs. Preserve all existing foot targets and knee bends.
    for i in range(9,len(parts['body']),3):
        upper,lower,foot=parts['body'][i:i+3]
        a,z,ra,rb=upper.args
        longbone(b,'body',a,z,2.45*ra/2.6)
        a,z,ra,rb=lower.args
        longbone(b,'body',a,z,1.85*ra/1.55)
        b.append(foot)
    result['body']=b
    for name in ('arm_left','arm_right'):
        a=parts[name];out=[]
        p0,p1,_,_=a[0].args
        _,p2,_,_=a[1].args
        _,p3,_,_=a[2].args
        longbone(out,name,p0,p1,2.0)
        longbone(out,name,p1,p3,2.55)
        # Optional paired radius/ulna-like bones with a real gap.
        if style=='paired':
            d=G.norm(p3-p1);side=G.norm(np.cross(d,G.v(0,0,1)))
            if np.linalg.norm(side)<.1:side=G.v(1,0,0)
            out=[]
            longbone(out,name,p0,p1,2.0)
            for s in (-1,1):
                mid=(p1+p3)*.5+side*s*2.25
                rod(out,name,p1,mid,1.22,1.05)
                rod(out,name,mid,p3,1.05,1.12)
            joint(out,name,p1,2.25);joint(out,name,p3,1.9)
        # Keep the recognizable sickle silhouette as a solid bony blade.
        out+=a[3:]
        result[name]=out
    # Skull with real recessed eye cavities; tiny spectral eyes are separate.
    from sdf3d import E
    c,r=parts['head'][0].args
    gaze=G.rot_y(yaw*.4)@G.rot_x(pitch*.3)
    cut=[]
    for pr in parts['eyes']:
        ec,er=pr.args
        cut.append(E('cut',ec,(er[0]*1.17,er[1]*1.12,er[2]*1.17)))
    result['head']=[E('head',c,r,cut=cut)]+parts['head'][1:]
    result['eyes']=[]
    for pr in parts['eyes']:
        ec,er=pr.args
        # Shrink toward skull to leave dark hollows and a point of life.
        center=c+(ec-c)*.80
        oval(result['eyes'],'eyes',center,(1.35,1.55,1.40))
    return result

def bone_cover(parts,anim,frame):
    # The secondary covering never removes flesh. Ribs wrap existing shell.
    shift,pitch,yaw,_=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    ribs=[]
    for i in (0,2,4):
        c,r=parts['body'][i].args
        path=[c+tail@G.v(np.sin(t)*r[0]*1.08,np.cos(t)*r[1]*1.1,0)
              for t in np.linspace(-2.15,2.15,13)]
        for a,z in zip(path,path[1:]):ribs.append(G.C('ribs',a,z,1.05,1.05))
    return ribs

def main(dest):
    from pathlib import Path
    from threadpoolctl import threadpool_limits
    import mantis_compound_study as S
    parts=G.model('idle',0,anatomy=True)
    yaws=(0,90,-90,180)
    G.P['bone']=G.pal('49352b','6f523b','977b58','c0a477','dfc79c','f3e3bd','fff4d9')
    variants=[]
    with threadpool_limits(limits=1):
        for style in ('open','paired'):
            model=skeletal_model(parts,'idle',0,style)
            variants.append([G.compose({name:G.capture(prs,yaw) for name,prs in model.items()},[],'bone') for yaw in yaws])
        ribs=bone_cover(parts,'idle',0)
        variants.append([G.compose({name:G.capture(prs,yaw) for name,prs in parts.items()},[(G.capture(ribs,yaw),'bone',1.)],'natural') for yaw in yaws])
    S.board(variants,['A / Living Bone - jointed skeleton','B / Living Bone - paired forearm bones','C / Chitin + Bone - external rib covering'],
            ['Front','Right','Left','Rear'],'MANTIS / LIVING BONE',
            'True open ribs and pose-driven skeletal joints - 3x game pixels',str(dest))
if __name__=='__main__':
    main('mantis_bone_skeletal.png')
