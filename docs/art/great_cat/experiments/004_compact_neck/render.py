"""Great Cat foundations 004. Art studies only; no runtime registration.

Rebuild: python render.py --out renders
Uses the unmodified project SDF engine frozen beside this file for recovery.
Axes: +Y up, +Z nose, +X animal's left. All views are independent raymarches.
"""
import os
os.environ['OPENBLAS_NUM_THREADS'] = '1'
os.environ['OMP_NUM_THREADS'] = '1'
import argparse
import hashlib
import json
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from sdf3d import E, C, Camera, render_layers, normal_to_rgb, index_to_grey, rot_z

HERE = Path(__file__).resolve().parent
CONFIG = json.loads((HERE / 'candidates.json').read_text())
VIEWS = {'front': 0, 'rear': 180, 'left': -90, 'right': 90, 'three_quarter': 38}
PALETTE = np.array([
    [0,0,0,0], [49,39,34,255], [77,56,43,255], [111,79,52,255],
    [151,109,67,255], [183,141,91,255], [208,174,122,255], [235,212,166,255],
    [102,87,68,255], [143,127,98,255], [181,165,131,255], [213,198,163,255],
    [234,222,190,255], [39,34,30,255], [181,151,77,255], [104,69,59,255]
], dtype=np.uint8)

def coat(p, n, light):
    # Quiet countershading, in 3D, with the same stepped ramp as the base.
    cream = ((p[:,1] < 24) & (np.abs(p[:,0]) < 6) & (p[:,2] > -15) & (p[:,2] < 19) & (n[:,1] < -.25))
    slots = 8 + np.clip(np.floor(light*5),0,4)
    return np.where(cream, 10+slots, light-.045)

def pale(p,n,light):
    return 18 + np.clip(np.floor(light*5),0,4)

def model(cfg):
    shapes=[]
    w,h,l=cfg['width'],cfg['height'],cfg['length']
    limb=cfg['limb']; chest=cfg['chest']
    def oval(c,r,blend=2.0,**kw):
        shapes.append(E('body',c,r,blend=blend,shade=kw.pop('shade',coat),**kw))
    def link(a,b,ra,rb,blend=1.5,**kw):
        shapes.append(C('body',a,b,ra,rb,blend=blend,shade=kw.pop('shade',coat),**kw))
    # Axial anatomy: long rib cage, tucked lumbar bridge, pelvis and withers.
    oval((0,27*h,3*l),(8.8*w,10*chest,17*l),3)
    oval((0,28*h,-12*l),(6.3*w,7.1,12*l),4)
    oval((0,26.5*h,-20*l),(7.5*w,7.7,8),3.5)
    oval((0,31*h,13*l),(7.3*w,8.1*chest,8),3)
    link((0,29*h,13*l),(0,34.5*h,24*l),6.7*w,6.1*w,4.0)
    oval((0,24*h,15*l),(6*w,8*chest,6),3)
    # Four separate weight-bearing limbs. Stifles point forward; hocks back.
    for s in (-1,1):
        step = 1.5*s
        x=s*6.5*w
        shoulder=(x,29*h,12*l)
        elbow=(x*1.04,16*h,11*l+step)
        wrist=(x*1.08,4.8,14*l+step)
        oval((x*.86,30*h,11*l),(3.7*limb,8.4,5.4),3.0)
        link(shoulder,elbow,4.0*limb,3.0*limb,3.0)
        link(elbow,wrist,3.0*limb,2.1*limb,2.0)
        foot=(wrist[0],1.9,16*l+step)
        link(wrist,foot,1.7*limb,2.1*limb,1.0)
        paw(oval,foot,cfg['paw']*1.17)
        hip=(s*6.3*w,27*h,-20*l)
        knee=(s*7*w,16*h,-14*l-step)
        hock=(s*7.1*w,7.3,-21*l-step)
        ankle=(s*7.2*w,3,-21*l-step)
        oval((s*5.7*w,25.5*h,-20*l),(4.6*limb,8.3,6.0),3.5)
        link(hip,knee,4.7*limb,2.8*limb,2.5)
        link(knee,hock,3.0*limb,1.85*limb,1.8)
        link(hock,ankle,1.85*limb,1.55*limb,1)
        paw(oval,(ankle[0],1.7,ankle[2]+1.7),cfg['paw']*1.05)
    # Tail: sampled cubic Bezier, tapering continuously; asymmetry is real.
    control=np.array([[0,31*h,-24*l],[1,29*h,-43*l],[16,6,-43*l],[16,12,-31*l]])
    previous=None
    for t in np.linspace(0,1,23):
        q=(1-t)**3*control[0]+3*(1-t)**2*t*control[1]+3*(1-t)*t*t*control[2]+t**3*control[3]
        q[2]=-24*l+(q[2]+24*l)*cfg['tail']
        radius=(1.85-.92*t)*max(.88,w)
        if previous is not None: link(previous,q,old_radius,radius,.5)
        previous=q;old_radius=radius
    head(oval,link,cfg,(0,37.5*h,26*l))
    return shapes

