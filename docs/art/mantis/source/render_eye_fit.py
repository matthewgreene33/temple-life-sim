"""Original versus fitted candidate eye review, plus four independently rendered facings."""
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
from threadpoolctl import threadpool_limits
import mantis_eye_fit as E
from fit_eye_styles import reference,mask,align,geometry,NAMES
ROOT=Path(__file__).parent;dest=ROOT/'../review/eye_fit';dest.mkdir(parents=True,exist_ok=True)
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';f=ImageFont.truetype(font,15);b=ImageFont.truetype(bold,23)
with threadpool_limits(limits=1):
    yaws=[0,90,-90,180];bases=[E.base_render(yaw=y) for y in yaws];offs=[align(reference(0,j),geometry(yaw=y))[1] for j,y in enumerate(yaws[:2])]
    allrows=[];scores=[]
    for i,name in enumerate(NAMES):
        renders=[E.render(name,y,base) for y,base in zip(yaws,bases)];refs=[];metric=[]
        for j in range(2):
            a=reference(i,j);dx,dy=offs[j];im=np.full((192,240,3),E.BG,np.uint8);im[dy:dy+a.shape[0],dx:dx+a.shape[1]]=a;refs.append(im)
            rgb,m=renders[j];s=np.s_[dy:dy+a.shape[0],dx:dx+a.shape[1]];target=mask(a);pred=m[s];metric.append((np.count_nonzero((rgb[s]==a).all(-1)&target&pred),np.count_nonzero(target|pred),np.count_nonzero(target&pred)))
        score=np.sum(metric,0);scores.append(score);allrows.append((name,refs,[x[0] for x in renders]));print(name,round(score[0]/score[1],3),round(score[2]/score[1],3),flush=True)
    # Render compact target+candidate cards at 4x native size, centered on the eyes.
    def crop(im,j):
        # each view's actual visible head bounds; fixed crops for all styles
        _,m=E.render('compound',yaws[j],bases[j]);yy,xx=np.where(m);cx=int(round((xx.min()+xx.max())/2));cy=int(round((yy.min()+yy.max())/2));return Image.fromarray(im).crop((cx-22,cy-18,cx+22,cy+20)).resize((176,152),Image.Resampling.NEAREST)
    for start in range(0,24,6):
        im=Image.new('RGB',(780,85+3*336),(32,38,42));d=ImageDraw.Draw(im);d.text((14,10),'MANTIS / EYE RECONSTRUCTION',font=b,fill=(242,240,223));d.text((14,44),'Original (top) • reconstructed (bottom) • 4× native pixels',font=f,fill=(180,193,188))
        for k,(name,refs,renders) in enumerate(allrows[start:start+6]):
            row,col=divmod(k,2);x=12+col*386;y=80+row*336;d.text((x,y),f'{chr(65+start+k)} / {name.replace("_"," ").title()}',font=f,fill=(242,240,223))
            for j in range(2):
                for z,source in enumerate([refs[j],renders[j]]):im.paste(crop(source,j),(x+j*180,y+23+z*154))
        im.save(dest/f'compare_{start//6+1}.png')
        im=Image.new('RGB',(756,75+6*181),(32,38,42));d=ImageDraw.Draw(im);d.text((14,10),'MANTIS / FITTED EYES — FOUR VIEWS',font=b,fill=(242,240,223));d.text((14,44),'Real posed SDF eyes • 4× native pixels',font=f,fill=(180,193,188))
        for k,(name,refs,renders) in enumerate(allrows[start:start+6]):
            y=75+k*181;d.text((12,y),f'{chr(65+start+k)} / {name.replace("_"," ").title()}',font=f,fill=(242,240,223))
            for j,rgb in enumerate(renders):im.paste(crop(rgb,j),(12+j*183,y+22))
        im.save(dest/f'four_{start//6+1}.png')
    total=np.sum(scores,0);print('total',total,total[0]/total[1],total[2]/total[1]);np.savez_compressed(dest/'native.npz',**{n:np.array(r) for n,_,r in allrows})
