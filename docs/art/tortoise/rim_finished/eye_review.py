from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from generate import build
from tortoise.eyes import EYES
from tortoise import paint as P, anatomy as A
OUT=Path('eye_review');OUT.mkdir(exist_ok=True)
font=lambda n: ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
for view,yaw in [('battle',-25),('side',-90)]:
    heads=[];full=[]
    for i,(name,e) in enumerate(EYES.items()):
        m=build(head='loggerhead',neck='beta_sage',legs='balanced',eyes=name,wrinkles='ancient',shell='A',scutes='1')
        r=P.render(m,yaw,pivot=(120,146),size=(240,205));im=Image.fromarray(r['rgba']); mask=r['cap']['cov']&np.isin(r['owner'],['head','jaw','beak','eyes']); y,x=np.where(mask)
        crop=im.crop((x.min()-3,y.min()-3,x.max()+4,y.max()+4)); full.append((e.title,im.crop(im.getbbox())));heads.append((e.title,crop));im.save(OUT/f'{name}_{view}.png')
        n=(r['cap']['cov']&(r['cap']['grp']==A.EYE)&~r['cap']['border']).sum();print(view,name,n,flush=True)
    def sheet(items,scale,cols,filename):
        w=max(max(im.width for _,im in items)*scale+24,185);h=max(im.height for _,im in items)*scale+45;rows=(len(items)+cols-1)//cols
        board=Image.new('RGB',(w*cols,h*rows+35),(49,57,63));d=ImageDraw.Draw(board);d.text((10,7),f'NATURAL EYES | {view.upper()} | {scale}x',font=font(17),fill='white')
        for i,(label,im) in enumerate(items):
            x=i%cols*w;y=35+i//cols*h;d.text((x+9,y+2),f'{chr(65+i)}  {label}',font=font(14),fill='white');im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST);board.paste(im,(x+(w-im.width)//2,y+25),im)
        board.save(OUT/filename)
    sheet(heads,6,3,f'{view}_heads.png')
    if view=='battle':sheet(full,1,3,'native.png')
