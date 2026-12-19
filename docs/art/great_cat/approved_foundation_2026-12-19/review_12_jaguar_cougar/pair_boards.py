from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import label
import numpy as np,json
from pair_idle import N,SPECIES
HERE=Path(__file__).parent;R=HERE/'renders';BG=(73,75,72)
M=json.loads((HERE/'manifest.json').read_text())
def load(s,i,v):return Image.open(R/f'{s}_{i:02}_{v}.png').convert('RGBA')
def big(im,n):return im.resize((im.width*n,im.height*n),Image.Resampling.NEAREST)
def bounds(s,v):
 b=[load(s,i,v).getbbox() for i in range(N)]
 return (min(x[0] for x in b)-5,min(x[1] for x in b)-5,max(x[2] for x in b)+5,max(x[3] for x in b)+5)
disc=Image.open(HERE/'Disciple_Battle_Ally_Native.png').convert('RGBA');disc=big(disc.crop(disc.getbbox()),2)
def frames(s,v,n,enc=False):
 b=bounds(s,v);out=[]
 for i in range(N):
  im=big(load(s,i,v).crop(b),n)
  if enc:
   c=Image.new('RGB',(im.width+115,im.height+35),BG);c.paste(im,(105,5),im);c.paste(disc,(55,c.height-18-disc.height),disc)
  else:
   c=Image.new('RGB',im.size,BG);c.paste(im,(0,0),im)
  out.append(c)
 return out
def save_gif(arr,path):
 arr[0].save(path,save_all=True,append_images=arr[1:],duration=143,loop=0,disposal=2,optimize=False)
 with Image.open(path) as f:
  assert f.n_frames==len(arr)
  for i,image in enumerate(arr):
   f.seek(i);assert np.array_equal(np.array(f.convert('RGB')),np.array(image)),(path,i)
for s in SPECIES:
 for v,n,enc,suffix in [('battle',3,True,'Battle_3x'),('side',3,False,'Side_3x'),('battle',1,False,'Native_1x')]:
  arr=frames(s,v,n,enc);save_gif(arr,HERE/f'{s.title()}_Stalking_{suffix}.gif')
  if enc:arr[0].save(HERE/f'{s.title()}_Battle_3x.png')
# Same native pixel-density at identical fixed side camera and pivot. Do not normalize lengths.
keys=['lion','tiger','jaguar','cougar','cheetah']
images=[Image.open(HERE/'comparison_reference'/f'{s}_side.png').convert('RGBA') if s not in SPECIES else load(s,0,'side') for s in keys]
bb=[im.getbbox() for im in images];b=(min(q[0] for q in bb)-3,min(q[1] for q in bb)-3,max(q[2] for q in bb)+3,max(q[3] for q in bb)+3)
images=[big(im.crop(b),2) for im in images]
w,h=images[0].size;board=Image.new('RGB',(w,5*(h+20)),BG);d=ImageDraw.Draw(board);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',17)
for i,(s,im) in enumerate(zip(keys,images)):
 y=i*(h+20);d.text((7,y+1),s.title(),font=font,fill=(245,235,222));board.paste(im,(0,y+20),im)
board.save(HERE/'Great_Cat_Five_Body_Lineup_2x.png')
# Validate raw SDF hit coverage, connected silhouettes, finite depth, unit normals and sockets.
stats=[]
for f in M['frames']:
 stem=f['stem'];a=np.asarray(Image.open(R/f'{stem}.png'));z=np.load(R/f'{stem}.npz');hit=z['hit'].astype(bool);mask=a[:,:,3]>0
 assert np.array_equal(mask,hit.sum(axis=2)>=2)
 assert label(mask,np.ones((3,3)))[1]==1
 assert np.isfinite(z['depth'][hit]).all() and np.isfinite(z['normal'][hit]).all()
 assert np.max(abs(np.linalg.norm(z['normal'][hit],axis=1)-1))<1e-5
 assert set(f['sockets'])==set(M['frames'][0]['sockets']) and len(f['sockets'])==51
 stats.append(dict(frame=stem,connected=True,sockets=51,backend=f['backend']))
(HERE/'validation.json').write_text(json.dumps(dict(frames=len(stats),tests=stats,pose_checks=M['pose_checks'],all_gif_frames_exact=True),indent=2))
print('PASS',len(stats),'SDF frames and six GIFs')
