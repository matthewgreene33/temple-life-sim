"""Model-space Mantis material gallery, art-only.
Uses the same posed SDF geometry, camera and raymarcher as beast_mantis.
Surface effects are evaluated on actual ray intersections before downsampling.
Solid overlays are independently raymarched and depth composited.
Run beside the repo beast_mantis.py and sdf3d.py; does not alter game assets.
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from beast_mantis import model, pose, arm_angles, v, W, H, PIVOT, SCALE
from sdf3d import Camera, E, C, rot_x, rot_y, march, normals, layer_sdf, LIGHT
from pathlib import Path

BG=(48,57,61)
def pal(*hexes):
    return np.array([(0,0,0)]+[tuple(bytes.fromhex(s)) for s in hexes],dtype=np.uint8)
P={
 'natural':pal('242a12','3d4521','57672a','738438','929f4c','b4bc69','e1e6a0'),
 'stone':pal('2d2827','514b48','716b63','91897d','afa79a','cec5b1','e8e1d3'),
 'jade':pal('102f2c','174c40','26745b','39936b','65b98b','9bdfb5','d8f7d9'),
 'bone':pal('45352b','786044','a48b64','c6ae86','e1c99e','f1e4c3','fff6de'),
 'gold':pal('49331c','89601e','bb872b','e6b448','f4d16c','ffe69e','fff4cd'),
 'silver':pal('28333d','4c6475','7c94a4','a9bdc8','cad8e0','e9f3f4','fffefe'),
 'bronze':pal('422a27','71412c','a45e35','c38348','e6a866','f6cb8e','ffe7b9'),
 'ruby':pal('381425','64152e','921c3e','bd2a4d','e94a67','f8778d','ffbdc6'),
 'sapphire':pal('182b57','234a87','2d66ad','488bd6','73b6f0','abdafa','d8f4ff'),
 'amethyst':pal('322141','50366c','764e9b','9868c5','ba87e0','d9b7ef','f4dfff'),
 'ice':pal('2b496b','4d7da1','71afce','9ed4e9','c1eff6','e5fcff','ffffff'),
 'fire':pal('481b25','80252a','bd3824','e75a23','ff8f2e','ffc64f','fff29b'),
 'thunder':pal('352853','59478f','7e71c2','a5a6ed','cfceff','e6e7ff','fff8bc'),
 'thicket':pal('302b1f','51452c','796039','9b7a4b','bd9962','d9b780','e8d6a2'),
 'mist':pal('384951','637e87','8fa8ac','b1c5c6','cde2df','e5f3ef','f6fff9'),
 'plague':pal('333023','55552b','77783a','96963f','bab650','d9d278','e9e3b4'),
 'ink':pal('12111f','201d34','302b48','443b62','5c527b','8076a0','c2b4d4'),
 'void':pal('2d1c36','503452','704868','93637e','b084a5','c89fbe','e7cee1'),
 'eye':pal('432b16','74511c','a67722','d0a530','efcc4b','ffe67d','fff3ad'),
 'moss':pal('233921','365425','4a7132','699344','8ab453','b1d575','d9e7ab'),
 'rot':pal('42282a','6b393c','a44d4c','cd7662','e89a77','f7c59b','ffe0bc'),
 'smoke':pal('33313f','4b4756','6d6877','948b9b','b4aabb','d6cbd4','f0e8f3'),
 'darkness':pal('161323','241b39','392a52','4b3b6a','66517d','957ba0','c2a9c9'),
}
def norm(a): return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-8)
def hash3(x):
    return np.mod(np.sin(x@np.array([12.9898,78.233,37.719]))*43758.5453,1)
def vor(x,scale):
    q=x/scale; cell=np.floor(q); f1=np.full(len(q),1e9); f2=f1.copy(); val=np.zeros(len(q))
    for i in (-1,0,1):
      for j in (-1,0,1):
       for k in (-1,0,1):
        z=cell+[i,j,k]; seed=z+np.stack([hash3(z+4),hash3(z+19),hash3(z+41)],-1)*.75+.125
        d=np.sum((q-seed)**2,axis=1); hit=d<f1
        f2=np.where(hit,f1,np.minimum(f2,d));f1=np.minimum(f1,d);val=np.where(hit,hash3(z+9),val)
    return (np.sqrt(f2)-np.sqrt(f1))*scale,val

def frame_local(pr,pts):
    if pr.kind=='ellipsoid':
        c,r=pr.args; q=pts-c
        if pr.xform is not None:q=q@pr.xform
        return q,np.arctan2(q[:,0],q[:,1]),q[:,2]
    a,b,ra,rb=pr.args; axis=norm(b-a); ref=v(0,1,0) if abs(axis[1])<.85 else v(0,0,1)
    u=norm(np.cross(ref,axis)); w=np.cross(axis,u); rel=pts-a
    q=np.stack([rel@u,rel@w,rel@axis],-1)
    return q,np.arctan2(q[:,0],q[:,1]),q[:,2]

def capture(prims,yaw):
    cam0=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=2)
    bounds=[]
    for pr in prims:
        if pr.kind=='ellipsoid': ps=[(pr.args[0],max(pr.args[1]))]
        else:
            a,b,ra,rb=pr.args;ps=[(a,ra),(b,rb)]
        for point,r in ps:
            xy=cam0.to_cam(point)[:2]*[SCALE,-SCALE]+PIVOT
            pad=SCALE*r+3;bounds.extend([xy-pad,xy+pad])
    x,y=np.floor(np.min(bounds,axis=0)).astype(int);x2,y2=np.ceil(np.max(bounds,axis=0)).astype(int)
    cam=Camera(x2-x,y2-y,(PIVOT[0]-x,PIVOT[1]-y),yaw=yaw,pitch=24,scale=SCALE,ss=2)
    org,dirn=cam.rays(); hit,t=march(prims,org,dirn); hp=org[hit]+dirn[hit]*t[hit,None]
    n=normals(prims,hp); nc=cam.to_cam(n)
    li=np.clip(.52+.62*(nc@LIGHT),0,1)-.14*np.maximum(0,-nc[:,1])+.06*np.maximum(0,nc[:,2]-.7)
    _,ids=layer_sdf(prims,hp,want_ids=True)
    q=np.zeros_like(hp);th=np.zeros(len(hp));along=np.zeros(len(hp))
    for j,pr in enumerate(prims):
        m=ids==j
        if m.any():q[m],th[m],along[m]=frame_local(pr,hp[m])
    # deterministic surface-space coordinates, cell noise computed once
    edge,cell=vor(q,5.7);edge2,cell2=vor(q+13,3.5)
    grain=hash3(np.floor(q*1.7))
    shape=(cam.h,cam.w,4)
    hit4=hit.reshape(shape);cnt=hit4.sum(-1);cov=cnt>=3;safe=np.maximum(cnt,1)
    dp=np.where(hit4,t.reshape(shape),0).sum(-1)/safe;dp=np.where(cov,dp,np.inf)
    pad=np.pad(cov,1);border=~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
    dpad=np.pad(np.where(cov,dp,1e9),1,constant_values=1e9);crease=np.zeros_like(cov)
    for sl in [(slice(0,-2),slice(1,-1)),(slice(2,None),slice(1,-1)),(slice(1,-1),slice(0,-2)),(slice(1,-1),slice(2,None))]:
        crease|=(dpad[sl]-dp)>3
    return dict(x=x,y=y,shape=shape,hit=hit,cov=cov,dp=dp,outline=border|crease,li=li,hp=hp,n=n,nc=nc,q=q,th=th,along=along,edge=edge,cell=cell,edge2=edge2,cell2=cell2,grain=grain,ids=ids)

def shade(c,mat,overlay='',pattern=''):
    li=c['li'].copy();q=c['q'];n=c['n'];e=c['edge'];e2=c['edge2'];h=c['cell'];g=c['grain'];u=c['along'];theta=c['th'];hp=c['hp']
    fill=None;kind=mat
    if mat=='stone':
        li=li*(.84+.20*h);crack=e<.24
        li=np.where(crack,li*.43,li)
    elif mat=='jade':
        cloud=np.sin(q[:,0]*.42+np.sin(q[:,2]*.49))*np.cos(q[:,1]*.36)
        li=np.clip(li*.82+.10+.11*cloud,0,1)
    elif mat in ('gold','silver','bronze'):
        li=np.clip((li-.53)*1.52+.53,0,1)
        li=np.where((li>.74)&(g>.54),1.02,li)
    elif mat in ('ruby','sapphire','amethyst'):
        li=np.clip(li*.69+.26*h+.07,0,.99)
        li=np.where((e2<.18)&(li>.60),np.minimum(1.0,li+.17),li)
    elif mat=='bone':
        li=li*(.87+.11*np.sin(q[:,2]*.73))
        li=np.where((g>.97)&(li>.5),li*.8,li)
    elif mat=='ice':
        li=np.clip(li*.65+.30*h+.10,0,1)
        li=np.where((e2<.22)&(li>.48),1.04,li)
    elif mat=='fire':
        li=np.clip(li*.63+.29*h+.04,0,1)
        li=np.where(e<.32,1.04,li)
    elif mat=='thunder':
        li=np.clip(li*.70+.20,0,1)
        li=np.where((e<.22)&(np.sin(u*.48+theta)>-.1),1.05,li)
    elif mat=='thicket':
        bark=np.abs(np.sin(theta*5+np.sin(u*.35)*.65))
        li=np.where(bark<.24,li*.53,li*(.87+.17*h))
    elif mat=='mist':
        li=np.clip(.24+li*.67+.08*np.sin(q[:,2]*.56),0,1)
    elif mat=='plague':
        li=li*(.79+.24*h)
        li=np.where((h>.67)&(e>.65),li*.53,li)
    elif mat in ('ink','darkness'):
        li=np.clip((li-.50)*1.42+.42,0,1)
        li=np.where((li>.8)&(g>.36),1.01,li)
    elif mat=='void':
        li=li*.91
    idx=np.clip(np.floor(li*5).astype(int)+2,2,6)
    idx=np.where(li>1,7,idx)
    rgb=P[kind][idx].copy()
    if pattern:
        if pattern=='bands': sel=np.sin(u*.72+np.sin(theta)*.2)>.48
        elif pattern=='spots':sel=(e>.8)&(h>.59)
        elif pattern=='dorsal':sel=np.abs(theta)<.48
        elif pattern=='veins':sel=(e2<.16)&(np.sin(u*.48)>-.2)
        elif pattern=='inlay':sel=(e<.17)&(np.sin(u*.41+theta)>-.15)
        else:sel=np.zeros(len(li),bool)
        if pattern in ('bands','spots','dorsal'):rgb[sel]=P['ink'][np.clip(idx[sel]-1,2,6)]
        else:rgb[sel]=P['gold' if pattern=='inlay' else 'plague'][np.clip(idx[sel],3,6)]
    if overlay=='frost':
        sel=(n[:,1]>.46)&(h>.27)&(g>.13)
        rgb[sel]=P['ice'][np.clip(idx[sel],3,6)]
        if mat=='stone':
            sel=e<.22;rgb[sel]=P['ice'][np.clip(idx[sel]+1,3,6)]
    if overlay=='fire' and mat=='stone':
        sel=(e<.19)&(h>.23);rgb[sel]=P['fire'][np.where(g[sel]>.65,6,5)]
    if overlay=='thicket':
        sel=(n[:,1]>.28)&(h>.55)&(e>.27)
        rgb[sel]=P['moss'][np.clip(idx[sel],2,6)]
    if overlay=='plague':
        sel=(h>.72)&(e>.35)&(np.sin(u*.24)>-.40)
        rgb[sel]=P['rot'][np.clip(idx[sel]-1,2,5)]
    if overlay=='ink':
        sel=(np.sin(theta*3+np.sin(u*.26))>.76)&(h>.38)
        rgb[sel]=P['ink'][np.clip(idx[sel],2,6)]
    if overlay=='gilt':
        sel=(e<.18)&(h>.30)
        rgb[sel]=P['gold'][np.clip(idx[sel],3,6)]
    if overlay=='thunder' and mat=='stone':
        sel=(e<.16)&(h>.53);rgb[sel]=P['thunder'][6]
    return rgb,P[kind][1]

def layer_image(c,mat,overlay='',pattern=''):
    colors,outline=shade(c,mat,overlay,pattern)
    # Pick most representative ray sample's color, not a resampled sprite.
    h=c['hit'];shape=c['shape'];raw=np.zeros((len(h),3),np.float32);raw[h]=colors
    raw=raw.reshape(*shape,3);h4=h.reshape(shape);cnt=h4.sum(-1);avg=raw.sum(-2)/np.maximum(cnt[...,None],1)
    diff=((raw-avg[...,None,:])**2).sum(-1);diff=np.where(h4,diff,np.inf)
    ix=diff.argmin(-1);rgb=np.take_along_axis(raw,ix[...,None,None],axis=2)[:,:,0,:].astype(np.uint8)
    rgb[c['outline']&c['cov']]=outline
    return rgb,c['dp']

def anchors(parts,anim,frame):
    shift,pitch,yaw,_=pose(anim,frame)
    turn=rot_y(yaw)@rot_x(pitch);tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
    out=[]
    for i in (1,3,5):
        c,r=parts['body'][i].args
        out.append((c+tail@v(0,r[1]*.83,0),tail@v(0,1,0),float(r[0])))
    a,b,ra,rb=parts['body'][7].args
    out.append((a+(b-a)*.83+turn@v(0,0,3),turn@v(0,.3,1),3.5))
    for s in (-1,1):
        arm=parts['arm_left' if s>0 else 'arm_right'];a,b,ra,rb=arm[2].args
        _,ba,sweep,_,_=arm_angles(anim,frame,s);fore=turn@rot_y(s*sweep)@rot_x(ba)
        out.append((b+fore@v(s*.8,0,0),fore@v(s*.4,.85,0),2.8))
    return out

def effects(parts,anim,frame,typ):
    """A handful of model-space primitives; material palettes separate."""
    a=anchors(parts,anim,frame); groups=[]
    def add(name,prims,mat,alpha=1.):
        if prims:groups.append((name,prims,mat,alpha))
    if typ=='fire':
        outer=[];inner=[]
        for i,(p,n,r) in enumerate([a[1],a[3],a[4],a[5]]):
            h=(7,6,8,7)[i];sign=(-1,1,1,-1)[i]
            mid=p+v(sign*.9,h*.47,0);tip=p+v(sign*2.5,h,.8)
            outer.extend([C('flame',p,mid,2.1,1.45),C('flame',mid,tip,1.45,.12)])
            # Separate hot core geometry on the raised front portion.
            inner.append(C('hot',p+v(0,.1,0),p+v(sign*.6,h*.48,0),1.05,.12))
        add('flame',outer,'fire');add('hot',inner,'gold')
    elif typ=='frost':
        ps=[]
        for i,(p,n,r) in enumerate([a[0],a[2],a[4],a[5]]):
            root=p+n*.1
            ps.append(C('ice',root,root+v(0,-4.8 if i<2 else -6,0),1.35,.06))
        add('ice',ps,'ice')
    elif typ=='thunder':
        ps=[]
        for i,(p,n,r) in enumerate([a[1],a[3],a[4],a[5]]):
            s=(-1,1,-1,1)[i];path=[p,p+v(s*2.4,3.2,0),p+v(-s*.1,4.7,1.1),p+v(s*3.8,7.5,1.4)]
            for x,y in zip(path,path[1:]):ps.append(C('arc',x,y,.53,.47))
        add('arc',ps,'thunder')
    elif typ=='thicket':
        ps=[];sprout=[]
        for i,(p,n,r) in enumerate(a[:3]+a[4:]):
            for j in (-1,0,1):
                ps.append(E('moss',p+v(j*1.3,.4,np.sin(j+i)*.8),(1.9,1.2,1.7)))
            if i in (0,2):
                stem=p+v(0,2.3,0);sprout.append(C('leaf',p,stem,.6,.35))
                for s in (-1,1):sprout.append(E('leaf',stem+v(s*1.2,.6,0),(1.6,.55,.75),xform=rot_y(s*30),center=stem+v(s*1.2,.6,0)))
        add('moss',ps,'moss');add('leaf',sprout,'jade')
    elif typ=='plague':
        ps=[]
        for i in (0,2,3,4,5):
            p,n,r=a[i];ps.append(E('boil',p+n*.6,(1.65,1.45,1.65)));ps.append(E('boil',p+v(1.6,-.3,1.1),(1.1,.95,1.05)))
        add('boil',ps,'rot')
    elif typ in ('mist','darkness','ink'):
        ps=[]
        for i,(p,n,r) in enumerate(a[:3]):
            center=p+v(0,3.4+i*.4,-.5)
            ps.extend([E('vapor',center,(3.9,1.6,2.6)),E('vapor',center+v(1.8,2,0),(2.4,1.6,2.0))])
        add('vapor',ps,'mist' if typ=='mist' else 'smoke' if typ=='ink' else 'darkness',.42 if typ=='mist' else .60)
    elif typ=='stone':
        ps=[]
        for p,n,r in a[:3]+a[4:]:
            ps.append(E('rock',p+n*.4,(2.5,2.1,2.9),xform=rot_y(24),center=p+n*.4))
        add('rock',ps,'stone')
    elif typ=='bone':
        # Raised exterior ribs curl around the abdominal ellipsoids, with visible gaps.
        ps=[];shift,pitch,yaw,_=pose(anim,frame);tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
        for i in (1,3,5):
            c,r=parts['body'][i].args
            path=[c+tail@v(np.sin(t)*r[0]*1.02,np.cos(t)*r[1]*1.05,0) for t in np.linspace(-1.95,1.95,7)]
            for x,y in zip(path,path[1:]):ps.append(C('ribs',x,y,.63,.63))
        add('ribs',ps,'bone')
    elif typ=='thousand':
        from mantis_compound_refine import eye_geometry
        # The view-dependent pseudopupil is evaluated separately below.
        pass
    return groups

def compose(base,extras,mat,overlay='',pattern='',eye_style=False):
    rgb=np.full((H,W,3),BG,dtype=np.uint8);best=np.full((H,W),np.inf)
    def put(c,m,ov='',pat='',alpha=1):
        tile,dp=layer_image(c,m,ov,pat)
        y,x=c['y'],c['x'];hh,ww=dp.shape
        b=best[y:y+hh,x:x+ww];out=rgb[y:y+hh,x:x+ww];visible=c['cov']&(dp<b)
        if alpha==1:
            out[visible]=tile[visible];b[visible]=dp[visible]
        else:
            out[visible]=np.round(out[visible]*(1-alpha)+tile[visible]*alpha).astype(np.uint8)
    for name,c in base.items():
        put(c,'eye' if name=='eyes' else mat,'' if name=='eyes' else overlay,'' if name=='eyes' else pattern)
    for c,m,alpha in extras:put(c,m,alpha=alpha)
    return rgb

def gallery(rows,title,subtitle,path):
    # Two comparison angles, native 3x nearest-neighbour scale.
    masks=np.stack([np.any(x!=BG,axis=2) for _,_,ims in rows for x in ims]);yy,xx=np.nonzero(masks.any(0))
    x0,x1=max(0,xx.min()-3),min(W,xx.max()+4);y0,y1=max(0,yy.min()-3),min(H,yy.max()+4)
    tw,th=(x1-x0)*3,(y1-y0)*3;cw=2*tw+32;ch=th+66
    cols=2;nrow=(len(rows)+cols-1)//cols
    im=Image.new('RGB',(cols*cw+22,78+nrow*ch+10),(31,38,41));d=ImageDraw.Draw(im)
    font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
    def text(x,y,s,z=16,b=False,color=(242,240,223)):
        d.text((x,y),s,font=ImageFont.truetype(bold if b else font,z),fill=color)
    text(13,10,title,27,True);text(13,45,subtitle,17,color=(180,192,193))
    for i,(name,desc,ims) in enumerate(rows):
        x=10+(i%cols)*cw;y=75+(i//cols)*ch
        d.rounded_rectangle((x,y,x+cw-8,y+ch-7),8,fill=BG)
        text(x+9,y+7,name,20,True);text(x+9,y+32,desc,14,color=(180,192,193))
        for j,tile in enumerate(ims):
            a=Image.fromarray(tile[y0:y1,x0:x1]).resize((tw,th),Image.Resampling.NEAREST)
            im.paste(a,(x+8+j*(tw+8),y+54))
    im.save(path)

P['arc_glow']=pal('b3b8ff','676ee3','8489fb','a7a6ff','d0ceff','f3f0ff','ffffff')
P['flame_glow']=pal('a62f1c','a42c19','de411d','ff6924','ffae36','ffe35a','fff7b5')
P['mist_vapor']=pal('a3b9bd','8eacb2','a4bfc1','b9d0d0','d2e4e0','e8f5ef','ffffff')
P['shadow_vapor']=pal('3b294c','33263f','4d365f','634b75','82698e','b69fbd','e1cfe5')
def effects_refined(parts,anim,frame,typ):
    a=anchors(parts,anim,frame)
    out=[]
    if typ=='fire':
        for i,(p,n,r) in enumerate([a[1],a[3],a[4],a[5]]):
            s=(-1,1,1,-1)[i];h=(10,7,11,9)[i]
            # Thick root, tapered curved tongue and smaller side tongue.
            mid=p+v(s*.7,h*.40,.1);tip=p+v(s*2.5,h,.7)
            ps=[C('flame',p+v(0,-.6,0),mid,2.35,1.85),C('flame',mid,tip,1.85,.16),
                C('flame',p+v(s*.9,1.1,0),p+v(s*3.4,h*.55,.4),1.1,.1)]
            out.append(('flame',ps,'flame_glow',1.))
            out.append(('hot',[C('hot',p+v(0,.2,0),p+v(s*.65,h*.55,.15),1.2,.09)],'gold',1.))
        return out
    if typ=='thunder':
        ps=[]
        for i,(p,n,r) in enumerate([a[1],a[3],a[4],a[5]]):
            s=(-1,1,-1,1)[i]
            path=[p,p+v(s*3.2,3.8,.4),p+v(s*.25,5.2,.9),p+v(s*4.8,9,1.3)]
            for x,y in zip(path,path[1:]):ps.append(C('arc',x,y,.82,.72))
        return [('arc',ps,'arc_glow',1.)]
    if typ=='frost':
        ps=[]
        shift,pitch,yaw,_=pose(anim,frame);tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
        turn=rot_y(yaw)@rot_x(pitch)
        # Anchor along the lower sides of the actual abdomen and forearm,
        # so the icicles have room to extend into air rather than into the body.
        for s in (-1,1):
            for i in (2,4):
                c,r=parts['body'][i].args
                root=c+tail@v(s*r[0]*.86,-r[1]*.38,0)
                ps.append(C('ice',root,root+v(0,-(5 if i==2 else 3.8),0),1.05,.08))
            arm=parts['arm_left' if s>0 else 'arm_right'];a0,b0,ra,rb=arm[2].args
            root=a0+(b0-a0)*.35+turn@v(s*2.1,-.5,0)
            ps.append(C('ice',root,root+v(0,-4.7,0),1.05,.08))
        return [('ice',ps,'ice',1.)]
    if typ in ('mist','darkness','ink'):
        ps=[]
        for i,(p,n,r) in enumerate([a[0],a[2],a[3],a[4],a[5]]):
            # Broader, offset puffs rather than a thin row lost behind the body.
            p=p+v((-1)**i*1.8,3.2,0)
            ps.extend([E('vapor',p,(3.8,2.0,2.6)),
                       E('vapor',p+v((-1)**i*2.6,2.3,0),(2.8,1.65,2.2))])
        return [('vapor',ps,'mist_vapor' if typ=='mist' else 'shadow_vapor' if typ=='darkness' else 'smoke',.42 if typ=='mist' else .62)]
    if typ=='bone':
        ps=[];shift,pitch,yaw,_=pose(anim,frame);tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
        for i in (1,2,3,4,5):
            c,r=parts['body'][i].args
            path=[c+tail@v(np.sin(t)*r[0]*1.075,np.cos(t)*r[1]*1.09,0) for t in np.linspace(-2.25,2.25,9)]
            for x,y in zip(path,path[1:]):ps.append(C('ribs',x,y,.92,.92))
        c1,r1=parts['body'][1].args;c2,r2=parts['body'][5].args
        ps.append(C('ribs',c1+tail@v(0,r1[1],0),c2+tail@v(0,r2[1],0),1.2,.8))
        return [('ribs',ps,'bone',1.)]
    return effects(parts,anim,frame,typ)

P['ghost']=pal('3a5965','658a98','8db3bc','afcbd0','cce5e6','e9f8f5','ffffff')
P['vampire']=pal('2e1925','48212d','6c2839','963747','be5361','e68788','ffd1bd')
# Wrap the surface shader for the blood-vein aspect.
_shade_base=shade
def shade(c,mat,overlay='',pattern=''):
    rgb,outline=_shade_base(c,mat,'' if overlay=='vampire' else overlay,pattern)
    if mat=='vampire' or overlay=='vampire':
        li=c['li'];q=c['q'];u=c['along'];theta=c['th'];h=c['cell'];e=c['edge']
        vein=(np.abs(np.sin(theta*3+np.sin(u*.58)*1.2))<.22)&(h>.28)
        branch=(c['edge2']<.18)&(h>.58)&(np.sin(u*.62+theta)>.30)
        mask=vein|branch
        idx=np.clip(np.floor(li*4).astype(int)+2,2,5)
        rgb[mask]=P['vampire'][idx[mask]]
    return rgb,outline

def skeleton_parts(parts,anim,frame):
    # Actual hollow abdomen: replace the solid abdominal ellipsoids with
    # a central articulated spine and open, spaced curved ribs.
    result=dict(parts)
    abdomen=parts['body'][:7]
    shift,pitch,yaw,_=pose(anim,frame);tail=rot_y(-yaw*.45)@rot_x(pitch*.36)
    b=[]
    for i in range(6):
        c,r=abdomen[i].args;c2,r2=abdomen[i+1].args
        b.append(C('body',c,c2,1.6 if i<4 else 1.25,1.5 if i<4 else .9))
        b.append(E('body',c,(2.1,1.9,1.35),xform=tail,center=c))
    for i in (0,1,2,3,4,5):
        c,r=abdomen[i].args
        # Leave an actual ventral gap, not a painted dark stripe.
        for s in (-1,1):
            path=[c+tail@v(s*np.sin(t)*r[0],np.cos(t)*r[1],.55*np.sin(t)) for t in np.linspace(0,2.52,10)]
            for a,z in zip(path,path[1:]):b.append(C('body',a,z,.78,.78))
    result['body']=b+parts['body'][7:]
    return result

def ghostify(rgb):
    # Blend the raymarched visible silhouette onto the board. This is opacity,
    # not a painted texture. The depth and silhouette come from the 3D model.
    out=rgb.copy();occupied=np.any(rgb!=BG,axis=2)
    out[occupied]=np.round(out[occupied]*.66+np.array(BG)*.34).astype(np.uint8)
    return out
