from pathlib import Path
import json, numpy as np
from PIL import Image
from generate import build
from tortoise import engine as E, materials as M, anatomy as A
from dataclasses import replace
OUT=Path(__file__).parent.parent
params=dict(body='A',legs='stiltwalker',head='pignose',neck='beta_sage',shell='F',scutes='7',rim_profile='R9',skin_material='sapphire',shell_material='ruby',claws='crescent',claw_material='darkness',wrinkles='ancient')
m=build(**params); (OUT/'preset.json').write_text(json.dumps(params,indent=2))
for view,yaw in [('battle',-25),('side',-90)]:
 c=E.capture(m,yaw,size=(280,240),pivot=(140,168)); p=M.paint_selected(c,m)
 mask=c['cov']&(c['grp']==A.CLAW)
 # Test material-only override isolation from skin and shell, using identical captured geometry.
 base=M.paint_selected(c,dict(m,spec=replace(m['spec'],claw_material=None)))
 diff=(p['rgb']!=base['rgb']).any(-1)
 assert diff.any() and not (diff&~mask).any()
 im=Image.fromarray(np.dstack([p['rgb'],p['alpha']])); b=im.getbbox(); assert b[0]>0 and b[1]>0 and b[2]<280 and b[3]<240
 im=im.crop((b[0]-3,b[1]-3,b[2]+3,b[3]+3));im.save(OUT/f'{view}_native.png'); im=im.resize((im.width*3,im.height*3),Image.Resampling.NEAREST); bg=Image.new('RGBA',im.size,(49,57,63,255));bg.alpha_composite(im);bg.convert('RGB').save(OUT/f'{view}.png')
 print(view,'visible claw pixels',mask.sum(),'changed',diff.sum(),flush=True)
