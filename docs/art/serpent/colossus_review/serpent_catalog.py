"""Approved Ancient Colossus + legacy Serpent identifiers and materials.
All volume and occlusion is traced through the original procedural SDF engine.
"""
from pathlib import Path
import argparse,dataclasses,json,math
from functools import lru_cache
import numpy as np
from PIL import Image
import foundations as F
import slither_review02 as MOVE
import legacy_shaders as L
import palettes as P
import natural_hides as N
import unique_eyes as U
import living_ink as I
import chimera_rig as R

ROOT=Path(__file__).resolve().parent
LEGACY=json.loads((ROOT/'reference/sheet.json').read_text())
HEADS=tuple(LEGACY['heads']); EYES=('eyes_2',); STYLES=(*P.EYE_STYLES,*U.NEW)
RETIRED_MATERIALS={'thousand_eye'}; RETIRED_EYES={'eyes_1','eyes_3','eyes_6','none'}
MATERIALS={k:v for k,v in LEGACY['materials'].items() if k not in RETIRED_MATERIALS}; PATTERNS={k:tuple(v) for k,v in LEGACY['patterns'].items()}
MATERIALS['ink']={**MATERIALS['ink'],'overlays':['ovl_ink']}
ALL_PATTERNS=tuple(p for v in PATTERNS.values() for p in v)
ASPECTS=('neutral',*(k for k in P.BEAST_ASPECTS if k not in RETIRED_MATERIALS),*N.HIDES)
FACINGS={'battle':-25,'down':0,'left':-90,'right':90,'up':180}
ANIMS={'idle':(6,5),'move':(8,10),'bite':(6,12),'crush':(6,12)}
CANVAS=(500,288); PIVOT=(250,160)
SOLID={'ovl_rocks','ovl_ribs','ovl_boils','ovl_icicles','flames','ovl_smoke','ovl_sparks','ovl_ink'}

@dataclasses.dataclass(frozen=True)
class Spec:
    head:str='blunt'
    eye_count:str='eyes_2'
    eye_style:str='slit'
    horn:str='none'
    spines:bool=False
    mouth:bool=True
    material:str='neutral'
    marks:tuple=()
    patterns:tuple=()
    anim:str='idle'
    frame:int=0
    facing:str='battle'
    attachments:tuple=()  # optional (socket, donor, material, scale) records; empty is legacy

def unit(x):return F.unit(np.asarray(x,float))
def smoothstep(x):x=np.clip(x,0,1);return x*x*(3-2*x)
def rot_x(t):
    c,s=np.cos(t),np.sin(t);return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def rot_y(t):
    c,s=np.cos(t),np.sin(t);return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def hi(i,salt):return (math.sin(i*12.9898+salt*78.233)*43758.5453)%1.0

def validate(s):
    assert s.head in HEADS and s.eye_count in EYES and s.eye_style in STYLES
    assert s.horn in ('none','horn','horns') and s.material in ASPECTS
    assert all(m in ASPECTS and m!='neutral' for m in s.marks)
    assert all(p in ALL_PATTERNS for p in s.patterns)
    assert all(sum(x in k for x in s.patterns)<=1 for k in PATTERNS.values())
    assert s.anim in ANIMS and s.facing in FACINGS and 0<=s.frame<ANIMS[s.anim][0]
    R.validate(s.attachments,ASPECTS)
    return s

def material_plan(s):
    hide=s.material; mats=list(dict.fromkeys((hide,*s.marks)))
    info=lambda m:MATERIALS.get(m,{'surface':'','overlays':[],'fills':False})
    surf=info(hide)['surface']; fill=next((m for m in mats[1:] if info(m)['fills']),hide)
    overlays=[]
    for i,m in enumerate(mats):
        row=info(m); ovs=row.get('overlays',[]) if i==0 else row.get('mark_overlays',row.get('overlays',[]))
        overlays.extend((x,m) for x in ovs)
    pats={k:(p,hide) for k,ps in PATTERNS.items() for p in s.patterns if p in ps}
    tinted=[m for m in mats[1:] if m!='ghost' and not info(m)['overlays'] and not (surf and m==fill)]
    for key in ('stripes','spots','belly'):
        if tinted:
            m=tinted.pop(0);p=pats.get(key,(PATTERNS[key][0],hide))[0];pats[key]=(p,m)
    return {'hide':hide,'surface':surf,'fill':fill,'overlays':dict(overlays),'patterns':pats,'unrepresented_marks':tinted,'ghost':'ghost' in mats}

