"""Reproducible art-only showcase. Set MANTIS_SOURCE to engine directory.
Spiral-only eye override. No base engine writes."""
import os
from pathlib import Path
D=Path(__file__).resolve().parent
os.environ.setdefault('MANTIS_SOURCE',str(D/'engine' if (D/'engine').exists() else Path('/mnt/data/mantis_natural_commit')))
import groom_shadow as test
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
from PIL import Image, ImageDraw, ImageFont
import numpy as np
from threadpoolctl import threadpool_limits
import hashlib
G,F=test.G,test.F
DIRECTIONS=[('Down',0),('Left',-90),('Right',90),('Up',180)]
def job(task):
    name,yaw,i=task
    with threadpool_limits(limits=1):
        G.eye_tile=lambda c,p,s:test.base.spiral_tile(c,p,s,4*np.pi*i/40,True)
        F.Both.shadows=test.shadows
        f=G.render(replace(test.base.SPEC,yaw=yaw,anim='move',frame=i%6))
        Image.fromarray(f.rgb).save(D/f'{name.lower()}_{i:02d}.png')
        print(name,i,flush=True)
        return f.rgb

def assemble(walk):
    idle=[np.array(Image.open(D/f'idle_{i:02}.png').convert('RGB')) for i in range(20)]
    mask=np.any(np.any(np.array(walk+idle)!=G.BG,axis=-1),axis=0)
    yy,xx=np.where(mask); box=(max(0,xx.min()-5),max(0,yy.min()-5),min(G.W,xx.max()+6),min(G.H,yy.max()+6))
    w,h=(box[2]-box[0])*4,(box[3]-box[1])*4
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',20)
    small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
    def sprite(a):return Image.fromarray(a).crop(box).resize((w,h),Image.Resampling.NEAREST)
    def card(a,label,sub):
        im=Image.new('RGB',(w,h+65),tuple(G.BG));d=ImageDraw.Draw(im);d.text((14,9),label,font=font,fill='#f5efde');d.text((14,34),sub,font=small,fill='#c4d0cd');im.paste(sprite(a),(0,65));return im
    frames=[]; durations=[]
    for k,(name,_) in enumerate(DIRECTIONS):
        seq=walk[k*12:(k+1)*12]
        frames.extend(card(a,'Walk • '+name,'10 FPS  |  Orchid + Darkness') for a in seq);durations.extend([100]*12)
    frames.extend(card(a,'Grooming idle • 25° left','5 FPS  |  Animated Spiral eyes') for a in idle);durations.extend([200]*20)
    frames[0].save(D/'orchid_full_showcase.gif',save_all=True,append_images=frames[1:],duration=durations,loop=0,disposal=2,optimize=False)
    # Five-view comparison, 12-second common period.
    ww,hh=w//2,h//2; panel=[]
    for j in range(120):
        im=Image.new('RGB',(ww*3,hh*2+90),tuple(G.BG)); dr=ImageDraw.Draw(im)
        for k,(name,_) in enumerate(DIRECTIONS):
            x=(k%2)*ww;y=(k//2)*(hh+36);dr.text((x+8,y+7),name+' • 10 FPS',font=small,fill='#f5efde');im.paste(sprite(walk[k*12+j%12]).resize((ww,hh),Image.Resampling.NEAREST),(x,y+32))
        dr.text((2*ww+8,7),'25° left • 5 FPS',font=small,fill='#f5efde');im.paste(sprite(idle[(j//2)%20]).resize((ww,hh),Image.Resampling.NEAREST),(2*ww,32));dr.text((2*ww+8,hh+48),'Grooming idle',font=small,fill='#c4d0cd');panel.append(im)
    panel[0].save(D/'orchid_all_directions.gif',save_all=True,append_images=panel[1:],duration=100,loop=0,disposal=2,optimize=False)
    panel[18].save(D/'preview.png')
    print('sequence',len(frames),sum(durations),'ms; panel',len(panel),'frames; unique walk',len({hashlib.sha256(a.tobytes()).hexdigest() for a in walk}),flush=True)

if __name__=='__main__':
    tasks=[(name,yaw,i) for name,yaw in DIRECTIONS for i in range(12)]
    with ProcessPoolExecutor(max_workers=4) as p: walk=list(p.map(job,tasks))
    assemble(walk)
