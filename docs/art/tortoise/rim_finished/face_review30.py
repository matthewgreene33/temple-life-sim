from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json
from generate import build
from tortoise import paint as P
from tortoise.face_accessories import FACE_ACCESSORIES
OUT=Path('face_review30');OUT.mkdir(exist_ok=True)
VIEWS={'battle':-25,'side':-90,'front':0}
SPEC=dict(neck='beta_sage',legs='balanced',eyes='black_bead',tail='blunt',wrinkles='ancient')
SIZE=(286,220);PIVOT=(143,167)
ALT={'dragon_whiskers':'imperial_dragon','river_barbels':'softshell','sage_beard':'giant','cheek_spines':'snapper','gill_frills':'matamata','brow_crest':'hawksbill','forehead_jewel':'siege_ram','ivory_tusks':'bighead'}
def run(job):
    k,v,h,mat,shell_accessory=job
    m=build(head=h,face_accessory=k,face_accessory_material=mat,shell_center_accessory=shell_accessory,**SPEC)
    r=P.render(m,VIEWS[v],size=SIZE,pivot=PIVOT)
    im=Image.fromarray(r['rgba']);tag=f'{k}_{v}_{h}'+('_'+mat if mat else '')
    im.save(OUT/(tag+'.png'))
    mask=r['cap']['cov']&np.isin(r['owner'],('head','jaw','eyes','beak','eyelid','face_accessory','jaw_accessory'))
    ys,xs=np.where(mask)
    box=(max(0,int(xs.min())-8),max(0,int(ys.min())-8),min(SIZE[0],int(xs.max())+9),min(SIZE[1],int(ys.max())+14))
    im.crop(box).save(OUT/f'{tag}_detail.png')
    am=r['cap']['cov']&np.isin(r['owner'],('face_accessory','jaw_accessory'));em=r['cap']['cov']&(r['owner']=='eyes');cov=r['cap']['cov']
    return dict(key=k,head=h,view=v,material=mat,accessory_pixels=int(am.sum()),eye_pixels=int(em.sum()),clipped=bool(cov[0,:].any() or cov[-1,:].any() or cov[:,0].any() or cov[:,-1].any()))
def font(n):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def board(items,filename,title,scale=3,cols=2,detail=True):
    ims=[Image.open(OUT/(tag+('_detail' if detail else '')+'.png')).convert('RGBA') for tag,label in items]
    if not detail:ims=[i.crop(i.getbbox()) for i in ims]
    w=max(max(i.width*scale for i in ims)+20,185,max(int(font(13).getlength(label))+20 for _,label in items));h=max(i.height*scale for i in ims)+35
    rows=(len(ims)+cols-1)//cols
    b=Image.new('RGB',(w*cols,rows*h+38),(49,57,63));d=ImageDraw.Draw(b)
    d.text((10,8),title,font=font(16),fill='white')
    for i,(im,(_,label)) in enumerate(zip(ims,items)):
        x=i%cols*w;y=38+i//cols*h
        d.text((x+8,y+3),label,font=font(13),fill='white')
        im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST);b.paste(im,(x+(w-im.width)//2,y+24),im)
    b.save(OUT/filename)
def main():
    rows=[]
    with ProcessPoolExecutor(max_workers=6) as pool:
        jobs=[(k,v,'loggerhead',None,None) for k in FACE_ACCESSORIES for v in ('battle','side')]
        rows+=list(pool.map(run,jobs))
        for v in ('battle','side'):
            items=[(f'{k}_{v}_loggerhead',label) for k,label in FACE_ACCESSORIES.items()]
            board(items,f'Facial_Accessories_{v.title()}.png',f'FACIAL ACCESSORIES · {v.upper()} · 4×',4,2)
            if v=='battle':board(items,'Facial_Accessories_Native.png','FACIAL ACCESSORIES · NATIVE GAMEPLAY SCALE',1,3,False)
        print('Primary gallery done',flush=True)
        rows+=list(pool.map(run,[(k,'battle',h,None,'fossil_ribs' if k=='dragon_whiskers' else 'lotus_garden' if k=='sage_beard' else None) for k,h in ALT.items()]))
        board([(f'{k}_battle_{h}',f'{FACE_ACCESSORIES[k]} · {h.replace("_"," ").title()}') for k,h in ALT.items()],'Facial_Accessories_Alternate_Heads.png','FACIAL ACCESSORIES · OTHER HEADS · 3×',3,2)
        rows+=list(pool.map(run,[(k,'battle','loggerhead',m,None) for k,m in [('dragon_whiskers','jade'),('ivory_tusks','ruby'),('brow_crest','obsidian'),('gill_frills','sapphire')]]))
        board([(f'{k}_battle_loggerhead_{m}',f'{FACE_ACCESSORIES[k]} · {m.title()}') for k,m in [('dragon_whiskers','jade'),('ivory_tusks','ruby'),('brow_crest','obsidian'),('gill_frills','sapphire')]],'Facial_Accessories_Materials.png','INDEPENDENT FACIAL MATERIALS · 3×',3,2)
    with ProcessPoolExecutor(max_workers=6) as pool:
        rows+=list(pool.map(run,[(k,'front','loggerhead',None,None) for k in FACE_ACCESSORIES]))
    board([(f'{k}_front_loggerhead',n) for k,n in FACE_ACCESSORIES.items()],'Facial_Accessories_Front.png','FACIAL ACCESSORIES · FRONT · 4×',4,2)
    (OUT/'metrics.json').write_text(json.dumps(rows,indent=2))
    print('Rendered',len(rows),'views;',sum(x['clipped'] for x in rows),'clipped',flush=True)
if __name__=='__main__':main()