def from_game_look(look,anim='idle',frame=0,facing='battle'):
    """Adapter for the existing resolved beast_look.gd dictionary.
    Returns Spec, explicit plan; runtime scale is a game concern, not baked here.
    """
    parts=look.get('parts',[]); marks=tuple(x for x in look.get('marks',[]) if x not in RETIRED_MATERIALS)
    pats={k:(v[0], 'natural' if v[1] in RETIRED_MATERIALS else v[1]) for k,v in look.get('patterns',{}).items() if k in PATTERNS}
    material=look.get('material','natural'); material='natural' if material in RETIRED_MATERIALS else material; eyes='eyes_2'
    spec=Spec(head=look.get('head','blunt'),eye_count=eyes,eye_style=look.get('eye_style','slit'),horn='horns' if 'horns' in parts else 'horn' if 'horn' in parts else 'none',spines='spines' in parts,mouth=bool(look.get('mouth',True)),material=material,marks=marks,patterns=tuple(v[0] for v in pats.values()),anim=anim,frame=frame,facing=facing,attachments=R.normalize(look.get('chimera_attachments',())))
    plan=material_plan(spec)
    for k,src in [('surface','surface'),('fill','filler')]:
        if src in look:plan[k]=look[src] or ('' if k=='surface' else material)
    if 'overlays' in look:plan['overlays']={('ovl_ink' if k=='ovl_smoke' and v=='ink' else k):v for k,v in look['overlays'] if k not in ('ovl_eyes','ovl_eyes_few') and v not in RETIRED_MATERIALS}
    if material=='ink' or 'ink' in marks:plan['overlays']['ovl_ink']='ink'
    if plan['fill'] in RETIRED_MATERIALS:plan['fill']=material
    if look.get('flames') and 'flames' not in plan['overlays']:plan['overlays']['flames']='burning'
    if 'patterns' in look:plan['patterns']=pats
    plan['ghost']=bool(look.get('translucent',plan['ghost']))
    return validate(spec),plan

def transport_belly(old_t,new_t,old_b):
    out=[]
    for a,b,v in zip(old_t,new_t,old_b):
        axis=np.cross(a,b); c=np.dot(a,b); sn=np.linalg.norm(axis)
        if sn>1e-9:
            k=axis/sn;v=v*c+np.cross(k,v)*sn+k*np.dot(k,v)*(1-c)
        out.append(unit(v-b*np.dot(v,b)))
    return np.array(out)

def pose(s):
    n,fps=ANIMS[s.anim];ph=2*np.pi*s.frame/n;flick=0.;gape=0.
    if s.anim=='move':
        m=MOVE.slither(ph)
        return (m['q'],m['r'],m['arc'],m['bell'],m['tan']),m['head_frame'][:,2],0.,0.
    q0,r,arc,b0,t0=F.make_spine(F.PROFILES['E'][2]);u=arc/arc[-1];d=np.diff(q0,axis=0);ds=np.linalg.norm(d,axis=1);dirs=unit(d)
    mid=(u[:-1]+u[1:])*.5;neck=smoothstep((mid-.77)/.23)
    if s.anim=='idle':
        # At frame zero, the checkpoint's exact rest spine and head.
        if s.frame==0:return (q0,r,arc,b0,t0),unit([t0[-1,0]*.34,-.10,1]),0.,0.
        for j,T in enumerate(dirs):dirs[j]=rot_y(.055*np.sin(ph)*neck[j])@rot_x(.035*np.sin(ph*2)*neck[j])@T
        flick=(0,0,1,.45,0,0)[s.frame]
    elif s.anim=='bite':
        w=(0,-.20,.34,.90,.34,0)[s.frame];gape=(0,18,42,57,26,0)[s.frame]
        for j,T in enumerate(dirs):
            if w>=0:dirs[j]=unit((1-w*neck[j])*T+w*neck[j]*np.array([0.,-.19,1.]))
            else:dirs[j]=rot_x(-w*.62*neck[j])@T
    elif s.anim=='crush':
        squeeze=(0,.38,.66,1.,.48,0)[s.frame];gape=(0,10,28,22,8,0)[s.frame]
        windup=(0,-.45,-.10,.22,.12,0)[s.frame]
        surge=(0.,0.,.30,.72,.28,0.)[s.frame]
        for j,T in enumerate(dirs):
            shape=unit(T*np.array([1-.26*squeeze,1+.05*squeeze,1+.19*squeeze]))
            shape=rot_x(windup*neck[j])@shape
            w=surge*neck[j]
            dirs[j]=unit((1-w)*shape+w*np.array([0.,-.42,1.]))
    q=q0[0]+np.vstack([[0.,0.,0.],np.cumsum(dirs*ds[:,None],axis=0)])
    if s.anim=='crush':
        q[:,0]-=np.mean(q[:,0]-q0[:,0]);q[:,2]-=np.mean(q[:,2]-q0[:,2]);q[:,1]+=max(0.,float(np.max(.86*r+.12-q[:,1])))
    tan=unit(np.gradient(q,axis=0));belly=transport_belly(t0,tan,b0)
    return (q,r,arc,belly,tan),unit([tan[-1,0]*.34,-.10-.002*gape,1]),gape,flick

