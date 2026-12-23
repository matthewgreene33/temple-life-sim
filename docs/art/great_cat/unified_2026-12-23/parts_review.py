"""Visual smoke test of the remaining geometry option catalog."""
import dataclasses, json
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor,as_completed
from PIL import Image,ImageDraw,ImageFont
from catalog import Cat,layers
from cat_builder import render_job
OUT=Path('review');OUT.mkdir(exist_ok=True)
FIELDS=('eyes','tail','mane','cheek','tuft','accessories')
jobs=[]
for fld in FIELDS:
 for val in layers()[fld]:
  c=dataclasses.replace(Cat(),**{fld:val});v='detail' if fld=='eyes' else 'profile' if fld in ('tail','tuft') else 'battle'
  jobs.append((c,'detail' if v=='detail' else 'battle' if v=='battle' else 'idle',0,v,f'part_{fld}_{val}'))
# Living Ink geometry separately rendered; material-only sheet shows only shade on cached skin.
jobs.append((dataclasses.replace(Cat(),coat='living_ink',pattern_material='silver'),'idle',0,'profile','part_living_ink'))
results=[];errors=[]
with ProcessPoolExecutor(max_workers=6) as pool:
 fs={pool.submit(render_job,j):j for j in jobs}
 for f in as_completed(fs):
  try:results.append(f.result())
  except Exception as e:errors.append([fs[f][-1],repr(e)]);print('ERROR',errors[-1],flush=True)
(OUT/'geometry_preview_validation.json').write_text(json.dumps({'rendered':results,'errors':errors},indent=2))
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',17)
for fld in FIELDS:
 opts=layers()[fld];cols=4 if fld in ('tail','tuft') else 5;cw=225 if fld in ('tail','tuft') else 200;ch=180 if fld=='eyes' else 225
 rows=(len(opts)+cols-1)//cols;b=Image.new('RGB',(cols*cw,rows*ch),(32,33,45));d=ImageDraw.Draw(b)
 for i,val in enumerate(opts):
  x=i%cols*cw;y=i//cols*ch;d.text((x+10,y+8),val.replace('_',' '),font=font,fill='white')
  fn=Path('renders',f'part_{fld}_{val}.png')
  if not fn.exists():d.text((x+10,y+45),'RENDER FAILED',font=font,fill='salmon');continue
  im=Image.open(fn).convert('RGBA')
  if fld=='eyes':im=im.crop((131,51,165,87));scale=4
  else:im=im.crop(im.getbbox());scale=1 if fld in ('tail','tuft') else 2
  im=im.resize((im.width*scale,im.height*scale),0);b.paste(im,(x+(cw-im.width)//2,y+36+(ch-40-im.height)//2),im)
 b.save(OUT/f'Layer_{fld}.png')
print('GEOMETRY PREVIEWS',len(results),'FAILURES',len(errors),flush=True)