def paw(oval,p,size):
    x,y,z=p
    oval(p,(2.8*size,1.85*size,3.8*size),1.1)
    # Four low toes, not bead-like spheres; deep overlap creates a single pad.
    for i in range(4):
        xx=(i-1.5)*1.25*size
        zz=z+2.0*size+(0.45 if i in (1,2) else 0)
        oval((x+xx,y-.30,zz),(1.0*size,1.45*size,1.8*size),.25)

def head(oval,link,cfg,origin):
    scale=cfg['head']*1.32; width=cfg['head_width']*1.05
    o=np.array(origin,float)
    def at(q): return o+np.array(q)*[scale*width,scale,scale]
    def egg(q,r,blend=1,**kw):
        oval(at(q),np.array(r)*[scale*width,scale,scale],blend,**kw)
    # Short broad cranium, cheek arches, a shallow muzzle and a definite chin.
    egg((0,0,0),(6.5,6.4,6.3),3)
    egg((0,-3.8,2.8),(4.5,2.6,4.2),1.4)
    egg((0,-4.2,5.5),(3.2,1.1,2.1),.7,shade=pale)
    for s in (-1,1):
        egg((s*4.0,-1.4,2.5),(2.9,3.6,3.7),1.8)
        egg((s*2.1,-2.0,5.8),(2.5,1.9,2.3),.65,shade=pale)
        # Rounded upright ears, with inset darker pinna facing forwards.
        egg((s*4.9,4.9,-.8),(2.35,2.35,1.6),.7)
        egg((s*5.0,5.1,.35),(1.4,1.45,.48),.1,fixed=15)
        # Recessed-looking dark eye rim, amber iris, round big-cat pupil.
        egg((s*3.65,1.25,5.0),(1.85,1.05,1.03),.08,fixed=13)
        egg((s*3.65,1.28,5.85),(1.2,.65,.38),.02,fixed=14)
        egg((s*3.55,1.28,6.16),(.43,.51,.20),0,fixed=13)
        egg((s*3.9,2.35,4.3),(2.15,.55,1.0),.5)
    egg((0,-1.1,7.6),(1.65,.9,.7),0,fixed=15)
    link(at((0,-1.7,7.7)),at((0,-2.7,7.6)),.25,.2,0,fixed=13)
    for s in (-1,1):
        link(at((0,-2.8,7.5)),at((s*2.4,-3.0,7.05)),.20,.15,0,fixed=13)

def render_job(job):
    key,view,out=job
    out=Path(out); cfg=CONFIG[key]
    cam=Camera(128,128,(64,91),yaw=VIEWS[view],pitch=18,scale=1.15,ss=2)
    idx,n,depth=render_layers(model(cfg),cam,['body'])['body']
    ys,xs=np.nonzero(idx)
    assert len(xs)>0 and min(xs.min(),ys.min(),127-xs.max(),127-ys.max())>=2, (key,view,'clipped')
    assert np.isfinite(n).all() and np.isfinite(depth[idx>0]).all()
    target=out/key; target.mkdir(parents=True,exist_ok=True)
    Image.fromarray(PALETTE[idx]).save(target/f'{view}.png')
    Image.fromarray(index_to_grey(idx)).save(target/f'{view}_index.png')
    Image.fromarray(normal_to_rgb(n,idx>0)).save(target/f'{view}_normal.png')
    np.savez_compressed(target/f'{view}_geometry.npz',index=idx,normal=n,depth=depth)
    print(key,view,'rendered',flush=True)
    return dict(candidate=key,view=view,yaw=VIEWS[view],bounds=[int(xs.min()),int(ys.min()),int(xs.max()),int(ys.max())],pixels=len(xs))