def cobra_spine(spine,s,forward):
    q,r,arc,bell,tan=spine
    if s.anim=='move':return spine,forward
    # Keep the approved lower 86% of the body, but lift and straighten only
    # the cervical section so the hood is bilateral and vertical behind the skull.
    u=arc/arc[-1];d=np.diff(q,axis=0);ds=np.linalg.norm(d,axis=1);dirs=unit(d)
    mid=(u[:-1]+u[1:])*.5
    erect=smoothstep((mid-.852)/.065)
    neck_transition=smoothstep((mid-.966)/.034)
    target=unit(np.column_stack([np.zeros(len(mid)),1-.85*neck_transition,.12+.88*neck_transition]))
    # For attack frames keep some of the original lunge direction, not frozen hood.
    strength=1.0 if s.anim=='idle' else (.92 if s.frame!=3 else .72)
    w=erect*strength
    dirs=unit((1-w[:,None])*dirs+w[:,None]*target)
    Q=q[0]+np.vstack((np.zeros(3),np.cumsum(ds[:,None]*dirs,axis=0)))
    T=unit(np.gradient(Q,axis=0));B=transport_belly(tan,T,bell)
    return (Q,r,arc,B,T),unit([float(T[-1,0])*.35,-.12-.12*(s.anim=='bite' and s.frame==3),1.])

