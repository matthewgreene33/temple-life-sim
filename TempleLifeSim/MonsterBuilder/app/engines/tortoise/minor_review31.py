from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json
from generate import build
from tortoise import paint as P
from tortoise.minor_shell import MINOR_SHELL
OUT=Path('minor_review31');OUT.mkdir(exist_ok=True)
SPEC=dict(head='loggerhead',neck='beta_sage',legs='balanced',eyes='black_bead',tail='blunt',wrinkles='ancient')
VIEWS={'battle':-25,'side':-90}
SIZE=(286,242);PIVOT=(143,197)
ALT={'velvet_moss':('F','10','jade','fossil_ribs'),
     'silver_lichen':('I','8','obsidian','standing_stones'),
     'creeping_ivy':('J','7','coin','crystal_outcrop'),
     'wildflower_meadow':('H','6','lunar_stone','lotus_garden'),
     'shelf_fungi':('B','0','terrapin','volcano'),
     'gem_inclusions':('G','4','sapphire','coral_reef'),
     'golden_veins':('E','9','obsidian','ancient_grove')}
def run(job):
    k,v,s,sc,mat,major,tag=job
    m=build(shell=s,scutes=sc,shell_material=mat,shell_center_accessory=major,minor_shell_accessory=k,**SPEC)
    r=P.render(m,VIEWS[v],size=SIZE,pivot=PIVOT)
    im=Image.fromarray(r['rgba']);im.save(OUT/(tag+'.png'))
    cov=r['cap']['cov'];sh=cov&np.isin(r['owner'],('shell','minor_shell','shell_accessory','plant_foliage','plant_branch','plant_trunk','plant_root'));ys,xs=np.where(sh)
    im.crop((max(0,xs.min()-8),max(0,ys.min()-7),min(SIZE[0],xs.max()+9),min(SIZE[1],ys.max()+10))).save(OUT/(tag+'_detail.png'))
    return dict(minor=k,view=v,shell=s,scutes=sc,material=mat,major=major,anchors=len(m.get('minor_shell_anchors',[])),minor_pixels=int((cov&(r['owner']=='minor_shell')).sum()),clipped=bool(cov[0,:].any() or cov[-1,:].any() or cov[:,0].any() or cov[:,-1].any()))
def font(n):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def board(items,filename,title,scale=2,cols=2,detail=False):
    ims=[Image.open(OUT/(tag+('_detail' if detail else '')+'.png')).convert('RGBA') for tag,label in items]
    if not detail:ims=[im.crop(im.getbbox()) for im in ims]
    labels=[lab.split(' · ') for _,lab in items]
    w=max(max(i.width*scale for i in ims)+18,185,max(int(font(13).getlength(line))+18 for lab in labels for line in lab))
    h=max(i.height*scale for i in ims)+51;rows=(len(ims)+cols-1)//cols
    b=Image.new('RGB',(w*cols,rows*h+37),(49,57,63));d=ImageDraw.Draw(b);d.text((10,8),title,font=font(16),fill='white')
    for i,(im,lab) in enumerate(zip(ims,labels)):
        x=i%cols*w;y=37+i//cols*h
        for j,line in enumerate(lab):d.text((x+8,y+2+j*16),line,font=font(13),fill='white')
        im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST);b.paste(im,(x+(w-im.width)//2,y+36),im)
    b.save(OUT/filename)
def main():
    rows=[];keys=['none',*MINOR_SHELL]
    with ProcessPoolExecutor(max_workers=6) as pool:
        rows+=list(pool.map(run,[(k,v,'A','1',None,None,f'{k}_{v}') for k in keys for v in VIEWS]))
        for v in VIEWS:
            items=[(f'{k}_{v}',MINOR_SHELL.get(k,'Unadorned Shell')) for k in keys]
            board(items,f'Minor_Shell_{v.title()}.png',f'MINOR SHELL ACCESSORIES · {v.upper()} · 2×',2,2)
            if v=='battle':board(items,'Minor_Shell_Native.png','MINOR SHELL ACCESSORIES · NATIVE SCALE',1,3)
        print('Primary gallery ready',flush=True)
        rows+=list(pool.map(run,[(k,v,*a,f'{k}_{v}_combo') for k,a in ALT.items() for v in VIEWS]))
        for v in VIEWS:
            items=[(f'{k}_{v}_combo',MINOR_SHELL[k]+' · '+a[3].replace('_',' ').title()) for k,a in ALT.items()]
            board(items,f'Minor_Shell_Combined_{v.title()}.png',f'MINOR + MAJOR ACCESSORIES · {v.upper()} · 2×',2,2)
    (OUT/'metrics.json').write_text(json.dumps(rows,indent=2))
    print(len(rows),'views;',sum(r['clipped'] for r in rows),'clipped',flush=True)
if __name__=='__main__':main()
