import json
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor,as_completed
from catalog import random_cat
from cat_builder import render_job
from PIL import Image,ImageDraw,ImageFont
OUT=Path('../deliverables')
configs={f'R{i:02}':random_cat(seed,natural) for i,(seed,natural) in enumerate([(30,True),(34,True),(45,True),(36,False),(38,False),(46,False)],1)}
jobs=[(c,'battle' if v=='battle' else 'idle',0,v,f'fresh_{k}_{v}') for k,c in configs.items() for v in ['battle','profile','down','up']]
errors=[];r=[]
with ProcessPoolExecutor(max_workers=6) as pool:
 fs={pool.submit(render_job,j):j for j in jobs}
 for f in as_completed(fs):
  try:r.append(f.result())
  except Exception as e:errors.append((fs[f][-1],str(e)));print('FAIL',errors[-1],flush=True)
assert not errors,errors
bg=(32,33,45);font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
f=ImageFont.truetype(font,22);s=ImageFont.truetype(font,16);t=ImageFont.truetype(font,18)
def crop(k,v):
 a=Image.open(f'renders/fresh_{k}_{v}.png').convert('RGBA');return a.crop(a.getbbox())
def place(board,a,cx,y,scale=1):
 if scale!=1:a=a.resize((a.width*scale,a.height*scale),0)
 board.paste(a,(cx-a.width//2,y-a.height//2),a)
for batch,name in [(list(configs)[:3],'Great_Cat_Fresh_Random_Natural.png'),(list(configs)[3:],'Great_Cat_Fresh_Random_Supernatural.png')]:
 board=Image.new('RGB',(1320,3*294+50),bg);d=ImageDraw.Draw(board)
 for label,cx in [('Battle · 2×',170),('Side · 2×',565),('Down · 1×',890),('Up · 1×',1035),('Battle · 1×',1195)]:
  d.text((cx-50,10),label,font=t,fill='white')
 for i,k in enumerate(batch):
  c=configs[k];y=50+i*294;d.text((12,y),k+'   '+c.coat.replace('_',' ').title()+' / '+c.pattern.replace('_',' ').title(),font=f,fill='white')
  d.text((13,y+29),f"Skull: {c.head} • mane: {c.mane.replace('_',' ')} • accessory: {c.accessories.replace('_',' ')} • legs: {c.legs}",font=s,fill='#b9c0cd')
  for v,cx,sc in [('battle',170,2),('profile',565,2),('down',890,1),('up',1035,1),('battle',1195,1)]:place(board,crop(k,v),cx,y+163,sc)
  if i<2:d.line((12,y+289,1308,y+289),fill=(61,62,75))
 board.save(OUT/name)
(OUT/'Great_Cat_Fresh_Random_Configs.json').write_text(json.dumps({'cats':{k:c.as_dict() for k,c in configs.items()},'renders':r},indent=2))