def build(s,plan_override=None):
    validate(s);plan=material_plan(s) if plan_override is None else plan_override;spine,forward,gape,flick=pose(s)
    if s.head=='cobra':spine,forward=cobra_spine(spine,s,forward)
    m=F.model('E',jaw_open=gape,posed_spine=spine,head_forward=forward)
    q,r,arc,bell,tan=spine;root=m['head_root'];M=m['head_frame'];hs=m['head_scale'];u=arc/arc[-1]
    hscale=np.array({'blunt':(1,1,1),'viper':(1.18,1.02,.91),'cobra':(1.00,.90,1.07),'whip':(.71,.84,1.27)}[s.head],float)
    prim=[];own=[];eye_info={};effects={}
    def put(p,tag,meta=None):
        k=len(prim);prim.append(p);own.append(tag)
        if meta is not None:effects[k]=meta
        return k
    def world(p):return root+M@(np.asarray(p,float)*hs*hscale)
    def ell(c,rad,tag,blend=.25,basis=None,world_space=False,meta=None):
        C=np.asarray(c,float) if world_space else world(c);R=np.asarray(rad,float) if world_space else np.asarray(rad,float)*hs*hscale
        return put(dict(kind=0,a=C,b=R,blend=blend,hasx=1,X=M if basis is None else basis,c=C),tag,meta)
    def cone(a,b,ra,rb,tag,blend=.15,local=False,meta=None):
        if local:a,b=world(a),world(b);ra*=hs;rb*=hs
        return put(dict(kind=1,a=np.asarray(a,float),b=np.asarray(b,float),r1=ra,r2=rb,blend=blend),tag,meta)
    for p,owner in zip(m['pr'],m['owners']):
        if owner=='eye' or (s.head=='cobra' and owner in ('head','jaw')):continue
        p=dict(p)
        if owner in ('head','jaw') and s.head!='blunt':
            C=world((p['a']-root)@M/hs);p['a']=C;p['c']=C;p['b']=p['b']*hscale
        put(p,owner)
    if s.head=='viper':
        for sg in (-1,1):ell((sg*4.9,-.15,-1.7),(2.35,2.4,3.2),'head',.7)
    if s.head=='cobra':
        # Dedicated low, angular cobra skull: a strong postocular ridge and
        # tapered maxilla instead of the rounded general-purpose head. Every
        # volume is traced in the existing head-local frame and same scale.
        ell((0,-.10,-.6),(5.75,2.55,5.25),'head',.55)
        ell((0,-.12,4.72),(4.23,2.04,5.62),'head',.46)
        ell((0,-.38,8.97),(3.10,1.40,2.73),'head',.40)
        for sg in (-1,1):
            ell((sg*3.85,-.28,.15),(2.46,2.18,4.20),'head',.42)
            # The brow ridge descends toward the snout, partially covering
            # the top of a lateral eye. Keep eye pigment/style independent.
            brow=M@F.S.rot_z(sg*11.)@rot_y(-sg*.13)@rot_x(np.deg2rad(10.))
            ell((sg*4.55,1.86,4.02),(1.72,.68,3.40),'head',.62,brow)
        hinge=np.array([0.,-1.7,-2.0]);J=rot_x(np.deg2rad(gape))
        def lower_jaw(c,rad,blend):
            ell(hinge+J@(np.asarray(c)-hinge),rad,'jaw',blend,M@J)
        lower_jaw((0,-1.94,-.30),(4.80,1.17,4.23),.28)
        lower_jaw((0,-1.76,5.60),(3.62,.94,5.25),.22)
        # Real bilateral rib membrane. Ellipsoids have independent lateral
        # width, membrane depth, and axial length, avoiding spherical cone caps.
        spread=2.0 if s.anim=='move' else 13.5
        for j in np.flatnonzero((u>.876)&(u<.994)):
            T=tan[j];X=unit(M[:,0]-T*np.dot(M[:,0],T));B=unit(np.cross(T,X))
            a=(u[j]-.876)/.118
            flare=np.sin(np.pi*np.clip(a,0,1))**.83*(.76+.48*a)
            w=r[j]+spread*flare
            depth=max(1.6,r[j]*.48)
            # Hood extends nearly to the skull but tapers before the eye socket.
            ell(q[j],(w,depth,4.6),'hood',.82,np.column_stack([X,B,T]),True)
    pair=[(np.array([sg*5.22,1.28,5.05]),np.array([1.52,1.32,1.96])) for sg in (-1,1)] if s.head=='cobra' else [(np.array([sg*5.05,1.65,4.25]),np.array([1.65,1.63,2.02])) for sg in (-1,1)]
    for c,rad in pair:
        if s.eye_style in U.NEW:
            # Wider visible iris surface, not increased outward bulge.
            rad=rad*np.array([1.0,1.25,1.24])
        k=ell(c,rad,'eye',0);eye_info[k]=(world(c),rad*hs*hscale,c)
    if s.horn=='horn':
        cone((0,2.40 if s.head=='cobra' else 3.0,.2),(0,7.1,-2.0),1.8,1.0,'horn',local=True);cone((0,7.1,-2.0),(0,9.1,-6.2),1.,.14,'horn',local=True)
    if s.horn=='horns':
        for sg in (-1,1):
            a=(sg*3.7,1.9 if s.head=='cobra' else 2.5,-1.1);b=(sg*5.6,6.4,-4.5);c=(sg*6.7,8.0,-8.6)
            cone(a,b,1.65,.95,'horns',local=True);cone(b,c,.95,.15,'horns',local=True)
    if s.mouth:
        hinge=np.array([0.,-1.7,-2.0]);J=rot_x(np.deg2rad(gape))
        def jaw(p):return hinge+J@(np.asarray(p)-hinge)
        if gape>3:
            ell((0,-1.3,-.45),(3.6,1.8,3.4),'mouth_inside',.15)
            for sg in (-1,1):
                cone((sg*2.15,-.95,7.8),(sg*2.15,-.95-(1.4+gape*.024),7.8-gape*.004),.53,.08,'fang',local=True,blend=.03)
                cone(jaw((sg*1.8,-1.25,6.7)),jaw((sg*1.8,-.2,6.7)),.34,.08,'fang',local=True,blend=.02)
        if flick>.1:
            a=np.array([0.,-1.45,10.25]);b=a+np.array([0,-.13,4.5*flick]);cone(a,b,.40,.28,'tongue',local=True,blend=.05)
            for sg in (-1,1):cone(b,b+np.array([sg*.9,-.2,1.6]),.26,.10,'tongue',local=True,blend=.03)
    def surface(j,a=0):
        side=unit(np.cross(tan[j],bell[j]));d=-bell[j];flat=.86+.07*np.clip((u[j]-.75)*4,0,1)
        p=q[j]+r[j]*(d*flat*np.cos(a)+side*np.sin(a));n=unit(d*np.cos(a)+side*np.sin(a));return p,n,side
    if s.spines:
        for j in np.flatnonzero((u>.59)&(u<.975))[::4]:
            p,n,side=surface(j);cone(p-n*.8,p+n*(3.3+3.5*np.sin(np.pi*(u[j]-.6)/.40))-tan[j]*2,1.65,.18,'spines',.3)
    ovs=plan['overlays'];ph=2*np.pi*s.frame/ANIMS[s.anim][0]
    for j in np.flatnonzero((u>.12)&(u<.965))[::4]:
        if 'ovl_rocks' in ovs:
            p,n,side=surface(j,(hi(j,1)-.5)*2.4);rr=1.9+1.65*hi(j,2);B=np.column_stack([side,unit(np.cross(tan[j],side)),tan[j]])
            ell(p-n*.7,(rr*1.28,rr*.82,rr*1.06),'ovl_rocks',.35,B,True)
        if 'ovl_ribs' in ovs and j%8<4:
            ring=[]
            for a in np.linspace(-1.8,1.8,9):
                p,n,_=surface(j,a);ring.append(p+n*.48)
            for a,b in zip(ring,ring[1:]):cone(a,b,.78,.78,'ovl_ribs',.23)
        if 'ovl_boils' in ovs and hi(j,3)>.28:
            p,n,side=surface(j,(hi(j,4)-.5)*3.7);rr=1.25+1.2*hi(j,5);ell(p-n*.2,(rr,rr,rr),'ovl_boils',.3,world_space=True)
        if 'ovl_icicles' in ovs:
            for a in (-1.30,1.30):
                if hi(j,int((a+2)*6))>.30:
                    p,n,_=surface(j,a);ln=min(3.8+4.5*hi(j,7),max(0.,p[1]-.4))
                    if ln>1.3:cone(p-n*.7,p+np.array([0,-ln,0])+n*.9,1.25,.12,'ovl_icicles',.15)
    if 'flames' in ovs:
        for j in np.flatnonzero((u>.10)&(u<.98))[::5]:
            p,n,side=surface(j,(hi(j,1)-.5)*.9);up=unit(.45*n+np.array([0,.65,0]));h=(10+6*hi(j,2))*(.78+.22*np.sin(ph*2+j*.39));a=p-n*.55;rr=2.5+1.2*hi(j,5)
            for k in range(1,5):
                v=k/4;b=p+up*h*v+side*np.sin(ph+j*.21-v*3.5)*2.4*v
                cone(a,b,rr*(1-(k-1)/4),max(.08,rr*(1-v)),'flames',.20,meta={'base':p,'up':up,'h':h});a=b
    if 'ovl_smoke' in ovs:
        for j in np.flatnonzero((u>.18)&(u<.99))[::8]:
            p,n,side=surface(j);rise=(s.frame/ANIMS[s.anim][0]+j*.053)%1.;c=p+np.array([0,3.1+rise*10,0])+side*np.sin(ph+j)*1.8;sz=1.9+2.8*rise
            ell(c,(sz,sz*1.24,sz),'ovl_smoke',.1,world_space=True,meta={'rise':rise})
    if 'ovl_sparks' in ovs:
        for j in np.flatnonzero((u>.19)&(u<.98))[::9]:
            p,n,side=surface(j,(hi(j,1)-.5)*1.6);a=p+n*.7
            for k in range(3):
                b=a+np.array([(hi(j,k+12+s.frame)-.5)*4.2,2+2*hi(j,k+3),(hi(j,k+6)-.5)*4.2]);cone(a,b,.42,.36,'ovl_sparks',.02);a=b
    m.update(pr=prim,owners=own,eyes=eye_info,effects=effects,spec=s,plan=plan,hscale=hscale,gape=gape)
    R.apply(m,s.attachments)
    if 'ovl_ink' in ovs:I.geometry(prim.copy(),own.copy(),q,r,arc,tan,bell,ph,plan['hide']=='ink',cone,ell,unit)
    m['part_owners'].extend(own[len(m['part_owners']):])
    return m

