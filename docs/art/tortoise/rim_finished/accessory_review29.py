from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json,sys
from generate import build
from tortoise import paint as P
from tortoise.accessories import ACCESSORIES
OUT=Path('accessory_review29');OUT.mkdir(exist_ok=True)
VIEWS={'battle':-25,'side':-90}
SPEC=dict(head='loggerhead',neck='beta_sage',legs='balanced',eyes='black_bead',tail='blunt',wrinkles='ancient')
SIZE=(286,242);PIVOT=(143,197)
COMBOS=[('A','1','Mountain Dome · Classic'),('F','10','Long Wagon · Cobblestone'),('H','6','Broad Fortress · Titan'),('I','8','Temple Crown · Pyramids'),('J','7','Rear Bastion · Shingles')]
def run(job):
    k,v,shell,scute,material=job
    m=build(shell=shell,scutes=scute,shell_material=material,shell_center_accessory=k,**SPEC)
    r=P.render(m,VIEWS[v],size=SIZE,pivot=PIVOT)
    im=Image.fromarray(r['rgba']);tag=f'{k}_{v}_{shell}{scute}'+(f'_{material}' if material else '')
    im.save(OUT/(tag+'.png'))
    am=(r['owner']=='shell_accessory')&r['cap']['cov'];cov=r['cap']['cov']
    return dict(accessory=k,view=v,material=material,shell=shell,scutes=scute,pixels=int(am.sum()),clipped=bool(cov[0,:].any() or cov[-1,:].any() or cov[:,0].any() or cov[:,-1].any()))
def font(n):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def board(items,filename,title,scale=2,cols=2):
    ims=[Image.open(OUT/(tag+'.png')).convert('RGBA') for tag,label in items];ims=[im.crop(im.getbbox()) for im in ims]
    w=max(max(i.width*scale for i in ims)+16,178);h=max(i.height*scale for i in ims)+36
    rows=(len(ims)+cols-1)//cols
    b=Image.new('RGB',(w*cols,rows*h+38),(49,57,63));d=ImageDraw.Draw(b)
    d.text((10,8),title,font=font(16),fill='white')
    for n,(i,(_,label)) in enumerate(zip(ims,items)):
        x=n%cols*w;y=38+n//cols*h
        d.text((x+7,y+3),label,font=font(13),fill='white')
        i=i.resize((i.width*scale,i.height*scale),Image.Resampling.NEAREST);b.paste(i,(x+(w-i.width)//2,y+25),i)
    b.save(OUT/filename)
def compatibility(v):
    # Equivalent body/eye/tail/material; shell and chute pairing changes only.
    ims={(k,s,sc):Image.open(OUT/f'{k}_{v}_{s}{sc}.png').convert('RGBA') for k in ACCESSORIES for s,sc,_ in COMBOS}
    ims={k:i.crop(i.getbbox()) for k,i in ims.items()};w=max(185,max(i.width for i in ims.values())+12);h=max(i.height for i in ims.values())+12
    left=140;header=74;b=Image.new('RGB',(left+w*len(COMBOS),header+h*len(ACCESSORIES)),(49,57,63));d=ImageDraw.Draw(b)
    d.text((10,8),f'ACCESSORY FIT · {v.upper()} · NATIVE SCALE',font=font(17),fill='white')
    for j,(s,sc,n) in enumerate(COMBOS):
        x=left+w*j; parts=n.split(' · ')
        for a,txt in enumerate(parts):d.text((x+7,34+a*17),txt,font=font(13),fill='white')
    for i,(k,n) in enumerate(ACCESSORIES.items()):
        y=header+i*h;d.text((8,y+17),n,font=font(13),fill='white')
        if i>0:d.line((0,y,b.width,y),fill=(69,77,84))
        for j,(s,sc,_) in enumerate(COMBOS):
            im=ims[k,s,sc];x=left+w*j;b.paste(im,(x+(w-im.width)//2,y+h-im.height-3),im)
    b.save(OUT/f'Accessory_Fit_{v.title()}.png')
if __name__=='__main__':
    primary=[(k,v,'A','1',None) for k in ACCESSORIES for v in VIEWS]
    other=[(k,v,s,sc,None) for k in ACCESSORIES for s,sc,_ in COMBOS[1:] for v in VIEWS]
    material=[('volcano',v,s,sc,m) for m,s,sc in [('ruby','H','6'),('sapphire','F','10'),('jade','I','8'),('obsidian','J','7')] for v in VIEWS]
    rows=[]
    with ProcessPoolExecutor(max_workers=6) as pool:
        rows+=list(pool.map(run,primary))
        for v in VIEWS:
            items=[(f'{k}_{v}_A1',f'{i+1}. {n}') for i,(k,n) in enumerate(ACCESSORIES.items())]
            board(items,f'Integrated_Accessories_{v.title()}.png',f'REFINED SHELL ACCESSORIES · {v.upper()} · 2×',2,2)
            if v=='battle':board(items,'Integrated_Accessories_Native.png','REFINED SHELL ACCESSORIES · NATIVE SCALE',1,3)
        print('Primary gallery rendered',flush=True)
        rows+=list(pool.map(run,other))
        for v in VIEWS:compatibility(v)
        print('Shell and chute cross-fit galleries rendered',flush=True)
        rows+=list(pool.map(run,material))
    items=[(f'volcano_{v}_{s}{sc}_{m}',f'{m.title()} · {v}') for m,s,sc in [('ruby','H','6'),('sapphire','F','10'),('jade','I','8'),('obsidian','J','7')] for v in VIEWS]
    board(items,'Integrated_Volcano_Materials.png','VOLCANO · SHELL MATERIAL INHERITANCE · 2×',2,2)
    (OUT/'metrics.json').write_text(json.dumps(rows,indent=2))
    print(len(rows),'renders;',sum(x['clipped'] for x in rows),'clipped',flush=True)
