from pathlib import Path
import sys
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
import json
import numpy as np
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import serpent_catalog as S
OUT=Path(__file__).resolve().parent
BG='#465157'
a=S.Spec(head='cobra',material='ink',eye_style='mist',horn='horns',spines=True,patterns=('belly_wide',))
def job(s):
    f=f'{s.material}_{"_".join(s.marks) or "primary"}_{s.facing}_{s.anim}_{s.frame}'
    im,em,m,c=S.render(s,OUT/'raw'/f'{f}.png')
    b=im.getbbox(); assert b and b[0]>0 and b[1]>0 and b[2]<S.CANVAS[0] and b[3]<S.CANVAS[1]
    assert len(m['eyes'])==2
    assert 'ovl_ink' in m['owners'] and 'ink_pools' in m['owners'] and 'ovl_smoke' not in m['owners']
    print(f,flush=True)
    return im
def union(ims):
    b=[im.getbbox() for im in ims]
    return (min(x[0] for x in b)-7,min(x[1] for x in b)-7,max(x[2] for x in b)+7,max(x[3] for x in b)+7)
def panel(im,box,z):
    im=im.crop(box);im=im.resize((im.width*z,im.height*z),Image.Resampling.NEAREST)
    into=Image.new('RGB',im.size,BG);into.paste(im,(0,0),im);return into
def gif(ims):
    box=union(ims);size=((box[2]-box[0])*2,(box[3]-box[1])*2+28);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',15)
    timeline=[(i,'',200) for i in range(6)]+[(6+i,'BITE',83 if i!=3 else 125) for i in range(6)]+[(0,'',450)]+[(12+i,'CRUSH',83 if i!=3 else 125) for i in range(6)]+[(0,'',650)]
    frames=[];duration=[]
    for i,label,dt in timeline:
        frame=Image.new('RGB',size,BG);frame.paste(panel(ims[i],box,2),(0,28))
        if label:ImageDraw.Draw(frame).text((size[0]//2,12),label,font=font,fill='#efede0',anchor='mm')
        frames.append(frame);duration.append(dt)
    p=OUT/'Great_Cobra_Living_Ink_Attacks.gif'
    frames[0].save(p,save_all=True,append_images=frames[1:],duration=duration,loop=0,disposal=2,optimize=False)
    with Image.open(p) as check:assert check.n_frames>=18;print('verified GIF',check.n_frames,check.size,flush=True)
def board(ims,labels,name,z):
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',16)
    panels=[panel(im,union([im]),z) for im in ims];width=sum(x.width for x in panels)+8*(len(panels)+1);height=max(x.height for x in panels)+34
    b=Image.new('RGB',(width,height),BG);d=ImageDraw.Draw(b);x=8
    for p,label in zip(panels,labels):d.text((x,8),label,font=font,fill='#efede0');b.paste(p,(x,30));x+=p.width+8
    b.save(OUT/name)
if __name__=='__main__':
    jobs=[replace(a,anim=k,frame=i) for k in ('idle','bite','crush') for i in range(6)]
    jobs += [replace(a,facing='left'),replace(a,material='stone',marks=('ink',),patterns=(),facing='battle'),replace(a,material='stone',marks=('ink',),patterns=(),facing='left')]
    with ProcessPoolExecutor(max_workers=6) as ex:ims=list(ex.map(job,jobs))
    gif(ims[:18]);board([ims[0],ims[18]],['Battle -25°','Side -90°'],'Great_Cobra_Living_Ink_Views.png',3)
    board([ims[0],ims[19]],['Living Ink','Stone + Ink'],'Great_Cobra_Living_Ink_Native.png',1)
    board([ims[19],ims[20]],['Stone + Ink / battle','Stone + Ink / side'],'Great_Cobra_Secondary_Ink.png',2)