@lru_cache(maxsize=512)
def palette(aspect,key):
    if aspect in N.HIDES:
        _,b,belly,mark,horn,iris,pupil=N.HIDES[aspect]
        if key in ('body','belly','stripes','horns','fill'):
            col={'body':b,'belly':belly,'stripes':mark,'horns':horn,'fill':mark}[key]
            row,emit=P.glow_row(P.ramp(col,spread=.55),0)
        else:
            org=(iris,pupil,'#883c3c','#e8dfc9');row,emit=P.glow_row(P.ramp('#000000'),0,{8:org[0],9:org[1],10:org[2],11:org[3]})
            if key.startswith('eyes_'):row,emit=P.eye_row(row,emit,org,0,key[5:])
    else:row,emit=P.beast_rows('natural' if aspect=='neutral' else aspect)[key]
    rgb=np.array(row,np.uint8)[:,:3];em=np.array(emit,np.uint8)
    if aspect=='neutral' and key in ('body','belly'):
        a=F.SKIN if key=='body' else F.BELLY;rgb[1]=a[0];rgb[2:7]=a[1:];rgb[7]=a[5]
    return rgb,em

def slot(v):return np.where(v>=10,np.clip(np.rint(v-10),1,15),np.clip(np.floor(np.clip(v,0,.999)*5)+2,2,6)).astype(int)

def coords(m,p):
    q=m['q'];arc=m['arc'];v=np.diff(q,axis=0);rel=p[:,None,:]-q[None,:-1,:];t=np.clip(np.einsum('nsi,si->ns',rel,v)/(v*v).sum(1),0,1)
    d=rel-t[...,None]*v;ix=np.linalg.norm(d,axis=2).argmin(1);j=np.arange(len(p));tt=t[j,ix];rr=unit(d[j,ix]);B=unit(m['bell'][ix]*(1-tt[:,None])+m['bell'][ix+1]*tt[:,None]);T=unit(v[ix]);X=unit(np.cross(T,B))
    th=np.arctan2((rr*X).sum(1),-(rr*B).sum(1));a=arc[ix]+tt*np.diff(arc)[ix];rad=m['r'][ix]*(1-tt)+m['r'][ix+1]*tt
    return a/arc[-1],th,np.stack([a*.74,th*rad*.74,np.zeros_like(a)],1)

