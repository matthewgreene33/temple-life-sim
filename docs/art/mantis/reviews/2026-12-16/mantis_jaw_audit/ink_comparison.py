import os, sys, json
from pathlib import Path
from dataclasses import replace
os.environ['OPENBLAS_NUM_THREADS']='1';os.environ['OMP_NUM_THREADS']='1'
ROOT=Path('/mnt/data'); OUT=Path(__file__).resolve().parent
sys.path[:0]=[str(ROOT/'mantis_accessory_dev/mantis_restored'),str(ROOT)]
from mantis import generator as G, anatomy as A
import mantis_grooming_preview
from PIL import Image,ImageDraw,ImageFont
import numpy as np
cfg=json.loads((ROOT/'new_mantis_groom_4fps/roll.json').read_text())['spec']; s=G.Spec(**cfg)
old=A.HEAD['domed']['jaw_mount'];new=json.loads((OUT/'engine/mantis/data/heads.json').read_text())['domed']['jaw_mount']
views=[('Front',0),('Left',-90),('Rear',180),('25° left',-25)]; imgs={}
for label,yaw in views:
    for version,offset in [('Before',old),('After',new)]:
        A.HEAD['domed']['jaw_mount']=offset
        f=G.render(replace(s,yaw=yaw,frame=0));imgs[label,version]=f.rgb
A.HEAD['domed']['jaw_mount']=old
ref=np.array(Image.open(ROOT/'new_mantis_groom_4fps/00.png').convert('RGB'))
print('Historical first native frame exact:',np.array_equal(ref,imgs['25° left','Before']))
mask=np.any([np.any(a!=G.BG,axis=-1) for a in imgs.values()],axis=0); y,x=np.where(mask);box=(x.min()-3,y.min()-3,x.max()+4,y.max()+4);tw,th=(box[2]-box[0])*2,(box[3]-box[1])*2
cw, ch=tw+12,th+34
im=Image.new('RGB',(4*cw+16,2*ch+90),'#1f2629');d=ImageDraw.Draw(im)
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'; bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';f=ImageFont.truetype(font,17);b=ImageFont.truetype(bold,24)
d.text((8,8),'Living Ink — Domed / Hooked attachment repair',font=b,fill='white');d.text((8,42),'Original historical roll. All geometry, materials and effects except the jaw mount preserved.',font=f,fill='#bfcaca')
for i,(label,yaw) in enumerate(views):
    for j,v in enumerate(('Before','After')):
        x=8+i*cw;y=72+j*ch;d.text((x,y),f'{v} / {label}',font=f,fill='#e6c78c' if j else 'white');tile=Image.fromarray(imgs[label,v]).crop(box).resize((tw,th),Image.Resampling.NEAREST);im.paste(tile,(x,y+24))
im.save(OUT/'ink_before_after.png')
