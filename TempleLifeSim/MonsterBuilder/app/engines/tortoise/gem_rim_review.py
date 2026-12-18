from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np
from generate import build,RIMS
from tortoise import paint as P, engine as E, materials as M
import json
out=Path('/mnt/data/Gem_Rim_Review');out.mkdir(exist_ok=True)
# Same geometry and raw render buffers for each pigment override.
rows=[]; tiles=[]
for i,(r,g) in enumerate(zip(RIMS, list(M.GEMS)*2)):
    model=build(head='loggerhead',shell='A',scutes='10',shell_material=g,neck='beta_sage',rim_profile=r,wrinkles='ancient')
    c=E.capture(model,-25,pivot=(120,143),size=(240,190)); p=M.paint_selected(c,model)
    mask=c['cov']&(c['grp']==99)&M.gem_rim_mask(c,model)&~c['border']
    colors=len(np.unique(p['rgb'][mask],axis=0)); assert mask.any() and colors>=3,(r,colors)
    rows.append(dict(rim=r,gem=g,pixels=int(mask.sum()),colors=colors)); a=np.dstack([p['rgb'],p['alpha']]); im=Image.fromarray(a);box=im.getbbox();assert 0<box[0] and 0<box[1] and box[2]<240 and box[3]<190
    im=im.crop(box);im.save(out/f'{r}_{g}.png');tiles.append((r,g,im));print(r,g,colors,flush=True)
# test the selected rim-only material override, including smooth edge, marginal and blade.
from dataclasses import replace
for r in ['R0','R7','B3','B4']:
    model=build(shell='A',scutes='10',shell_material='reeves',neck='beta_sage',rim_profile=r)
    c=E.capture(model,-25,pivot=(120,143),size=(240,190)); plain=M.paint_selected(c,model)['rgb'];model['spec']=replace(model['spec'],rim_material='ruby'); gem=M.paint_selected(c,model)['rgb']; changed=(plain!=gem).any(-1);mask=c['cov']&(c['grp']==99)&M.gem_rim_mask(c,model);assert changed.any() and not (changed&~mask).any(),r
    print('override',r,int(changed.sum()),flush=True)
(out/'validation.json').write_text(json.dumps(rows,indent=2))
font=lambda n:ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
for k in range(2):
    ts=tiles[k*7:(k+1)*7];w=max(im.width for _,_,im in ts)*2+24;h=max(im.height for _,_,im in ts)*2+48;board=Image.new('RGB',(w*2,h*4+45),(49,57,63));d=ImageDraw.Draw(board);d.text((12,10),'GEM RIM MATERIAL CHECK / 2x',font=font(18),fill='#eeeeee')
    for j,(r,g,im) in enumerate(ts):
        x=j%2*w;y=45+j//2*h;d.text((x+12,y),f'{r} / {g.title()}',font=font(15),fill='#eeeeee');im=im.resize((im.width*2,im.height*2),Image.Resampling.NEAREST);board.paste(im,(x+12,y+25),im)
    board.save(out/f'rim_catalog_{k+1}.png')
