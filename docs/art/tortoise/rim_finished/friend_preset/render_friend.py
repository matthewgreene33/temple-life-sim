from pathlib import Path
from dataclasses import replace
import sys,json
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from generate import build
from tortoise import paint as P,shell as SH,engine as E
from tortoise.plants import attach_plant
out=Path(__file__).resolve().parent
params=dict(head='loggerhead',shell='A',scutes='10',shell_material='aquamarine',neck='beta_sage',rim_profile='B3',wrinkles='ancient')
m=build(**params)
sh=replace(m['spec'].shell,keel=1.8,lkeel=0.0);m['spec']=replace(m['spec'],shell=sh);f=m['frames']['body'];m['shell']=SH.build(sh,E.lib(),f.R,f.c);SH.fit_anatomical_sockets(m['shell'],m,neck_margin=5.)
m=attach_plant(m,'ancient_sprite_tree')
for name,yaw in [('battle',-25),('side',-90)]:
 a=P.render(m,yaw,pitch=24,pivot=(150,210),size=(300,300))['rgba'];im=Image.fromarray(a);b=im.getbbox();assert b[0]>0 and b[1]>0 and b[2]<300 and b[3]<300,b
 im=im.crop((b[0]-3,b[1]-3,b[2]+3,b[3]+3));im.save(out/(name+'_native.png'));im.resize((im.width*3,im.height*3),Image.Resampling.NEAREST).save(out/(name+'.png'));print(name,b,flush=True)
(out/'preset.json').write_text(json.dumps(dict(**params,keel=1.8,lkeel=0.,shell_center_accessory='ancient_sprite_tree'),indent=2))
