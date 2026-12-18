"""Native SDF natural-tail comparisons; actual complete tortoise captures only."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from generate import build
from tortoise import paint as P
from tortoise.tails import TAILS,NATURAL_TAILS
from PIL import Image,ImageDraw,ImageFont
import numpy as np,json
OUT=Path('tail_review24'); OUT.mkdir(exist_ok=True)
VIEWS={'battle':-25,'side':-90,'rear':-145}
SPEC=dict(head='loggerhead',neck='beta_sage',legs='balanced',eyes='amber_round',wrinkles='ancient')
SIZE=(276,205); PIVOT=(138,146)
def run(job):
    k,v=job
    m=build(**SPEC,tail=k)
    r=P.render(m,VIEWS[v],size=SIZE,pivot=PIVOT)
    im=Image.fromarray(r['rgba']); im.save(OUT/f'{k}_{v}.png')
    mask=r['cap']['cov']&(r['owner']=='tail');ys,xs=np.where(mask)
    if not mask.any():
        if v!='battle': raise AssertionError((k,v,'tail fully hidden'))
        return dict(tail=k,view=v,visible=0,box=None,clipped=False)
    # Save a larger rear-body detail directly cropped from the native capture.
    box=(max(0,int(xs.min())-15),max(0,int(ys.min())-20),min(SIZE[0],int(xs.max())+16),min(SIZE[1],int(ys.max())+13))
    im.crop(box).save(OUT/f'{k}_{v}_detail.png')
    return dict(tail=k,view=v,visible=int(mask.sum()),box=box,clipped=bool(r['cap']['cov'][0,:].any() or r['cap']['cov'][-1,:].any() or r['cap']['cov'][:,0].any() or r['cap']['cov'][:,-1].any()))
def font(n):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def sheet(view,scale,filename,detail=False):
    keys=list(NATURAL_TAILS);ims=[]
    for k in keys:
        im=Image.open(OUT/f'{k}_{view}{"_detail" if detail else ""}.png').convert('RGBA')
        if not detail: im=im.crop(im.getbbox())
        ims.append(im)
    cols=2 if scale>1 else 3
    w=max(max(im.width*scale for im in ims)+14,182)
    h=max(im.height*scale for im in ims)+34
    rows=(len(keys)+cols-1)//cols
    board=Image.new('RGB',(w*cols,rows*h+38),(49,57,63));d=ImageDraw.Draw(board)
    d.text((10,8),f'NATURAL TAILS · {view.upper()} · {scale}×',font=font(16),fill='white')
    for i,(k,im) in enumerate(zip(keys,ims)):
        x=i%cols*w;y=38+i//cols*h;d.text((x+7,y+3),f'{i+1}. {TAILS[k].title}',font=font(14),fill='white')
        im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
        board.paste(im,(x+(w-im.width)//2,y+25),im)
    board.save(OUT/filename)
if __name__=='__main__':
    with ProcessPoolExecutor(max_workers=4) as pool:rows=list(pool.map(run,[(k,v) for k in NATURAL_TAILS for v in VIEWS]))
    (OUT/'metrics.json').write_text(json.dumps(rows,indent=2))
    sheet('side',3,'Natural_Tails_Side.png',True)
    sheet('rear',3,'Natural_Tails_Rear.png',True)
    sheet('battle',1,'Natural_Tails_Native.png')
    sheet('side',1,'Natural_Tails_Side_Native.png')
    print('Rendered',len(rows),'views.',flush=True)
