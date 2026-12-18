"""Procedural Cobra head revision; all outputs trace the shared SDF scene."""
from pathlib import Path
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
import sys,types
import numpy as np
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
import serpent_catalog as S
import foundations as F
OUT=Path(__file__).resolve().parent;RAW=OUT/'raw';RAW.mkdir(exist_ok=True)
BG='#30383e';FG='#f2eee4';LABELS={'battle':'Battle -25°','down':'Front 0°','left':'Left -90°','right':'Right +90°','up':'Rear 180°'};VIEWS=tuple(LABELS)
NATURAL='snake_spectacled_cobra'
def job(x):
    name,mat,view,anim,frame,detail,prior=x
    mod=S
    if prior:
        mod=types.ModuleType('serpent_previous');mod.__file__=str(ROOT/'serpent_catalog.py');sys.modules[mod.__name__]=mod;exec(compile((OUT/'previous_catalog.py').read_text(),mod.__file__,'exec'),mod.__dict__)
    s=mod.Spec(head='cobra',material=mat,facing=view,anim=anim,frame=frame)
    if detail:
        m=mod.build(s);F.W,F.H=290,260;F.SCALE=7.;anchor=m['head_root']+m['head_frame'][:,2]*5.;cam=F.S.Camera(F.W,F.H,(145,130),yaw=mod.FACINGS[view],pitch=24,scale=F.SCALE,ss=2);v=cam.to_cam(anchor);F.PIVOT=(145-v[0]*F.SCALE,130+v[1]*F.SCALE);c=F.capture(m,mod.FACINGS[view]);im,_=mod.paint(m,c);im.save(RAW/f'{name}.png');F.SCALE=1.4
    else:
        F.SCALE=1.4;im,_,m,c=mod.render(s,RAW/f'{name}.png');b=im.getbbox();assert b and b[0]>0 and b[1]>0 and b[2]<mod.CANVAS[0] and b[3]<mod.CANVAS[1],(name,b)
        own=np.array(m['owners'])[c['pid']];eye=int(np.count_nonzero(c['cov']&(own=='eye')));print(name,'visible eye pixels',eye,flush=True)
        if view!='up' and anim=='idle': assert eye>0,(name,eye)
    print(name,im.getbbox(),flush=True);return im

def panel(im,box,z):
    a=im.crop(box);return a.resize((a.width*z,a.height*z),Image.Resampling.NEAREST)
def bounds(ims,pad=6):
    bs=[i.getbbox() for i in ims];return min(b[0] for b in bs)-pad,min(b[1] for b in bs)-pad,max(b[2] for b in bs)+pad,max(b[3] for b in bs)+pad

def board(ims,labels,name,z=3,cols=2,common=False,detail=False):
    box=bounds(ims) if common else None;panels=[panel(i,(0,0,i.width,i.height) if detail else box if common else bounds([i]),z) for i in ims]
    w=max(p.width for p in panels)+18;h=max(p.height for p in panels)+38
    g=Image.new('RGB',(w*cols,h*((len(panels)+cols-1)//cols)),BG);d=ImageDraw.Draw(g);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',17 if z>1 or detail else 12)
    for k,(a,l) in enumerate(zip(panels,labels)):
        x=k%cols*w;y=k//cols*h;d.text((x+9,y+6),l,font=font,fill=FG);g.paste(a,(x+(w-a.width)//2,y+32+(h-32-a.height)//2),a)
    g.save(OUT/name)

def gif(ims,name,z=3):
    b=bounds(ims);frames=[]
    for im in ims:
        a=panel(im,b,z);g=Image.new('RGB',a.size,BG);g.paste(a,(0,0),a);frames.append(g)
    frames[0].save(OUT/name,save_all=True,append_images=frames[1:],duration=[180,95,95,105,100,180],loop=0,disposal=2,optimize=False)
    with Image.open(OUT/name) as g:assert g.n_frames==6

if __name__=='__main__':
    jobs=[(f'cobra_{v}',NATURAL,v,'idle',0,False,False) for v in VIEWS]
    jobs += [('old_battle',NATURAL,'battle','idle',0,False,True)]
    jobs += [(f'neutral_{v}','neutral',v,'idle',0,False,False) for v in ('battle','left')]
    jobs += [(f'bite_{i}',NATURAL,'battle','bite',i,False,False) for i in range(6)]
    jobs += [(f'detail_{v}_{"old" if prior else "new"}',NATURAL,v,'idle',0,True,prior) for v in ('battle','left','down') for prior in (True,False)]
    with ProcessPoolExecutor(max_workers=6) as e:ims=list(e.map(job,jobs))
    im=dict(zip((j[0] for j in jobs),ims));v=[im[f'cobra_{v}'] for v in VIEWS];labels=[LABELS[x] for x in VIEWS]
    board([im['old_battle'],v[0]],['Prior cobra','Revised cobra'],'Great_Cobra_Battle_Before_After.png',3,2,common=True)
    board(v[:2],labels[:2],'Great_Cobra_Revised_Battle_Front.png',3,2)
    board(v[2:],labels[2:],'Great_Cobra_Revised_Sides_Rear.png',3,3)
    board(v,labels,'Great_Cobra_Revised_Native.png',1,3)
    board([im[f'neutral_{x}'] for x in ('battle','left')],['Battle -25°','Left -90°'],'Great_Cobra_Revised_Neutral.png',3,2)
    board([im[f'detail_{v}_{a}'] for v in ('battle','left','down') for a in ('old','new')],[f'{LABELS[v]} / {a.title()}' for v in ('battle','left','down') for a in ('old','new')],'Great_Cobra_Head_Before_After.png',1,2,detail=True)
    gif([im[f'bite_{i}'] for i in range(6)],'Great_Cobra_Revised_Strike.gif')
