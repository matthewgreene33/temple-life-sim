"""Unapproved Great Serpent foundation study. Uses the production Mantis C SDF
raymarcher and camera, with an isolated articulated spine/head model.
No legacy source, sprites or approved beast assets are changed.
"""
from pathlib import Path
import sys, ctypes as ct, base64, json, math, os, time
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
REF = ROOT / 'reference'
sys.path.insert(0, str(REF))
import sdf3d as S
import palettes

W,H,PIVOT,SCALE,PITCH = 240,192,(120,138),1.4,24
VIEWS = {'battle':-25,'side':-90}
BG = '#31393f'
OUT = ROOT / 'renders'; OUT.mkdir(exist_ok=True)

# Control points: x, y, z, transverse radius. Tail -> neck socket.
# These are individual, non-camera-dependent rest spines, not different rotations.
PROFILES={
 'A': ('Heavy Constrictor', 1.18, [
   (30,.5,25,.4),(36,2,8,2.4),(31,4,-13,4.7),(12,5.7,-25,7.0),
   (-13,6.9,-23,8.5),(-29,7,-7,8.8),(-27,7,13,8.5),(-8,7,25,8.1),
   (12,7,20,7.6),(20,7,3,7.1),(9,7.5,-8,6.8),(-4,10,-5,6.3),
   (-10,18,4,5.7),(-8,25,17,4.7),(-4,27,25,4.0)]),
 'B': ('Raised Sentinel', 1.11, [
   (33,.5,0,.45),(26,2,-18,2.6),(7,4.5,-28,5.5),(-16,5.5,-22,6.8),
   (-29,5.5,-3,7.0),(-24,5.5,18,6.8),(-4,5.5,27,6.6),(12,5.5,18,6.4),
   (17,6.5,0,6.1),(11,15,-9,5.7),(3,30,-14,5.3),(-1,44,-8,4.8),
   (0,49,4,4.1),(0,49,11,3.8)]),
 'C': ('Long Stalker', 1.02, [
   (4,.4,-55,.35),(-13,2.5,-44,2.8),(-24,4.5,-26,5.1),(-11,5,-11,6.0),
   (15,5.5,1,6.6),(25,5.3,16,6.3),(10,5.5,30,6.0),(-10,9,23,5.4),
   (-19,16,22,4.8),(-13,19,34,4.1),(-5,20,43,3.5)]),
 'D': ('Compact Viper', 1.23, [
   (16,.5,22,.45),(25,2.4,9,2.6),(21,4.5,-11,5.6),(4,5.7,-21,7.1),
   (-17,6.3,-15,7.8),(-23,6.3,6,7.8),(-9,6.5,20,7.4),(7,8.5,14,6.9),
   (14,14,1,6.4),(8,18,-10,5.9),(-6,21,-12,5.2),(-13,25,-3,4.8),
   (-9,29,10,4.3),(-2,29,18,3.9)]),
 'E': ('Ancient Colossus', 1.46, [
   (-43,.5,-31,.45),(-53,3,-12,3.5),(-43,7,16,7.4),(-21,10,29,10.7),
   (1,10,14,11.8),(23,10,-16,11.8),(45,10,-23,11.2),(55,10,-1,10.7),
   (43,11,25,10.0),(23,18,31,9.4),(9,29,15,8.8),(-8,33,-2,7.9),
   (-15,43,4,7.0),(-7,47,18,5.9),(1,46,29,5.0)]),
}

def unit(x): return x / np.maximum(np.linalg.norm(x,axis=-1,keepdims=True),1e-10)
def make_spine(data):
    p=np.array(data,float); knots=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p[:,:3],axis=0),axis=1))]
    sp=CubicSpline(knots,p[:,:3],axis=0,bc_type='natural'); rfn=PchipInterpolator(knots,p[:,3])
    t=np.linspace(0,knots[-1],2200); dense=sp(t); rad=rfn(t)
    dense[:,1]=np.maximum(dense[:,1],.86*rad+.12)
    arc=np.r_[0,np.cumsum(np.linalg.norm(np.diff(dense,axis=0),axis=1))]
    steps=np.linspace(0,arc[-1],int(np.ceil(arc[-1]/2.5))+1)
    q=np.column_stack([np.interp(steps,arc,dense[:,i]) for i in range(3)])
    r=np.interp(steps,arc,rad)
    tang=unit(np.gradient(q,axis=0)); belly=[]
    # Rotation-minimizing frame, guided toward down on grounded body and toward
    # forward on a raised neck; no discontinuity at a vertical tangent.
    prev=np.array([0.,-1.,0.])
    for i,T in enumerate(tang):
        transport=unit(prev-T*np.dot(prev,T)); preferred=np.array([0.,-1.,0.]);
        if q[i,1] > 9:
            w=np.clip((q[i,1]-9)/15,0,1)
            preferred=(1-w)*preferred+w*np.array([0.,-.35,1.])
        preferred=preferred-T*np.dot(preferred,T)
        if np.linalg.norm(preferred)>.1:
            preferred=unit(preferred)
            if np.dot(preferred,transport)<0: preferred=-preferred
            transport=unit(.80*transport+.20*preferred)
        belly.append(transport); prev=transport
    return q,r,steps,np.array(belly),tang