def font(size):
    for path in ('C:/Windows/Fonts/segoeui.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
        if Path(path).exists(): return ImageFont.truetype(path,size)
    return ImageFont.load_default()

def boards(out):
    bg=(30,37,39); panel=(44,54,57); ink=(234,228,207); muted=(170,183,181)
    for key,cfg in CONFIG.items():
        canvas=Image.new('RGB',(1340,670),bg); d=ImageDraw.Draw(canvas)
        d.text((26,17),'GREAT CAT  /  '+cfg['label'],font=font(27),fill=ink)
        d.text((26,55),'FOUNDATION 004  ·  Anatomy study / unapproved  ·  Shared natural coat',font=font(16),fill=muted)
        for j,view in enumerate(VIEWS):
            x=20+j*264
            d.rounded_rectangle((x,92,x+256,430),radius=8,fill=panel)
            d.text((x+12,102),view.replace('_',' ').title(),font=font(18),fill=ink)
            im=Image.open(out/key/f'{view}.png')
            canvas.paste(im.resize((256,256),Image.Resampling.NEAREST),(x,153),im.resize((256,256),Image.Resampling.NEAREST))
            canvas.paste(im,(x+64,457),im)
        d.text((26,439),'1× native pixels — 128 × 128 cells',font=font(15),fill=muted)
        d.text((26,607),'Above: 2× nearest-neighbor enlargement  /  Front, rear, left, right and 38° review camera',font=font(16),fill=muted)
        d.text((26,634),'True 3D SDF · independently raymarched facings · no painted sprite corrections',font=font(16),fill=muted)
        canvas.save(out/f'{key}_board.png')
    comp=Image.new('RGB',(1100,650),bg); d=ImageDraw.Draw(comp)
    d.text((25,16),'GREAT CAT / THREE FOUNDATIONS',font=font(27),fill=ink)
    d.text((25,55),'Common scale, lighting and coat  ·  Unapproved anatomy studies',font=font(17),fill=muted)
    for j,(key,cfg) in enumerate(CONFIG.items()):
        x=20+j*360
        d.rounded_rectangle((x,94,x+340,620),radius=8,fill=panel)
        d.text((x+16,108),cfg['label'],font=font(24),fill=ink)
        im=Image.open(out/key/'three_quarter.png')
        big=im.resize((384,384),Image.Resampling.NEAREST)
        comp.paste(big,(x-22,135),big)
        comp.paste(im,(x+106,485),im)
    comp.save(out/'comparison.png')

def main():
    p=argparse.ArgumentParser();p.add_argument('--out',type=Path,default=HERE/'renders');p.add_argument('--workers',type=int,default=3);p.add_argument('--boards-only',action='store_true');args=p.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    if not args.boards_only:
        jobs=[(k,v,str(args.out)) for k in CONFIG for v in VIEWS]
        with ProcessPoolExecutor(max_workers=args.workers) as pool: results=list(pool.map(render_job,jobs))
        manifest={'status':'UNAPPROVED — awaiting art director review','experiment':'004_compact_neck','base_commit':'1f64fea2fe001b95cefc496e7433148d0519fd38','camera':{'cell':[128,128],'pivot':[64,91],'pitch':18,'pixels_per_unit':1.15,'supersamples':2},'candidates':CONFIG,'palette':PALETTE.tolist(),'renders':results,'source_sha256':{f:hashlib.sha256((HERE/f).read_bytes()).hexdigest() for f in ('render.py','sdf3d.py','candidates.json')}}
        (args.out/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    boards(args.out)

if __name__=='__main__': main()