def paint(m,c,cache=None):
    s=m['spec'];plan=m['plan'];cov=c['cov'];pp=c['pp'];owner=np.array(m['owners'])[c['pid']];norm=c['normal'];light=c['light'];em=np.zeros(cov.shape,np.uint8)
    body=cov&np.isin(owner,('body','hood'));head=cov&np.isin(owner,('head','jaw'));eyes=cov&(owner=='eye');main=body|head
    if cache is None:cache={}
    if 'neutral' not in cache:cache['neutral']=np.array(F.paint(dict(m,owners=['body' if o=='hood' else o for o in m['owners']]),c))
    im=cache['neutral'].copy()
    wet='ovl_ink' in plan['overlays'] or plan['hide']=='ink'
    if wet or plan['fill']=='ink' or any(asp=='ink' for _,asp in plan['patterns'].values()) or any(x['material']=='ink' for x in m['donor_info'].values()):
        cam=F.S.Camera(F.W,F.H,F.PIVOT,yaw=FACINGS[s.facing],pitch=24,scale=F.SCALE,ss=2)
        ink_rgb=I.shade(cam.to_cam(norm),F.S.LIGHT)
    def assign(mask,asp,key,sl):
        if mask.any():
            pal,glow=palette(asp,key);im[mask,:3]=pal[sl];em[mask]=glow[sl]
    headloc=(pp-m['head_root'])@m['head_frame']/m['head_scale']/m['hscale'];xx,yy,zz=np.moveaxis(headloc,-1,0)
    for mask,flat in [(body,True),(head,False)]:
        if not mask.any():continue
        li=light[mask];n=norm[mask]
        if flat:
            if 'bodycoords' not in cache:cache['bodycoords']=coords(m,pp[mask])
            ar,th,uv=cache['bodycoords'];belly=np.abs(th)>1.72
        else:uv=headloc[mask]*m['head_scale']*.85;belly=(yy[mask]<-1.75)|(owner[mask]=='jaw')
        base_slot=slot(li);surf=plan['surface'];crack=np.zeros(len(li))
        if surf:
            a,crack=L.SURF_FN[surf](uv,flat,n,li);base_slot=slot(np.where(crack>.5,li*.55,a))
        if s.head=='cobra' and not flat and plan['hide']=='neutral' and not surf:
            # Remove the inherited blunt head pigment seam; use the revised
            # cobra's local lip and nostril placement below. Keep true outlines.
            tone=np.clip(np.floor(np.clip(li,0,.999)*5).astype(int)+1,1,5)
            im[mask,:3]=np.where(belly[:,None],F.BELLY[tone],F.SKIN[tone])
            im[mask&(c['border']|c['crease']),:3]=F.SKIN[0]
        if plan['hide']!='neutral' or surf:
            bpal,bgl=palette(plan['hide'],'body');vpal,vgl=palette(plan['hide'],'belly');im[mask,:3]=np.where(belly[:,None],vpal[base_slot],bpal[base_slot]);em[mask]=np.where(belly,vgl[base_slot],bgl[base_slot])
        if plan['hide'] in N.HIDES:
            im[mask,:3]=N.body(plan['hide'],ar,th,uv,li) if flat else N.face(plan['hide'],headloc[mask],li,belly)
            if flat and s.head=='cobra' and plan['hide']=='snake_spectacled_cobra':
                # Spectacle marking is on dorsal (back) hood, in head-space.
                h=(owner[mask]=='hood')|(ar>.90);local=((pp[mask]-m['head_root'])@m['head_frame'])/np.array([.90,.95,.99]);xc,yc,zc=local.T
                rear=(n@m['head_frame'][:,2])<-.30
                cy=-13.;d=np.sqrt(((np.abs(xc)-6.5)/5.0)**2+((yc-cy)/5.0)**2)
                rim=h&rear&(d<1.05);inside=h&rear&(d<.67);bridge=h&rear&(np.abs(xc)<3.2)&(np.abs(yc-cy)<1.5)
                raw=im[mask,:3];raw[rim|bridge]=N.shade(np.tile(N.rgb('#e7d3a0'),(int((rim|bridge).sum()),1)),li[rim|bridge]);raw[inside]=N.shade(np.tile(N.rgb('#302b22'),(int(inside.sum()),1)),li[inside]);im[mask,:3]=raw
        if plan['hide']=='ink':
            im[mask,:3]=ink_rgb[mask];em[mask]=0
        if flat:
            for category,(p,asp) in plan['patterns'].items():
                keep,dark=L.PATTERNS[p](ar,th);pal,glow=palette(asp,'belly' if category=='belly' else 'stripes');ps=slot(np.where(dark,li*.67,li));raw=im[mask,:3];raw[keep]=pal[ps[keep]] if asp!='ink' else (ink_rgb[mask][keep]*np.where(dark[keep],.87,1.)[:,None]).astype(np.uint8);im[mask,:3]=raw;ee=em[mask];ee[keep]=glow[ps[keep]];em[mask]=ee
        if surf:
            keep=crack>.5;ps=np.where(crack>.75,4,3);pal,glow=palette(plan['fill'],'fill');raw=im[mask,:3];raw[keep]=pal[ps[keep]] if plan['fill']!='ink' else ink_rgb[mask][keep];im[mask,:3]=raw;ee=em[mask];ee[keep]=glow[ps[keep]];em[mask]=ee
        if wet and plan['hide']!='ink':
            angle=th if flat else np.arctan2(xx[mask],yy[mask]);along=ar*m['arc'][-1] if flat else uv[:,2];qy=uv[:,1] if flat else yy[mask]
            keep=I.rivulets(angle,along,qy);raw=im[mask,:3];raw[keep]=ink_rgb[mask][keep];im[mask,:3]=raw
        for ov,asp in plan['overlays'].items():
            if ov not in L.OVL_FN or (not flat and ov not in LEGACY['head_looks']):continue
            value=L.OVL_FN[ov](uv,flat,n,li);keep=value>=0;ps=slot(value)
            key='eyes_'+s.eye_style if ov.startswith('ovl_eyes') else 'stripes' if ov=='ovl_veins' else 'body'
            pal,glow=palette(asp,key);raw=im[mask,:3];raw[keep]=pal[ps[keep]];im[mask,:3]=raw;ee=em[mask];ee[keep]=glow[ps[keep]];em[mask]=ee
    if s.head!='blunt' or plan['hide']!='neutral':
        seam=head&(zz>-.8)&(np.abs(yy-(-1.10-.04*(zz-3)))<.42)&((np.abs(xx)>2.1)|(zz>8.3))
        nostril=head&(zz>9.1)&(yy>.6)&(yy<1.45)&(np.abs(xx)>2)&(np.abs(xx)<3)
        if s.head=='cobra':
            # The lip follows the flatter maxilla; nostrils are small lateral
            # depressions in the surface pigment, not floating geometry.
            seam=head&(owner=='head')&(zz>-.40)&(np.abs(yy-(-1.40-.025*(zz-3)))<.28)&((np.abs(xx)>2.1)|(zz>8.3))
            nostril=head&((((np.abs(xx)-2.38)/.57)**2+((yy-.27)/.43)**2+((zz-9.83)/1.10)**2)<1.)
        assign(seam|nostril,plan['hide'],'body',1)
        if plan['hide']=='ink':im[seam|nostril,:3]=I.WET[1]
    if not (s.head=='blunt' and s.eye_count=='eyes_2' and s.eye_style=='slit' and plan['hide']=='neutral'):
        for pid,(center,rad,loc) in m['eyes'].items():
            mask=eyes&(c['pid']==pid)
            if not mask.any():continue
            rel=(pp[mask]-center)@m['head_frame']/rad
            if s.eye_style in U.NEW:
                rgb,glow=U.paint(s.eye_style,rel,loc,2*np.pi*s.frame/ANIMS[s.anim][0]);im[mask,:3]=rgb;em[mask]=glow;continue
            sg=np.sign(loc[0]);gaze=unit([sg*.78 if sg else 0.,.24 if sg else .78,.65]);side=unit(np.cross([0,1,0],gaze));d=np.linalg.norm(rel-gaze,axis=1);ss=np.full(len(rel),8,int)
            ss[(np.floor(rel[:,0]*5)+np.floor(rel[:,1]*5)+np.floor(rel[:,2]*5))%2==0]=13;ss[d<.65]=12;ss[(np.abs(rel@side)<.23)&(d<1.05)]=9;sh=unit(gaze+np.array([0,.7,.12]));ss[np.linalg.norm(rel-sh,axis=1)<.24]=14;ss[(rel[:,1]>.72)&(sg!=0)]=3;assign(mask,plan['hide'],'eyes_'+s.eye_style,ss)
    for tag in sorted(set(m['owners'])-{'body','hood','head','jaw','eye'}):
        mask=cov&(owner==tag);sl=slot(light[mask]);asp=plan['overlays'].get(tag,plan['hide'])
        if tag.startswith('chimera_'):
            for pid,info in m['donor_info'].items():
                k=mask&(c['pid']==pid)
                if not k.any():continue
                mat=info['material'];sub=info['sub'];li=light[k];ss=slot(li)
                if sub=='eye' and info['eye'] is not None:
                    center,rad,B,sg=info['eye'];rel=(pp[k]-center)@B/rad
                    if s.eye_style in U.NEW:
                        col,glow=U.paint(s.eye_style,rel,np.array([sg,0,0]),2*np.pi*s.frame/ANIMS[s.anim][0]);im[k,:3]=col;em[k]=glow
                    else:
                        gaze=unit([.78*sg,.22,.65]);side=unit(np.cross([0,1,0],gaze));d=np.linalg.norm(rel-gaze,axis=1);ee=np.full(len(rel),8,int);ee[d<.65]=12;ee[(np.abs(rel@side)<.24)&(d<1.05)]=9;ee[np.linalg.norm(rel-unit(gaze+np.array([0,.7,.12])),axis=1)<.24]=14;assign(k,mat,'eyes_'+s.eye_style,ee)
                elif mat=='ink':im[k,:3]=ink_rgb[k];em[k]=0
                elif info['finish'] and mat=='neutral':
                    rgb=F.ramp(R.FINISH[info['finish']]);im[k,:3]=rgb[np.clip(ss-1,0,6)]
                else:
                    key='horns' if sub in ('beak','head_detail') or info['finish'] in ('horn','dark_horn','bone') else 'body'
                    surf=MATERIALS.get(mat,{}).get('surface','');loc=(pp[k]-info['origin'])@info['basis']
                    if surf:
                        val,cr=L.SURF_FN[surf](loc,False,norm[k],li);ss=slot(np.where(cr>.5,li*.5,val))
                    assign(k,mat,key,ss)
                    if mat in N.HIDES and sub=='skin':
                        im[k,:3]=N.face(mat,loc,li,np.zeros(len(li),bool))
                edge=k&(c['border']|c['crease'])
                if sub!='eye':
                    if mat=='ink':im[edge,:3]=I.WET[1]
                    else:assign(edge,mat,'body',1)
        elif tag in ('ovl_ink','ink_pools') or (tag in ('horn','horns','spines') and plan['hide']=='ink'):
            im[mask,:3]=ink_rgb[mask];em[mask]=0
            im[mask&(c['border']|c['crease']),:3]=I.WET[1]
        elif tag in ('horn','horns','spines'):assign(mask,plan['hide'],'horns',sl)
        elif tag=='fang':assign(mask,plan['hide'],'organics',11)
        elif tag in ('mouth_inside','tongue'):
            assign(mask,plan['hide'],'organics',10);im[mask,:3]=(im[mask,:3].astype(float)*(.48 if tag=='mouth_inside' else .92)).astype(np.uint8)
        elif tag=='flames':
            for pid,info in m['effects'].items():
                keep=mask&(c['pid']==pid)
                if keep.any():
                    height=np.clip(((pp[keep]-info['base'])@info['up'])/info['h'],0,1);assign(keep,asp,'body',np.digitize(height,[.16,.36,.58,.8])+2)
        elif tag=='ovl_sparks':assign(mask,asp,'belly',np.full(mask.sum(),6))
        elif tag=='ovl_smoke':
            assign(mask,asp,'body',sl)
            for pid,info in m['effects'].items():
                keep=mask&(c['pid']==pid)
                if keep.any():im[keep,3]=np.where(L.h3(np.floor(pp[keep]))>.15,int(np.clip((1-info['rise'])*135+40,35,170)),0)
        else:assign(mask,asp,'body',sl)
    if plan['hide']!='neutral':
        # Transfer the approved scale/plate and muscle contact shading to colored
        # smooth hides. Surface-specific materials retain their own texture.
        if not plan['surface'] and plan['hide']!='ink' and body.any():
            ar,th,uv=cache['bodycoords'];belly=np.abs(th)>1.72
            bt=np.clip(np.floor(light[body]*5).astype(int)+1,1,5)
            nominal=np.where(belly[:,None],F.BELLY[bt],F.SKIN[bt]).astype(float)
            shade=np.clip(cache['neutral'][body,:3].mean(1)/np.maximum(1.,nominal.mean(1)),.62,1.15)
            rgb=im[body,:3].astype(float)*shade[:,None]
            im[body,:3]=np.clip(rgb,0,255).astype(np.uint8)
        assign(main&(c['border']|c['crease']),plan['hide'],'body',1)
        if plan['hide']=='ink':im[main&(c['border']|c['crease']),:3]=I.WET[1]
    if plan['ghost']:im[cov,3]=(im[cov,3].astype(float)*.62).astype(np.uint8)
    im[~cov]=0;em[im[...,3]==0]=0
    return Image.fromarray(im,'RGBA'),Image.fromarray(em,'L')