DT=np.dtype([('kind','i4'),('a','f8',3),('b','f8',3),('r1','f8'),('r2','f8'),('blend','f8'),('hasx','i4'),('X','f8',9),('c','f8',3),('cut0','i4'),('ncut','i4')],align=True)

def pack(pr):
    A=np.zeros(len(pr),DT)
    for i,p in enumerate(pr):
        for k in DT.names:
            if k in p: A[i][k]=np.asarray(p[k]).ravel() if k=='X' else p[k]
    return A

def model(code, jaw_open=0, posed_spine=None, head_forward=None):
    name,hs,data=PROFILES[code]; q,r,arc,bell,tan=make_spine(data) if posed_spine is None else posed_spine; prim=[]; owners=[]
    def put(p,who): prim.append(p); owners.append(who)
    for i in range(len(q)-1):
        T=unit(q[i+1]-q[i]); B=unit(bell[i]+bell[i+1]); B=unit(B-T*np.dot(B,T)); X=unit(np.cross(T,B))
        # Elliptical muscle, natural flattened ventral section. Slightly larger
        # flattening in the trunk, rounder in the neck. No ball chain.
        flat=.86+.07*np.clip((arc[i]/arc[-1]-.75)*4,0,1)
        put(dict(kind=2,a=q[i],b=q[i+1],r1=r[i],r2=r[i+1],blend=.32,X=np.r_[X,B,[0,0,0]],c=[flat,0,0]),'body')
    # The physical head/jaw frame is attached to the neck socket. Jaw rotates
    # around a fixed bilateral hinge, to be reused when bite animation is ported.
    F=unit(np.array([tan[-1,0]*.34,-.10,1.])) if head_forward is None else unit(np.asarray(head_forward,float))
    R=unit(np.cross([0,1,0],F)); U=unit(np.cross(F,R)); M=np.column_stack([R,U,F]); root=q[-1]
    def world(p):return root+M@(np.asarray(p)*hs)
    hinge=np.array([0.,-1.7,-2.0]); angle=np.deg2rad(jaw_open); J=np.array([[1,0,0],[0,np.cos(angle),-np.sin(angle)],[0,np.sin(angle),np.cos(angle)]])
    def ell(c,radii,who='head',blend=.55,rot=None,jaw=False):
        c=np.asarray(c,float); X=M if rot is None else M@rot
        if jaw: c=hinge+J@(c-hinge); X=M@J
        C=world(c); put(dict(kind=0,a=C,b=np.asarray(radii)*hs,blend=blend,hasx=1,X=X,c=C),who)
    # Flattened wedge, long muzzle, cheek/jaw musculature and a neck transition.
    ell((0,.3,.5),(6.05,3.2,5.25),blend=.82)
    ell((0,.2,4.9),(4.65,2.8,5.5),blend=.66)
    ell((0,-.10,8.65),(3.5,2.05,2.6),blend=.6)
    for side in (-1,1):
        ell((side*4.0,-.25,-.15),(2.85,2.6,4.4),blend=.58)
        ell((side*4.5,2.05,2.9),(1.85,1.22,3.15),blend=.45)
    ell((0,-2.2,-.25),(5.1,1.60,4.25),'jaw',blend=.33,jaw=True)
    ell((0,-1.94,5.5),(4.05,1.25,5.15),'jaw',blend=.25,jaw=True)
    for side in (-1,1):
        ell((side*5.05,1.65,4.25),(1.65,1.63,2.02),'eye',blend=0)
    return dict(code=code,name=name,pr=prim,owners=owners,q=q,r=r,arc=arc,bell=bell,tan=tan,head_root=root,head_frame=M,head_scale=hs,hinge=hinge)

