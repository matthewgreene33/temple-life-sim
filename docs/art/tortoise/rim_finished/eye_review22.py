"""Pure SDF eye review: nine head baseline and ten styles, no images synthesized outside renderer."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from generate import build
from tortoise import paint as P
from tortoise.heads import NATURAL_HEADS
from tortoise.eyes import EYES
from PIL import Image, ImageDraw, ImageFont
import numpy as np, json
OUT=Path('eye_review22');OUT.mkdir(exist_ok=True)
VIEWS={'battle':-25,'side':-90,'front':0}
def run(job):
    head,eye,view=job
    r=P.render(build(head=head,neck='beta_sage',legs='balanced',eyes=eye,wrinkles='ancient'),VIEWS[view],pivot=(120,146),size=(240,205))
    im=Image.fromarray(r['rgba']);mask=r['cap']['cov']&np.isin(r['owner'],['head','jaw','beak','eyes','eyelid']);y,x=np.where(mask)
    crop=im.crop((x.min()-3,y.min()-3,x.max()+4,y.max()+4))
    prefix=f'{head}_{eye}_{view}';im.save(OUT/f'{prefix}_full.png');crop.save(OUT/f'{prefix}_head.png')
    eye_mask=r['cap']['cov']&(r['cap']['grp']==2)
    colors=np.array([tuple(bytes.fromhex(k)) for k in EYES[eye].colors.split()])
    iris=eye_mask & np.any(np.all(r['rgb'][...,None,:]==colors,axis=-1),axis=-1)
    pupil=eye_mask & np.all(r['rgb']==(24,23,20),axis=-1)
    return dict(head=head,eye=eye,view=view,eye_pixels=int(eye_mask.sum()),iris_pixels=int(iris.sum()),dark_eye_pixels=int(pupil.sum()))
def font(n):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
def sheet(rows,views,kind,scale,filename,title):
    tilew=tileh=0
    ims={}
    for h,e,label in rows:
        for v in views:
            im=Image.open(OUT/f'{h}_{e}_{v}_{kind}.png')
            if kind=='full':im=im.crop(im.getbbox())
            ims[h,e,v]=im
            tilew=max(tilew,im.width*scale+18);tileh=max(tileh,im.height*scale+12)
    # label column, rows. native single view instead uses convenient grid
    if len(views)==1:
        cols=3 if len(rows)==9 else 2
        tilew=max(tilew,235);tileh+=25
        board=Image.new('RGB',(cols*tilew,46+((len(rows)+cols-1)//cols)*tileh),(49,57,63))
        d=ImageDraw.Draw(board);d.text((12,9),title,font=font(18),fill='white')
        for i,(h,e,label) in enumerate(rows):
            x=i%cols*tilew;y=46+i//cols*tileh
            d.text((x+8,y+2),label,font=font(13),fill='white')
            im=ims[h,e,views[0]];im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
            board.paste(im,(x+(tilew-im.width)//2,y+24),im)
    else:
        labelw=148;board=Image.new('RGB',(labelw+len(views)*tilew,65+len(rows)*tileh),(49,57,63));d=ImageDraw.Draw(board)
        d.text((10,7),title,font=font(17),fill='white')
        for i,v in enumerate(views):d.text((labelw+i*tilew+12,37),v.upper(),font=font(14),fill='#c2d0d6')
        for i,(h,e,label) in enumerate(rows):
            y=65+i*tileh;d.text((9,y+tileh//2-8),label,font=font(12),fill='white')
            if i%2==0:d.rectangle((labelw,y,board.width,y+tileh-1),fill='#343e44')
            for j,v in enumerate(views):
                im=ims[h,e,v];im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
                board.paste(im,(labelw+j*tilew+(tilew-im.width)//2,y+(tileh-im.height)//2),im)
    board.save(OUT/filename)
if __name__=='__main__':
    jobs=set((h,'amber_round',v) for h in NATURAL_HEADS for v in VIEWS)
    jobs.update(('loggerhead',e,v) for e,s in EYES.items() if s.mode=='natural' for v in ('battle','side'))
    with ProcessPoolExecutor(max_workers=4) as pool:
        results=list(pool.map(run,sorted(jobs)))
    (OUT/'metrics.json').write_text(json.dumps(results,indent=2))
    heads=[(h,'amber_round',f['title']) for h,f in NATURAL_HEADS.items()]
    styles=[('loggerhead',e,f.title) for e,f in EYES.items() if f.mode=='natural']
    # 5x enlargement, split sheets for phone readability.
    for name,view in [('Battle','battle'),('Side','side'),('Front','front')]:
        sheet(heads,[view],'head',5,f'Nine_Heads_{name}.png',f'AMBER ROUND · {name.upper()} · 5×')
    for name,view in [('Battle','battle'),('Side','side')]:
        sheet(styles,[view],'head',5,f'Ten_Natural_Eyes_{name}.png',f'NATURAL EYES · {name.upper()} · 5×')
    sheet(styles,['battle'],'full',1,'Ten_Natural_Eyes_Native.png','NATURAL EYES · GAMEPLAY SCALE · 1×')
    print(f'Complete: {len(results)} SDF renders',flush=True)