def geometry_key(s):
    p=material_plan(s)
    return (s.head,s.eye_style in U.NEW,s.horn,s.spines,s.mouth,s.anim,s.frame,s.facing,tuple(sorted(set(p['overlays'])&SOLID)), p['hide']=='ink',s.attachments)

def capture(s,plan_override=None):
    # Same world scale and exact camera; shared canvas has room for extended movement.
    m=build(s,plan_override);F.W,F.H=CANVAS;F.PIVOT=PIVOT
    c=F.capture(m,FACINGS[s.facing]);return m,c

def render(s,path=None,plan_override=None):
    m,c=capture(s,plan_override);im,em=paint(m,c)
    if path:
        path=Path(path);path.parent.mkdir(parents=True,exist_ok=True);im.save(path);em.save(path.with_name(path.stem+'_emission.png'))
        cam=F.S.Camera(*CANVAS,PIVOT,yaw=FACINGS[s.facing],pitch=24,scale=1.4,ss=2);norm=cam.to_cam(c['normal']);rgb=np.clip((norm*.5+.5)*255,0,255).astype(np.uint8);Image.fromarray(np.dstack([rgb,np.asarray(im)[...,3]])).save(path.with_name(path.stem+'_normal.png'))
        path.with_suffix('.json').write_text(json.dumps({'spec':dataclasses.asdict(s),'plan':m['plan'],'arc_length':float(m['arc'][-1]),'camera':{'canvas':CANVAS,'pivot':PIVOT,'yaw':FACINGS[s.facing],'pitch':24,'scale':1.4},'bounds':im.getbbox(),'sockets':{k:v.json() for k,v in m['rig'].items()}},indent=2))
    return im,em,m,c