def get_lib():
    dll=REF/'raymarch.dll'
    if os.name == 'nt' and not dll.exists():
        raise FileNotFoundError(f'Missing Windows Serpent renderer: {dll}; use reference/build.bat')
    if os.name != 'nt':
        # Same unmodified Mantis source, standard unix build.
        import subprocess
        dll=REF/'raymarch.so'
        if not dll.exists(): subprocess.run(['gcc','-O3','-shared','-fPIC',str(REF/'raymarch.c'),'-o',str(dll),'-lm'],check=True)
    return ct.CDLL(str(dll))

LIB=get_lib()
# frc is fr with an exact bounding skip (same output, faster); older renderer builds only have fr.
FR=getattr(LIB,'frc',None) or LIB.fr
# On a machine with a real GPU the same marcher runs as a compute shader (serpent_gpu/), same pixels.
try:
    import serpent_gpu as _gpu
    FR=_gpu.renderer(DT,FR) or FR
except Exception as _e:
    print('GPU renderer unavailable:', _e, file=sys.stderr, flush=True)
def capture(m,yaw):
    cam=S.Camera(W,H,PIVOT,yaw=yaw,pitch=PITCH,scale=SCALE,ss=2)
    A=pack(m['pr']); n=W*H*4; hit=np.zeros(n,np.uint8); t=np.zeros(n); li=np.zeros(n); nc=np.zeros((n,3)); nw=np.zeros((n,3)); ids=np.zeros(n,np.int32)
    P=lambda x:x.ctypes.data_as(ct.c_void_p); D=ct.c_double
    r,u,f,L=[np.ascontiguousarray(a,dtype=float) for a in (cam.right,cam.up,cam.fwd,S.LIGHT)]
    FR(P(A),len(A),W,H,D(PIVOT[0]),D(PIVOT[1]),D(SCALE),P(r),P(u),P(f),P(L),P(hit),P(t),P(li),P(nc),P(nw),P(ids))
    h4=hit.astype(bool).reshape(H,W,4); cnt=h4.sum(-1); cov=cnt>=3; safe=np.maximum(cnt,1)
    depth=np.where(cov,np.where(h4,t.reshape(H,W,4),0).sum(-1)/safe,np.inf)
    near=np.where(h4,t.reshape(H,W,4),np.inf).argmin(-1)
    pid=np.take_along_axis(ids.reshape(H,W,4),near[...,None],-1)[...,0]
    light=np.where(h4,li.reshape(H,W,4),0).sum(-1)/safe
    normal=np.where(h4[...,None],nw.reshape(H,W,4,3),0).sum(2); normal=unit(normal)
    py,px=np.indices((H,W)); pp=(px+.5-PIVOT[0])[...,None]/SCALE*cam.right+(PIVOT[1]-py-.5)[...,None]/SCALE*cam.up+(np.where(cov,depth,400)-400)[...,None]*cam.fwd
    pad=np.pad(cov,1); border=cov&~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
    dp=np.pad(np.where(cov,depth,1e6),1,constant_values=1e6); crease=np.zeros_like(cov)
    with np.errstate(invalid='ignore'):
        for d in (dp[:-2,1:-1],dp[2:,1:-1],dp[1:-1,:-2],dp[1:-1,2:]): crease|=cov&((d-depth)>4.0)
    # Use un-clamped world-space normal lighting before palette resolution.
    nc2=cam.to_cam(normal); light=np.clip(.43+.53*(nc2@S.LIGHT)-.08*np.maximum(0,-nc2[...,1]),0,1)
    return dict(cov=cov,depth=depth,pid=pid,light=light,normal=normal,pp=pp,border=border,crease=crease)

def ramp(s):return np.array([list(bytes.fromhex(t)) for t in s.split()],np.uint8)
SKIN=ramp('171d19 2b352b 435342 65735a 819073 a6ad85')
BELLY=ramp('25271e 514c36 716b4a 928564 b5a781 d6c59b')

