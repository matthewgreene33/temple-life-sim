import os,sys,json
from pathlib import Path
from dataclasses import replace
os.environ['OPENBLAS_NUM_THREADS']='1';os.environ['OMP_NUM_THREADS']='1'
sys.path.insert(0,'/mnt/data/mantis_accessory_dev/mantis_restored')
from mantis import generator as G
from generate import roll
from PIL import Image,ImageDraw,ImageFont
import numpy as np
from threadpoolctl import threadpool_limits
record=json.loads(Path('/mnt/data/new_mantis_groom_4fps/roll.json').read_text()); cfg=record['spec']; seed=record['seed']
for key in ['overlays','accessories','remove']:
    cfg[key]=tuple(cfg[key])
spec=G.Spec(**cfg)
assert all(getattr(roll(seed),k)==getattr(spec,k) for k in ('body','head','jaw','antenna','scythe','eyes','material','overlays','accessories'))
spec=replace(spec,anim='idle',frame=0)
folder=Path('/mnt/data/ink_mantis_stills');folder.mkdir(exist_ok=True)
imgs=[]
with threadpool_limits(limits=1):
    for label,yaw in G.FACINGS.items():
        f=G.render(replace(spec,yaw=yaw)); Image.fromarray(G.rgba(f)).save(folder/f'{label}.png'); imgs.append((label, f.rgb)); print(label,flush=True)
# Shared pixel crop for consistent scaling and pivot across all four facings.
mask=np.any([np.any(a!=G.BG,axis=-1) for _,a in imgs],axis=0); yy,xx=np.where(mask)
box=(max(0,xx.min()-5),max(0,yy.min()-5),min(G.W,xx.max()+6),min(G.H,yy.max()+6))
tw=(box[2]-box[0])*3; th=(box[3]-box[1])*3
pw=max(tw+20,360); ph=th+50; w=2*pw+36; h=120+2*ph+24
board=Image.new('RGB',(w,h),(31,38,41)); d=ImageDraw.Draw(board)
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'; bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
d.text((12,10),'MANTIS / LIVING INK',font=ImageFont.truetype(bold,29),fill=(245,241,222))
d.text((12,50),'Thousand-Eyed overlay • arched body • domed head • opal eyes',font=ImageFont.truetype(font,17),fill=(196,208,204))
d.text((12,75),'Hooked mandibles • classic antennae • thorn scythes • petal frills',font=ImageFont.truetype(font,17),fill=(196,208,204))
d.text((12,98),f'Seed {seed} • standard idle pose • 3× native pixels',font=ImageFont.truetype(font,15),fill=(196,208,204))
for i,(label,a) in enumerate(imgs):
    x=12+(i%2)*(pw+12); y=124+(i//2)*(ph+8)
    d.rounded_rectangle((x,y,x+pw-1,y+ph-1),radius=9,fill=tuple(G.BG))
    d.text((x+12,y+8),label.title(),font=ImageFont.truetype(bold,20),fill=(245,241,222))
    tile=Image.fromarray(a).crop(box).resize((tw,th),Image.Resampling.NEAREST);board.paste(tile,(x+(pw-tw)//2,y+38))
board.save('/mnt/data/living_ink_mantis_four_directions.png')
print('saved',board.size,flush=True)
