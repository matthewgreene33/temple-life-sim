from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np,json,base64
from scipy.ndimage import label
from polish_run import SPECIES,ATTACKS,N
HERE=Path(__file__).parent
P=HERE/'renders'; O=HERE/'preview'; O.mkdir(exist_ok=True)
BG=(73,75,72)
def load(stem):return Image.open(P/(stem+'.png')).convert('RGBA')
def union(ims,pad=3):
 b=[im.getbbox() for im in ims];return (max(0,min(x[0] for x in b)-pad),max(0,min(x[1] for x in b)-pad),max(x[2] for x in b)+pad,max(x[3] for x in b)+pad)
def rgb(im,b):
 im=im.crop(b);x=Image.new('RGB',im.size,BG);x.paste(im,mask=im.getchannel('A'));return x
def scaled(im,n):return im.resize((im.width*n,im.height*n),Image.Resampling.NEAREST)
disc=Image.open(HERE/'Disciple_Battle_Ally_Native.png').convert('RGBA'); disc=disc.crop(disc.getbbox())
def battle(im,b):
 cat=scaled(rgb(im,b),3)
 c=Image.new('RGB',(cat.width+115,cat.height+35),BG)
 c.paste(cat,(105,5));d=scaled(disc,2);c.paste(d,(max(0,55-d.width//2),c.height-18-d.height),d);return c
def gif(ims,path,ms):
 ims[0].save(path,save_all=True,append_images=ims[1:],duration=ms,loop=0,disposal=2,optimize=False)
 with Image.open(path) as g:
  assert g.n_frames==len(ims),(path,g.n_frames,len(ims))
  for i,orig in enumerate(ims):
   g.seek(i); assert np.array_equal(np.asarray(g.convert('RGB')),np.asarray(orig)),(path,i)
def save(im,name):im.save(O/name,optimize=True)
def idle(sp):return [load(f'{sp}_{i:02}_battle') for i in range(N)]
att={k:[load(f'{k}_{i:02}_battle') for i in range(len(v[1]))] for k,v in ATTACKS.items()}
tbox=union(idle('tiger')+sum(att.values(),[]))
for sp in SPECIES:
 st=sp.title();q=idle(sp);b=tbox if sp=='tiger' else union(q)
 gif([battle(im,b) for im in q],O/f'{st}_Battle_3x.gif',[140]*N)
 gif([rgb(im,b) for im in q],O/f'{st}_Native_1x.gif',[140]*N)
 im=load(f'{sp}_00_side');save(scaled(rgb(im,union([im])),3),f'{st}_Side_3x.png')
for act,ims in att.items():
 assert np.array_equal(np.asarray(ims[0]),np.asarray(idle('tiger')[0])) and np.array_equal(np.asarray(ims[-1]),np.asarray(idle('tiger')[0]))
 gif([battle(im,tbox) for im in ims],O/f'Tiger_{act.title()}_Battle_3x.gif',ATTACKS[act][2])
 gif([rgb(im,tbox) for im in ims],O/f'Tiger_{act.title()}_Native_1x.gif',ATTACKS[act][2])
for stem,name in [('roar_00_battle','Lion_Roar_Battle_3x.png'),('roar_00_side','Lion_Roar_Side_3x.png'),('swipe_06_side','Tiger_Swipe_Side_3x.png'),('bite_04_side','Tiger_Bite_Side_3x.png')]:
 im=load(stem);b=union([im]);save(battle(im,b) if 'battle' in stem else scaled(rgb(im,b),3),name)
# Per-species common crop, no scaling normalization in before/after.
for v in ['battle','side']:
 pairs=[(sp,Image.open(HERE/'baseline'/f'{sp}_{v}.png').convert('RGBA'),load(f'{sp}_00_{v}')) for sp in SPECIES]
 b=union([im for _,a,z in pairs for im in (a,z)]);w=2*(b[2]-b[0]);h=2*(b[3]-b[1])
 tbl=Image.new('RGB',(w*2+16,28+len(pairs)*(h+30)),BG);d=ImageDraw.Draw(tbl)
 d.text((8,7),'APPROVED BASE',fill='white');d.text((w+16,7),'POLISHED',fill='white')
 for i,(sp,a,z) in enumerate(pairs):
  y=28+i*(h+30);d.text((8,y),sp.title(),fill='white')
  tbl.paste(scaled(rgb(a,b),2),(0,y+24));tbl.paste(scaled(rgb(z,b),2),(w+16,y+24))
 save(tbl,f'Great_Cat_{v.title()}_Comparison_2x.png')
# Raw geometry verification.
manifest=json.load(open(HERE/'manifest.json'));bad=[]
for row in manifest['frames']:
 s=row['stem'];z=np.load(P/(s+'.npz'));im=load(s);mask=np.asarray(im)[:,:,3]>0
 hit=z['hit'].astype(bool);n=z['normal'][hit]
 if not np.array_equal(mask,hit.sum(2)>=2):bad.append([s,'mask'])
 if not (np.isfinite(n).all() and np.max(np.abs(np.linalg.norm(n,axis=1)-1))<1e-4):bad.append([s,'normal'])
 if label(mask,np.ones((3,3)))[1]!=1:bad.append([s,'component'])
 if len(row['sockets'])!=51:bad.append([s,'sockets'])
 if im.getbbox()!=tuple(row['bbox']):bad.append([s,'bbox'])
result=dict(frames=len(manifest['frames']),issues=bad,planted_idle=manifest['checks'],attack_endpoints='pixel-exact idle',GIFs='lossless RGB checked on every frame')
(HERE/'validation.json').write_text(json.dumps(result,indent=2));print(result)
