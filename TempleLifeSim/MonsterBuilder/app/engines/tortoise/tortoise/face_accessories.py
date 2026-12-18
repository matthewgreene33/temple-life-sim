"""Independent sculpted facial adornments; fitted in head/jaw-local SDF coordinates."""
import ctypes as ct
import numpy as np
from . import engine
FACE_ACCESSORIES={
 'dragon_whiskers':'Dragon Whiskers',
 'river_barbels':'River Barbels',
 'sage_beard':'Sage Beard',
 'cheek_spines':'Cheek Spines',
 'gill_frills':'Gill Frills',
 'brow_crest':'Brow Crest',
 'forehead_jewel':'Forehead Jewel',
 'ivory_tusks':'Ivory Tusks',
}
OPTIONS=('none',*FACE_ACCESSORIES)
FINISH={
 'whisker':'2c251b 61513b 967c51 c9b17b e9d8a2 f9edc9 fff8dc',
 'barbel':'2c2820 645640 8d7957 b4a27a d5c49d f1dec0 fcefd2',
 'hair':'383329 6d6757 9b9180 c1b5a0 e4d9bf f5ecd5 fff9e8',
 'horn':'2b251e 60513c 937d57 c7ad7e e5d0a4 f5e6c5 fff5d9',
 'fin':'233c39 3c6058 54877a 78a697 b0cab1 d1e3c8 eaf4dd',
 'fin_rib':'34433c 536d60 779783 9bb49b c2cfb0 dbe3c8 f6efda',
 'gold':'372718 79511e b1843c dbb45b f7d67d fff0bc fffff0',
 'jewel':'102e2b 1b5144 317963 62ad87 9de2b9 d5ffdf f4fff2',
 'bone':'302822 6d5d4a a18b70 cbb69a e7d5b5 f6e6c8 fff3da',
}

def sample(prims, frame, D, points):
    arr=engine.pack(prims)
    world=np.ascontiguousarray((np.asarray(points)*D)@frame.R.T+frame.c,dtype=float)
    out=np.empty(len(world),dtype=float)
    ptr=lambda a:a.ctypes.data_as(ct.c_void_p)
    engine.lib().scene_sample(ptr(arr),len(prims),int(arr['grp'].max())+1,None,0,ptr(world),len(world),ptr(out))
    return out

