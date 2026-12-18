from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from generate import build
from tortoise import paint as P
import json,numpy as np,hashlib
root=Path(__file__).parent;out=root/'renders';out.mkdir(exist_ok=True)
views=[('battle',-25,24,(120,180)),('side',-90,24,(120,180)),('top',0,78,(120,120))]
validation={}
for variant,acc in [('original','ancient_wagon_tree'),('revised','ancient_sprite_tree')]:
 m=build(shell='F',scutes='10',skin_material='night',shell_material='moon_terrain',scute_texture='lunar_terrain',shell_center_accessory=acc)
 d=out/variant;d.mkdir(exist_ok=True);(d/'paths.json').write_text(json.dumps(m['plant_paths'],indent=2));validation[variant]={}
 for v,yaw,pitch,pivot in views:
  p=P.render(m,yaw,pitch=pitch,pivot=pivot,size=(240,260));c=p['cap'];a=p['rgba'];ys,xs=np.where(c['cov']);assert xs.min()>0 and ys.min()>0 and xs.max()<239 and ys.max()<259;assert np.isfinite(c['normal'][c['cov']]).all();Image.fromarray(a).save(d/(v+'.png'));validation[variant][v]={'hash':hashlib.sha256(a.tobytes()).hexdigest(),'bbox':[int(xs.min()),int(ys.min()),int(xs.max()),int(ys.max())]};print(variant,v,flush=True)
 keep=[i for i,o in enumerate(m['owner']) if o not in ('plant_trunk','plant_branch','plant_foliage')];r=dict(m,prims=[m['prims'][i] for i in keep],owner=[m['owner'][i] for i in keep]);Image.fromarray(P.render(r,0,pitch=78,pivot=(120,120),size=(240,260))['rgba']).save(d/'roots.png')
(root/'validation.json').write_text(json.dumps(validation,indent=2))
bg=(49,57,63);ink=(235,234,224);F=lambda n,b=False:ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if b else '')+'.ttf',n)
def board(fn,title,entries,crop,scale):
 w=(crop[2]-crop[0])*scale;h=(crop[3]-crop[1])*scale;im=Image.new('RGB',(w*len(entries)+24,h+78),bg);d=ImageDraw.Draw(im);d.text((12,8),title,font=F(22,True),fill=ink)
 for i,(id,v,label) in enumerate(entries):
  d.text((12+i*w,40),label,font=F(16,True),fill=ink);spr=Image.open(out/id/(v+'.png')).crop(crop).resize((w,h),Image.Resampling.NEAREST);im.paste(spr,(12+i*w,65),spr)
 im.save(root/fn)
board('battle_comparison.png','ANCIENT GROVE / FOLIAGE REVISION',[('original','battle','Before'),('revised','battle','Revised')],(15,25,225,220),2)
board('side_comparison.png','ANCIENT GROVE / SIDE',[('original','side','Before'),('revised','side','Revised')],(15,25,225,220),2)
board('root_comparison.png','ROOTS / CANOPY HIDDEN',[('original','roots','Before'),('revised','roots','Revised')],(22,28,218,220),2)
board('native.png','GAMEPLAY SCALE',[('original','battle','Before'),('revised','battle','Revised')],(0,0,240,220),1)