def paint(m,c):
    cov=c['cov']; pp=c['pp']; owner=np.array(m['owners'])[c['pid']]; b=cov&(owner=='body'); hd=cov&np.isin(owner,['head','jaw']); eye=cov&(owner=='eye')
    dr=c['light'].copy(); tone=np.clip(np.floor(dr*5).astype(int)+1,1,5)
    colors=SKIN[tone].copy(); q=m['q']; arc=m['arc']
    p=pp[b]; rel=p[:,None,:]-q[None,:-1,:]; v=np.diff(q,axis=0); l2=(v*v).sum(1)
    t=np.clip(np.einsum('nsi,si->ns',rel,v)/l2,0,1); d=rel-t[...,None]*v
    dist=np.linalg.norm(d,axis=2); ix=dist.argmin(1); j=np.arange(len(p)); u=t[j,ix]; rr=d[j,ix]
    bb=unit(m['bell'][ix]*(1-u[:,None])+m['bell'][ix+1]*u[:,None]); tt=unit(v[ix]); x=unit(np.cross(tt,bb)); rr=unit(rr)
    angle=np.arctan2((rr*x).sum(1),-(rr*bb).sum(1)); s=arc[ix]+u*np.diff(arc)[ix]
    # Contact shadow from another, nonlocal part of the same 3D spine.
    radii=m['r'][:-1]+t*(m['r'][1:]-m['r'][:-1]); sx=arc[:-1]+t*np.diff(arc)
    sep=np.where(np.abs(sx-s[:,None])>24,dist-radii,np.inf).min(1)
    occ=np.clip((4-sep)/4,0,1)*.22
    # Subtle grid in continuous arc coordinates, no per-primitive scale seams.
    a=s*1.63; th=angle*5.9; fine=np.sin(a+th)*np.sin(a-th)
    shade=dr[b]-occ-.045*(fine>.52)
    bt=np.clip(np.floor(shade*5).astype(int)+1,1,5)
    belly=np.abs(angle)>1.72
    # The plate grooves are anatomical belly, not a selected decorative pattern.
    plate=(np.mod(s/2.7,1)<.19)&belly
    bt[plate]=np.maximum(1,bt[plate]-1)
    co=np.where(belly[:,None],BELLY[bt],SKIN[bt]).astype(float)
    # Refined low-contrast scale edges within tone bands.
    co*=np.where(belly,1.0,np.where(fine>.62,.92,np.where(fine<-.65,1.035,1.0)))[:,None]
    colors[b]=np.clip(co,0,255).astype(np.uint8)
    # Face pigment and natural mouth seam anchored to the actual 3D head frame.
    lp=(pp-m['head_root'])@m['head_frame']/m['head_scale']; x,y,z=np.moveaxis(lp,-1,0)
    chin=hd&((owner=='jaw')|(y< -1.75)); colors[chin]=BELLY[tone[chin]]
    mouth=hd&(z>-.8)&(np.abs(y-(-1.10-.04*(z-3)))<.46)&((np.abs(x)>2.1)|(z>8.3))
    nostril=hd&(z>9.1)&(y>.6)&(y<1.45)&(np.abs(x)>2.0)&(np.abs(x)<3.0)
    colors[mouth|nostril]=SKIN[0]
    # Eye globes and slit pupil; eye color is same on every candidate.
    side=np.sign(x); epos=np.stack([(np.abs(x)-5.05)/1.65,(y-1.65)/1.63,(z-4.25)/2.02],-1)
    lid=eye&((epos[...,1]>.69-.17*epos[...,2])|(epos[...,1]<-.80))
    pupil=eye&(np.abs(epos[...,2]-.23)<.25)&(epos[...,0]>.05)
    colors[eye]=[193,152,62]; colors[eye&(y<1.0)]=[128,92,42]; colors[pupil]=[18,21,16]
    colors[eye&(epos[...,1]>.22)&(epos[...,2]>.22)&~pupil]=[224,199,120]; colors[lid]=SKIN[1]
    colors[(c['border']|c['crease'])&~eye]=SKIN[0]
    out=np.dstack([colors,np.where(cov,255,0).astype(np.uint8)]); out[~cov]=0
    return Image.fromarray(out,'RGBA')

def legacy(view):
    # Actual checked-in rendered sprites, selected natural / blunt / 2 eyes /
    # belly plates (there is no deterministic 'default' in the random catalog).
    row={'front':0,'side':1}[view]; a=np.zeros((112,176,4),np.uint8)
    rows=palettes.beast_rows('natural')
    for key,pal in [('body','body'),('belly_plates','belly'),('head_blunt','body'),('eyes_2__blunt','eyes_slit')]:
        import io
        raw=base64.b64decode((REF/(key+'.b64')).read_text()); im=Image.open(io.BytesIO(raw)).convert('RGBA'); f=np.array(im.crop((0,row*112,176,(row+1)*112)))
        idx=f[...,0]//16; mask=f[...,3]>0; pal=np.array([c[:3] for c in rows[pal][0]],np.uint8)
        a[mask,:3]=pal[idx[mask]]; a[mask,3]=255
    canvas=Image.new('RGBA',(W,H)); canvas.alpha_composite(Image.fromarray(a),(PIVOT[0]-88,PIVOT[1]-92)); return canvas