def sculpt(T,face,prims,owners,frames,D,add):
    name=T.face_accessory
    if name in (None,'none'):return
    if name not in FACE_ACCESSORIES:raise ValueError(name)
    if not face or not face.get('natural'):raise ValueError('Facial accessories require an approved modern head')
    # Exclude the eyes, shell, neck and existing decorative horns from attachment
    # searches. Jaw own frame is rebuilt from pose, never transported with skull.
    bases={k:[p for p,o in zip(prims,owners) if o in (('head','beak') if k=='head' else ('jaw',)) and 'head_finish' not in p] for k in ('head','jaw')}
    # sample exact surfaces with the relief already active.
    def anchor(frame,point,axis,sign):
        a=np.array(point,float);ray=np.tile(a,(101,1));ray[:,axis]=np.linspace(25*sign,0,101) if axis!=1 or sign>0 else np.linspace(-25,0,101)
        d=sample(bases[frame],frames[frame],D,ray)
        hits=np.flatnonzero(d<0)
        if not len(hits):raise ValueError((name,face['title'],frame,point,axis,sign))
        i=hits[0];lo=ray[i].copy();hi=ray[max(0,i-1)].copy()
        for _ in range(12):
            mid=(lo+hi)/2
            if sample(bases[frame],frames[frame],D,[mid])[0]<0:lo=mid
            else:hi=mid
        root=(lo+hi)/2
        return root
    h=T.head_scale
    m,mr=map(np.array,face['muzzle']); skull,sr=map(np.array,face['skull']);j,jr=map(np.array,face['jaw_shape'])
    def cheek(s, y=None, z=None):
        return anchor('head',(0,m[1] if y is None else y,m[2]+.48*mr[2] if z is None else z),0,s)
    def crown(x=0.,z=None):
        return anchor('head',(x,0,skull[2]+.25*sr[2] if z is None else z),1,1)
    def jawside(s,z=None):
        return anchor('jaw',(0,j[1],j[2]+.45*jr[2] if z is None else z),0,s)
    def underside(x=0.,z=None):
        return anchor('jaw',(x,0,j[2]+.30*jr[2] if z is None else z),1,-1)
    def ell(a,delta,r,finish,frame='head',rot=None):
        p=add('face_accessory' if frame=='head' else 'jaw_accessory',frames[frame],0,(a+np.array(delta))*D,np.array(r)*D,grp=8,blend=.1,rot=rot)
        p['face_finish']=finish
    def path(a,ds,rs,finish,frame='head'):
        points=np.array([a+np.array(q) for q in ds])
        for p,q,r,t in zip(points,points[1:],rs,rs[1:]):
            assert np.linalg.norm((q-p)*D)>abs(r-t)*h
            v=add('face_accessory' if frame=='head' else 'jaw_accessory',frames[frame],1,p*D,q*D,r*h,t*h,grp=8,blend=.12)
            v['face_finish']=finish
    for s in (-1,1):
        if name=='dragon_whiskers':
            a=cheek(s,y=m[1]-.08*mr[1],z=m[2]+.72*mr[2])
            ell(a,(-.52*s,0,0),(1.15,.95,1.2),'horn')
            # Long pair swept forward, outward, then curling back up.
            path(a,[(-.65*s,0,0),(2.5*s,-.65,2.6),(5.3*s,-1.4,5.2),(8.2*s,-.7,7.4),(9.1*s,1.35,8.1),(8.8*s,3.0,7.7)],[.99,.91,.83,.75,.64,.54],'whisker')
            # shorter secondary tendril with distinct downwards silhouette
            b=cheek(s,y=m[1]-.42*mr[1],z=m[2]+.69*mr[2])
            path(b,[(-.65*s,0,0),(2.8*s,-1.5,1.1),(5.5*s,-3.1,3.5),(7.6*s,-4.4,4.9)],[.94,.87,.69,.54],'whisker')
        elif name=='river_barbels':
            a=cheek(s,y=m[1]-.43*mr[1],z=m[2]+.18*mr[2])
            path(a,[(-.7*s,0,0),(2.2*s,-1.3,1.8),(3.3*s,-3.7,3.9),(2.2*s,-6.6,5.2),(.9*s,-8.1,5.0)],[1.18,1.02,.88,.73,.58],'barbel')
            b=cheek(s,y=m[1]-.48*mr[1],z=m[2]+.64*mr[2])
            path(b,[(-.55*s,0,0),(1.5*s,-2.2,2.1),(1.8*s,-4.5,3.),(1*s,-6.,3.8)],[.88,.78,.65,.55],'barbel')
        elif name=='sage_beard':
            a=jawside(s)
            path(a,[(-.8*s,0,0),(1.0*s,-2.3,.9),(.6*s,-5.1,1.5),(-.25*s,-7.8,2.5)],[1.75,1.6,1.2,.64],'hair','jaw')
            b=underside(s*jr[0]*.36)
            path(b,[(0,.65,0),(.4*s,-2.3,.8),(.8*s,-5.9,1.8),(.35*s,-9.4,2.3)],[1.75,1.8,1.36,.67],'hair','jaw')
        elif name=='cheek_spines':
            for i in range(3):
                a=cheek(s,y=skull[1]-.48*sr[1]+i*.88,z=skull[2]+(i-1)*sr[2]*.35)
                path(a,[(-.75*s,0,0),(2.0*s,.2,-.65),(3.85*s,(i-1)*1.65,-2.0),(4.8*s,(i-1)*2.8,-3.9)],[1.6-i*.10,1.28-i*.1,.86,.55],'horn')
        elif name=='gill_frills':
            a=cheek(s,y=skull[1]-.22*sr[1],z=skull[2]-.23*sr[2])
            # Layered swept leaf lobes, with a raised stiffened root along the cheek.
            for i in range(4):
                dy=(1.7-i)*2.5
                path(a,[(-.8*s,.2*dy,0),(2.1*s,.52*dy,-1.6),(4.5*s,dy,-3.6),(6.9*s,dy*1.2,-6.4)],[1.8,1.8,1.35,.58],'fin')
                path(a,[(.2*s,.3*dy,1),(2.2*s,.6*dy,-.4),(4.9*s,dy,-2.8)],[.8,.78,.56],'fin_rib')
        elif name=='brow_crest':
            for i in range(3):
                a=crown(s*sr[0]*(.25+.09*i),skull[2]+(.42-.37*i)*sr[2])
                path(a,[(0,-.65,0),(.45*s,1.7,-.6),(1.3*s,3.8,-2.4),(1.7*s,4.9,-3.8)],[1.48-i*.12,1.38-i*.1,.96,.55],'horn')
        elif name=='ivory_tusks':
            a=jawside(s,z=j[2]+.53*jr[2])
            ell(a,(-.52*s,0,0),(1.6,1.5,1.8),'bone','jaw')
            path(a,[(-.8*s,0,0),(1.6*s,-.9,1.7),(2.6*s,.0,3.7),(2.5*s,2.4,5.0),(1.6*s,4.3,5.3)],[1.8,1.65,1.27,.92,.60],'bone','jaw')
    if name=='sage_beard':
        a=underside(0,j[2]+.49*jr[2])
        path(a,[(0,.7,0),(0,-2.6,1.5),(0,-6.2,2.7),(0,-11.,3.3)],[2.65,2.45,1.8,.62],'hair','jaw')
    elif name=='forehead_jewel':
        a=crown(0,skull[2]+.70*sr[2])
        # Embedded gold setting, raised faceted tear; tiara-like arcs contour forehead.
        ell(a,(0,.12,0),(2.8,.95,3.05),'gold')
        # keel-like gemstone body on the forehead, visible both from battle and front
        p=add('face_accessory',frames['head'],0,(a+np.array([0,1.0,.55]))*D,np.array([1.8,1.65,2.5])*D,grp=8,blend=.05)
        p['face_finish']='jewel'
        for s in (-1,1):
            b=crown(s*.40*sr[0],skull[2]+.50*sr[2])
            path(b,[(0,-.4,0),(.2*s,.55,.1),(.9*s,.7,-1.6),(1.0*s,.3,-3.)],[.85,.85,.76,.58],'gold')