def cli():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--head',choices=HEADS,default='blunt');p.add_argument('--eyes',choices=STYLES,default='slit');p.add_argument('--horn',choices=['none','horn','horns'],default='none');p.add_argument('--spines',action='store_true');p.add_argument('--no-mouth',action='store_true');p.add_argument('--material',choices=ASPECTS,default='neutral');p.add_argument('--mark',action='append',default=[],choices=ASPECTS[1:]);p.add_argument('--pattern',action='append',default=[],choices=ALL_PATTERNS);p.add_argument('--anim',choices=ANIMS,default='idle');p.add_argument('--frame',type=int,default=0);p.add_argument('--facing',choices=FACINGS,default='battle');p.add_argument('--all-frames',action='store_true');p.add_argument('--game-look',type=Path);p.add_argument('--out',type=Path,default=ROOT/'catalog_out');a=p.parse_args()
    for i in (range(ANIMS[a.anim][0]) if a.all_frames else [a.frame]):
        s=Spec(a.head,'eyes_2',a.eyes,a.horn,a.spines,not a.no_mouth,a.material,tuple(a.mark),tuple(a.pattern),a.anim,i,a.facing);plan=None
        if a.game_look:s,plan=from_game_look(json.loads(a.game_look.read_text()),a.anim,i,a.facing)
        render(s,a.out/f'{a.anim}_{a.facing}_{i:02d}.png',plan)
if __name__=='__main__':cli()