def fonts(n,bold=False):
    p=Path('C:/Windows/Fonts')/('segoeuib.ttf' if bold else 'segoeui.ttf')
    return ImageFont.truetype(str(p),n) if p.exists() else ImageFont.load_default()

def compare():
    # Enlarged comparison: same cropped WORLD region, 3x native nearest pixel
    # size across candidates. No individually normalized visual sizes.
    box=(20,52,220,174); cx,cy=box[2]-box[0],box[3]-box[1]
    zoom=3; tw,th=cx*zoom,cy*zoom+46
    for view in VIEWS:
        img=Image.new('RGB',(tw*2,th*3+52),BG); d=ImageDraw.Draw(img)
        d.text((18,10),f'GREAT SERPENT  /  {view.upper()}  {VIEWS[view]}°     •     3× native pixels',font=fonts(25,True),fill='#e2dfcf')
        for i,(code,(name,*_)) in enumerate(PROFILES.items()):
            x=(i%2)*tw;y=52+(i//2)*th
            d.text((x+20,y+6),f'{code}  ·  {name}',font=fonts(23,True),fill='#eee9d7')
            sp=Image.open(OUT/(code+'_'+view+'.png')).crop(box).resize((cx*zoom,cy*zoom),Image.Resampling.NEAREST)
            img.paste(sp,(x,y+38),sp)
        # sixth box: baseline side or front, honestly labeled.
        key='side' if view=='side' else 'front'; x=tw;y=52+2*th
        d.text((x+20,y+6),'Legacy  ·  '+('side −90°' if key=='side' else 'front 0°'),font=fonts(23,True),fill='#b8c0c2')
        sp=legacy(key).crop(box).resize((cx*zoom,cy*zoom),Image.Resampling.NEAREST);img.paste(sp,(x,y+38),sp)
        img.save(OUT/(view+'_comparison.png'))
    # Native gameplay scale: all candidates and legacy on identical origin.
    tw,th=200,136; box=(20,52,220,174); img=Image.new('RGB',(tw*3,(th*2+26)*2+38),BG); d=ImageDraw.Draw(img)
    d.text((12,9),'NATIVE GAMEPLAY SCALE  ·  1.4 px/unit',font=fonts(19,True),fill='#eee9d7')
    for i in range(6):
        code=list(PROFILES)[i] if i<5 else 'Legacy'; label=code+' · '+PROFILES[code][0] if i<5 else 'Legacy (front / side)'
        xx=i%3*tw; yy=38+(i//3)*(th*2+26)
        d.text((xx+6,yy),label,font=fonts(14,True),fill='#e2dfcf' if i<5 else '#b8c0c2')
        for j,view in enumerate(VIEWS):
            sp=Image.open(OUT/(code+'_'+view+'.png')) if i<5 else legacy('front' if view=='battle' else 'side')
            sp=sp.crop(box);img.paste(sp,(xx,yy+20+j*th),sp)
    img.save(OUT/'native_comparison.png')

if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser(); p.add_argument('--only',nargs='*',default=list(PROFILES)); p.add_argument('--view',choices=list(VIEWS)); a=p.parse_args()
    diagnostics={}
    for code in a.only:
        m=model(code); diagnostics[code]={'name':m['name'],'arc_length':float(m['arc'][-1]),'spine_samples':len(m['q']),'max_radius':float(m['r'].max())}
        for view,yaw in VIEWS.items():
            if a.view and view!=a.view: continue
            st=time.time(); print('march',code,view,flush=True); cap=capture(m,yaw); im=paint(m,cap); path=OUT/(code+'_'+view+'.png'); im.save(path)
            bb=im.getbbox(); assert bb[0]>0 and bb[1]>0 and bb[2]<W and bb[3]<H
            diagnostics[code][view]={'bounds':bb,'seconds':round(time.time()-st,2)}; print('done',code,view,bb,round(time.time()-st,2),flush=True)
    if all((OUT/(k+'_'+v+'.png')).exists() for k in PROFILES for v in VIEWS): compare()
    (OUT/'validation.json').write_text(json.dumps(diagnostics,indent=2))