def paint_face_accessory(c,p,model):
    from .paint import ramp,tones,PAL
    from .materials import skins,GEMS,gem_body_tones
    tags=np.array([v.get('face_finish','') for v in model['prims']]+[''])
    finish=tags[np.clip(c['pid'],-1,len(tags)-1)]
    mask=c['cov']&np.isin(p['owner'],('face_accessory','jaw_accessory'))
    if not mask.any():return p
    override=model['spec'].face_accessory_material
    for k,col in FINISH.items():
        m=mask&(finish==k)
        if not m.any():continue
        t=tones(c['light']);pal=ramp(col)
        if override:
            value=model['spec'].skin_material if override=='inherit' else override
            pal=ramp(skins[value][0]) if value else PAL['skin']
            if value in GEMS:t=gem_body_tones(c,p)
        elif k=='jewel':t=gem_body_tones(c,p)
        # Thin whiskers should remain legible as lit filaments, not all-black outline.
        if k in ('whisker','barbel'):
            t=np.maximum(t,2)
            p['rgb'][m]=pal[t[m]]
            p['rgb'][m&c['border']&(c['light']<.24)]=pal[0]
        else:
            p['rgb'][m]=pal[t[m]]
            p['rgb'][m&(c['border']|c['crease'])]=pal[0]
    return p
