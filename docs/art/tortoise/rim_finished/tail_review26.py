"""Compact wild-tail geometry and independent material study. Outputs at actual gameplay scale."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from generate import build
from tortoise import paint as P,engine
from tortoise.tails import WILD_TAILS
from PIL import Image, ImageDraw, ImageFont
import numpy as np,json
OUT=Path('tail_review26');OUT.mkdir(exist_ok=True)
OLD=Path('../Great_Tortoise_Tail_Review_25/tail_review25')
SIZE=(324,230);PIVOT=(150,160)
SPEC=dict(head='loggerhead',neck='beta_sage',legs='balanced',eyes='amber_round',wrinkles='ancient')
VIEWS={'side':-90,'battle':-25}
MATERIALS={
    'scorpion_arch':('obsidian','ruby','inherit','Obsidian tail / ruby shell'),
    'hellfork':('ruby','obsidian','inherit','Ruby tail / obsidian shell'),
    'meteor_mace':('night','lunar_stone','steel','Steel tail / lunar shell'),
    'moon_reaper':('sapphire','sapphire','inherit','Sapphire body and tail'),
    'dragon_spade':('amber','obsidian','inherit','Amber tail / obsidian shell'),
    'crystal_bloom':('amethyst','sapphire','inherit','Amethyst tail / sapphire shell'),
    'hydra_tail':('jade','jade','inherit','Jade body and tail'),
    'hellfire_torch':('garnet','obsidian','inherit','Garnet tail / obsidian shell'),
    'spirit_wisp':('aquamarine','aquamarine','inherit','Aquamarine body and tail'),
    'briar_crown':('painted','box','inherit','Natural green tail / box shell'),
}
def run(job):
    k,v,mode=job
    kw={}
    if mode=='material':
        skin,shell,tail,_=MATERIALS[k];kw=dict(skin_material=skin,shell_material=shell,tail_material=tail)
    m=build(**SPEC,tail=k,**kw)
    r=P.render(m,VIEWS[v],size=SIZE,pivot=PIVOT)
    im=Image.fromarray(r['rgba']);im.save(OUT/f'{k}_{mode}_{v}.png')
    mask=r['cap']['cov']&(r['owner']=='tail')
    ys,xs=np.where(mask)
    return dict(k=k,v=v,mode=mode,tail_pixels=len(xs),visible_reach_px=int(xs.max()-xs.min()+1) if len(xs) else 0,clipped=bool(np.any(r['cap']['cov'][0,:]) or np.any(r['cap']['cov'][-1,:]) or np.any(r['cap']['cov'][:,0]) or np.any(r['cap']['cov'][:,-1])))
def font(n):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def paste(board,im,xy):board.paste(im,xy,im)
def img(k,mode,view):
    if mode=='old':return Image.open(OLD/f'{k}_{view}.png').convert('RGBA')
    return Image.open(OUT/f'{k}_{mode}_{view}.png').convert('RGBA')
def common_box(ims):
    return (min(im.getbbox()[0] for im in ims),min(im.getbbox()[1] for im in ims),max(im.getbbox()[2] for im in ims),max(im.getbbox()[3] for im in ims))
def side_compare():
    keys=list(WILD_TAILS);ims=[img(k,m,'side') for k in keys for m in ('old','compact')]
    box=common_box(ims);w=box[2]-box[0]+14;h=box[3]-box[1]+29
    board=Image.new('RGB',(2*w,65+h*len(keys)),(49,57,63));d=ImageDraw.Draw(board)
    d.text((10,5),'WILD TAILS · SIDE · 1×',font=font(17),fill='white')
    d.text((10,35),'ORIGINAL',font=font(14),fill='white');d.text((w+10,35),'COMPACT',font=font(14),fill='white')
    for i,k in enumerate(keys):
        y=65+i*h
        d.text((7,y),f'{i+1}. {WILD_TAILS[k].title}',font=font(13),fill='white')
        for j,m in enumerate(('old','compact')):paste(board,img(k,m,'side').crop(box),(j*w+7,y+20))
    board.save(OUT/'Wild_Tails_Compact_Comparison.png')
def native_battle():
    keys=list(WILD_TAILS);ims=[img(k,'compact','battle') for k in keys];box=common_box(ims);w=max(box[2]-box[0]+14,174);h=box[3]-box[1]+32
    board=Image.new('RGB',(3*w,38+h*((len(keys)+2)//3)),(49,57,63));d=ImageDraw.Draw(board)
    d.text((10,8),'COMPACT WILD TAILS · BATTLE · 1×',font=font(16),fill='white')
    for i,k in enumerate(keys):
        x=i%3*w;y=38+i//3*h;d.text((x+7,y),f'{i+1}. {WILD_TAILS[k].title}',font=font(13),fill='white');paste(board,ims[i].crop(box),(x+7,y+20))
    board.save(OUT/'Wild_Tails_Compact_Battle.png')
def material_sheet():
    keys=list(WILD_TAILS);sidebox=common_box([img(k,'material','side') for k in keys]);battlebox=common_box([img(k,'material','battle') for k in keys]);sw=sidebox[2]-sidebox[0]+18;bw=battlebox[2]-battlebox[0]+18;h=max(sidebox[3]-sidebox[1],battlebox[3]-battlebox[1])+40
    board=Image.new('RGB',(sw+bw,42+h*len(keys)),(49,57,63));d=ImageDraw.Draw(board)
    d.text((10,8),'MATCHED MATERIALS · SIDE / BATTLE',font=font(15),fill='white')
    for i,k in enumerate(keys):
        y=42+i*h;d.text((7,y),f'{i+1}. {WILD_TAILS[k].title}',font=font(14),fill='white');d.text((7,y+17),MATERIALS[k][-1],font=font(12),fill=(212,217,221))
        paste(board,img(k,'material','side').crop(sidebox),(7,y+37));paste(board,img(k,'material','battle').crop(battlebox),(sw+7,y+37))
    board.save(OUT/'Wild_Tails_Matched_Materials.png')
if __name__=='__main__':
    jobs=[(k,v,m) for k in WILD_TAILS for v in VIEWS for m in ('compact','material')]
    with ProcessPoolExecutor(max_workers=4) as pool:rows=list(pool.map(run,jobs))
    (OUT/'metrics.json').write_text(json.dumps(rows,indent=2))
    if OLD.exists():side_compare()
    native_battle();material_sheet()
    print('Rendered',len(rows),'views; clipped',sum(r['clipped'] for r in rows),flush=True)
