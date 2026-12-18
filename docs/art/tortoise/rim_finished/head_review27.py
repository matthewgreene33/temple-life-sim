from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from generate import build
from tortoise import paint as P
from tortoise.fantasy_heads import FANTASY_HEADS
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json
OUT=Path('head_review27');OUT.mkdir(exist_ok=True)
VIEWS={'battle':-25,'side':-90,'front':0}
SPEC=dict(neck='beta_sage',legs='balanced',eyes='black_bead',wrinkles='ancient',tail='blunt')
SIZE=(286,220);PIVOT=(145,160)
def run(job):
    k,v=job
    m=build(head=k,**SPEC)
    r=P.render(m,VIEWS[v],size=SIZE,pivot=PIVOT)
    im=Image.fromarray(r['rgba']);im.save(OUT/f'{k}_{v}.png')
    mask=r['cap']['cov']&np.isin(r['owner'],('head','jaw','eyes','beak','eyelid'))
    ys,xs=np.where(mask)
    em=r['cap']['cov']&(r['owner']=='eyes')
    box=(max(0,int(xs.min())-8),max(0,int(ys.min())-8),min(SIZE[0],int(xs.max())+9),min(SIZE[1],int(ys.max())+17))
    im.crop(box).save(OUT/f'{k}_{v}_detail.png')
    return dict(head=k,view=v,eye_pixels=int(em.sum()),clipped=bool(r['cap']['cov'][0,:].any() or r['cap']['cov'][-1,:].any() or r['cap']['cov'][:,0].any() or r['cap']['cov'][:,-1].any()))
def font(n):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def sheet(view,scale,filename,detail=False):
    keys=list(FANTASY_HEADS);ims=[]
    for k in keys:
        im=Image.open(OUT/f'{k}_{view}{"_detail" if detail else ""}.png').convert('RGBA')
        if not detail:im=im.crop(im.getbbox())
        ims.append(im)
    cols=2 if scale>1 else 3
    w=max(max(im.width*scale for im in ims)+14,185)
    h=max(im.height*scale for im in ims)+30
    rows=(len(keys)+cols-1)//cols
    board=Image.new('RGB',(w*cols,rows*h+38),(49,57,63));d=ImageDraw.Draw(board)
    d.text((10,8),f'SUPERNATURAL HEADS · {view.upper()} · {scale}×',font=font(16),fill='white')
    for i,(k,im) in enumerate(zip(keys,ims)):
        x=i%cols*w;y=38+i//cols*h;d.text((x+7,y+3),f'{i+1}. {FANTASY_HEADS[k]["title"]}',font=font(14),fill='white')
        im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
        board.paste(im,(x+(w-im.width)//2,y+23),im)
    board.save(OUT/filename)
if __name__=='__main__':
    with ProcessPoolExecutor(max_workers=4) as pool:rows=list(pool.map(run,[(k,v) for k in FANTASY_HEADS for v in VIEWS]))
    (OUT/'metrics.json').write_text(json.dumps(rows,indent=2))
    sheet('battle',3,'Supernatural_Heads_Battle.png',True)
    sheet('side',3,'Supernatural_Heads_Side.png',True)
    sheet('front',3,'Supernatural_Heads_Front.png',True)
    sheet('battle',1,'Supernatural_Heads_Native.png')
    sheet('side',1,'Supernatural_Heads_Side_Native.png')
    print('Rendered',len(rows),'views; clipped',sum(x['clipped'] for x in rows))
