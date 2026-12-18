"""Ancient Colossus movement pose study. The approved idle E is unchanged.
The same rest arc-length/radius samples and head are posed through a travelling
lateral flexion wave. No art or geometry for other creatures is modified.
"""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import math, json, os, time
import numpy as np
from scipy.ndimage import label
from PIL import Image, ImageDraw
import foundations as F

ROOT=Path(__file__).resolve().parent
OUT=ROOT/'slither02'; OUT.mkdir(exist_ok=True)
N=8; FPS=10
CANVAS=(500,270); PIVOT=(250,135)

def smoothstep(x):
    x=np.clip(x,0.,1.);return x*x*(3-2*x)

def slither(phase):
    # The approved rest body defines the immutable length and girth per joint.
    rest=F.make_spine(F.PROFILES['E'][2]); _,r,arc,_,_=rest
    L=arc[-1]; u=arc/L; ds=np.diff(arc); mid=(arc[1:]+arc[:-1])*.5
    # Carry the existing belly cross section and rise only at the anterior neck.
    flat=.86+.07*np.clip((u-.75)*4,0,1)
    y=flat*r+.18+12*smoothstep((u-.79)/.21)
    # Wave travels from head to tail. Less severe flexion at the head socket
    # and softer near the fine tail. Lateral undulation, not a root spin.
    um=mid/L; env=(.74+.26*smoothstep(um/.18))*(1-.86*smoothstep((um-.80)/.20))
    theta=.85*env*np.sin(2*np.pi*(mid/L*2.30)+phase)
    dY=np.diff(y); horizontal=np.sqrt(np.maximum(ds*ds-dY*dY,0))
    # Each segment has exactly its approved rest arc-length, including vertical displacement.
    x=np.r_[0.,np.cumsum(horizontal*np.sin(theta))]
    z=np.r_[0.,np.cumsum(horizontal*np.cos(theta))]
    # The forward axis stays steadier: center the body while giving the head
    # some lateral stabilization, rather than exaggerating the entire root sway.
    x-=.55*np.interp(L*.5,arc,x)+.45*x[-1]; z-=np.interp(L*.5,arc,z)
    q=np.column_stack([x,y,z]); tan=F.unit(np.gradient(q,axis=0))
    down=np.tile([0.,-1.,0.],(len(q),1)); belly=F.unit(down-(down*tan).sum(1)[:,None]*tan)
    # Jaw/eye/skull geometry unchanged, all rotated together with the neck.
    forward=F.unit(np.array([tan[-1,0],-.085,tan[-1,2]]))
    return F.model('E',posed_spine=(q,r.copy(),arc.copy(),belly,tan),head_forward=forward)

def render(job):
    i,view=job; phase=2*np.pi*i/N; m=slither(phase)
    F.W,F.H=CANVAS;F.PIVOT=PIVOT
    cap=F.capture(m,F.VIEWS[view]); im=F.paint(m,cap)
    dest=OUT/f'{view}_{i:02d}.png'; im.save(dest)
    a=np.asarray(im)[...,3]>0; _,components=label(a,structure=np.ones((3,3)))
    b=im.getbbox(); assert components==1,(view,i,components);assert b[0]>0 and b[1]>0 and b[2]<CANVAS[0] and b[3]<CANVAS[1],b
    seg=np.linalg.norm(np.diff(m['q'],axis=0),axis=1)
    error=float(np.max(np.abs(seg-np.diff(m['arc']))));assert error<1e-8
    print(f'{view} {i}: {b}, length={seg.sum():.2f}',flush=True)
    return {'view':view,'frame':i,'bounds':b,'components':components,'arc_length':float(seg.sum()),'max_segment_error':error}

def load(view,i):return Image.open(OUT/f'{view}_{i:02d}.png').convert('RGBA')

def common_bounds(view):
    vals=[load(view,i).getbbox() for i in range(N)]
    return (max(0,min(b[0] for b in vals)-7),max(0,min(b[1] for b in vals)-7),min(CANVAS[0],max(b[2] for b in vals)+7),min(CANVAS[1],max(b[3] for b in vals)+7))

def opaque(im):
    c=Image.new('RGB',im.size,F.BG); c.paste(im,(0,0),im);return c

def gif(view,box,zoom):
    frames=[opaque(load(view,i).crop(box)).resize(((box[2]-box[0])*zoom,(box[3]-box[1])*zoom),Image.Resampling.NEAREST) for i in range(N)]
    # Common palette prevents palette flickering between frames.
    contact=Image.new('RGB',(frames[0].width,frames[0].height*N))
    for i,fr in enumerate(frames):contact.paste(fr,(0,i*fr.height))
    pal=contact.quantize(256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE)
    fr=[a.quantize(palette=pal,dither=Image.Dither.NONE) for a in frames]
    fr[0].save(OUT/f'{view}_slither.gif',save_all=True,append_images=fr[1:],duration=1000//FPS,loop=0,disposal=2,optimize=False)

def board(view,box):
    # A fixed view crop for every phase; 2x nearest-neighbour, four equally spaced poses.
    z=2; w=(box[2]-box[0])*z; h=(box[3]-box[1])*z
    gap=12; header=43; tileh=h+28; img=Image.new('RGB',(w+gap*2,header+tileh*4+8),F.BG); d=ImageDraw.Draw(img)
    d.text((gap,8),f'ANCIENT COLOSSUS  /  {view.upper()}  {F.VIEWS[view]}°',font=F.fonts(23,True),fill='#e7e3d3')
    for j,i in enumerate([0,2,4,6]):
        y=header+j*tileh;d.text((gap,y+3),f'Phase {j+1}  ·  {i*360//N}°',font=F.fonts(16,True),fill='#bac1b8')
        im=load(view,i).crop(box).resize((w,h),Image.Resampling.NEAREST);img.paste(im,(gap,y+25),im)
    img.save(OUT/f'{view}_poses.png')

def native_sheet():
    # Individual native pixels, no zoom or rescaling. Same two views per phase.
    boxes={v:common_bounds(v) for v in F.VIEWS}; widths=[b[2]-b[0] for b in boxes.values()]
    heights=[b[3]-b[1] for b in boxes.values()]; margin=12; panelw=max(widths); tileh=max(heights)+32
    img=Image.new('RGB',(2*panelw+margin*3,42+tileh*4+12),F.BG);d=ImageDraw.Draw(img)
    d.text((margin,7),'NATIVE GAMEPLAY SCALE  ·  1.4 px/unit',font=F.fonts(19,True),fill='#e7e3d3')
    for j,i in enumerate([0,2,4,6]):
        y=42+j*tileh
        for v,view in enumerate(F.VIEWS):
            x=margin+v*(panelw+margin);d.text((x,y+2),f'{view.title()}  ·  phase {j+1}',font=F.fonts(13,True),fill='#bac1b8')
            im=load(view,i).crop(boxes[view]);img.paste(im,(x+(panelw-im.width)//2,y+24),im)
    img.save(OUT/'native_poses.png')

if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser();p.add_argument('--only',type=int);p.add_argument('--workers',type=int,default=3);a=p.parse_args()
    jobs=[(i,view) for i in (range(N) if a.only is None else [a.only]) for view in F.VIEWS]
    with ProcessPoolExecutor(max_workers=a.workers) as ex: result=list(ex.map(render,jobs))
    if a.only is None:
        (OUT/'validation.json').write_text(json.dumps(result,indent=2))
        for v in F.VIEWS:
            b=common_bounds(v); print(v,'bounds',b,flush=True); gif(v,b,2);board(v,b)
        native_sheet()
