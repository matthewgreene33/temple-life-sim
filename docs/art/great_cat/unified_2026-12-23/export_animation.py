"""Build 24-frame loop with exact average 8 FPS, fixed crop, no filtering.
Example: python export_animation.py --name N04 --view down --motion walk
Uses saved random configs; --name Tiger retrieves original approved tiger.
"""
import argparse,json
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
from catalog import Cat
import cat_builder as B
ap=argparse.ArgumentParser();ap.add_argument('--name',default='Tiger');ap.add_argument('--view',choices=['down','profile','side','up','battle'],default='down');ap.add_argument('--motion',choices=['walk','idle'],default='walk');ap.add_argument('--scale',type=int,default=2);ap.add_argument('--workers',type=int,default=5);a=ap.parse_args()
cfg=json.loads(Path('review/random_configs.json').read_text());c=Cat(**cfg[a.name])
if a.view=='battle':raise SystemExit('Movement animation uses side/down/up; battle pose is a separate action.')
prefix=f'animation_{a.name}_{a.motion}_{a.view}'
jobs=[(c,a.motion,i/24,a.view,f'{prefix}_{i:02}') for i in range(24)]
with ProcessPoolExecutor(max_workers=a.workers) as pool:list(pool.map(B.render_job,jobs))
ims=[Image.open(f'renders/{prefix}_{i:02}.png').convert('RGBA') for i in range(24)]
bbox=(min(im.getbbox()[0] for im in ims)-2,min(im.getbbox()[1] for im in ims)-2,max(im.getbbox()[2] for im in ims)+2,max(im.getbbox()[3] for im in ims)+2)
frames=[]
for im in ims:
 im=im.crop(bbox);f=Image.new('RGB',im.size,(32,33,45));f.paste(im,(0,0),im);f=f.resize((f.width*a.scale,f.height*a.scale),0);frames.append(f)
path=Path('review',prefix+'_8fps.gif');frames[0].save(path,save_all=True,append_images=frames[1:],duration=[120,130]*12,loop=0,disposal=2,optimize=False)
im=Image.open(path);assert im.n_frames==24 and sum((im.seek(i),im.info['duration'])[1] for i in range(24))==3000
print(path)
