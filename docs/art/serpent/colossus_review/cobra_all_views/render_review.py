from dataclasses import replace
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import sys
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
import serpent_catalog as S
OUT=Path(__file__).resolve().parent
BG='#30383e';FG='#ecebe5'
VIEWS=[('battle','Battle -25°'),('down','Front 0°'),('left','Left -90°'),('right','Right +90°'),('up','Rear 180°')]
def job(x):
    mat,view=x;sp=S.Spec(head='cobra',material=mat,facing=view)
    im,em,m,c=S.render(sp,OUT/'raw'/f'{mat}_{view}.png');b=im.getbbox();assert b and b[0]>0 and b[1]>0 and b[2]<S.CANVAS[0] and b[3]<S.CANVAS[1];assert len(m['eyes'])==2 and not sp.attachments
    print(mat,view,b,flush=True);return im

def sheet(ims,labels,name,z=3,cols=2):
    panels=[]
    for im in ims:
        b=im.getbbox();a=im.crop((b[0]-6,b[1]-6,b[2]+6,b[3]+6));a=a.resize((a.width*z,a.height*z),Image.Resampling.NEAREST);panels.append(a)
    w=max(a.width for a in panels)+18;h=max(a.height for a in panels)+38
    im=Image.new('RGB',(w*cols,h*((len(panels)+cols-1)//cols)),BG);d=ImageDraw.Draw(im);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',17 if z>1 else 12)
    for i,(a,l) in enumerate(zip(panels,labels)):
        x=i%cols*w;y=i//cols*h;d.text((x+9,y+6),l,font=font,fill=FG);im.paste(a,(x+(w-a.width)//2,y+32+(h-32-a.height)//2),a)
    im.save(OUT/name)
if __name__=='__main__':
    mats=('snake_spectacled_cobra','neutral')
    with ProcessPoolExecutor(max_workers=5) as p:ims=list(p.map(job,[(mat,v) for mat in mats for v,_ in VIEWS]))
    ls=[l for _,l in VIEWS];natural=ims[:5];neutral=ims[5:]
    sheet(natural[:2],ls[:2],'Great_Cobra_Battle_Front.png')
    sheet(natural[2:],ls[2:],'Great_Cobra_Side_Rear.png',3,3)
    sheet(natural,ls,'Great_Cobra_Native_All_Views.png',1,3)
    sheet(neutral,ls,'Great_Cobra_Neutral_All_Views.png',2,3)
