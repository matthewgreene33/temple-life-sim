from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import label
import numpy as np,json
import lion_idle as T
HERE=Path(__file__).parent;R=HERE/'renders'
M=json.loads((HERE/'manifest.json').read_text());BG=(73,75,72);INK=(244,232,218)
def load(i,v):return Image.open(R/f'lion_{i:02}_{v}.png' if isinstance(i,int) else R/f'lion_{i}_{v}.png').convert('RGBA')
def big(im,n):return im.resize((im.width*n,im.height*n),Image.Resampling.NEAREST)
def bbox_all(v):
 bounds=[load(i,v).getbbox() for i in [*range(T.N),'bare']]
 return (min(b[0] for b in bounds)-5,min(b[1] for b in bounds)-5,max(b[2] for b in bounds)+5,max(b[3] for b in bounds)+5)
bboxes={v:bbox_all(v) for v in ('battle','side')}
disc=Image.open(HERE/'Disciple_Battle_Ally_Native.png').convert('RGBA');disc=big(disc.crop(disc.getbbox()),2)
def frame(i,v,n,encounter=False):
 im=big(load(i,v).crop(bboxes[v]),n)
 if encounter:
  c=Image.new('RGB',(im.width+115,im.height+35),BG);c.paste(im,(105,5),im);c.paste(disc,(55,c.height-18-disc.height),disc)
 else:
  c=Image.new('RGB',im.size,BG);c.paste(im,(0,0),im)
 return c
def save_gif(arr,path):
 arr[0].save(path,save_all=True,append_images=arr[1:],duration=143,loop=0,disposal=2,optimize=False)
 with Image.open(path) as f:
  assert f.n_frames==len(arr),(path,f.n_frames,len(arr))
  for i,src in enumerate(arr):
   f.seek(i);assert np.array_equal(np.array(f.convert('RGB')),np.array(src)),(path,i)
for v,n,enc,suffix in [('battle',3,True,'Battle_3x'),('side',3,False,'Side_3x'),('battle',1,False,'Native_1x')]:
 arr=[frame(i,v,n,enc) for i in range(T.N)]
 save_gif(arr,HERE/f'Lion_Stalking_{suffix}.gif')
 if enc:arr[0].save(HERE/'Lion_Battle_3x.png')
# Keep common fixed crop and scale: one column reads well on mobile.
a,b=[frame(i,'side',3) for i in [0,'bare']]
can=Image.new('RGB',(a.width,2*(a.height+29)),BG)
d=ImageDraw.Draw(can);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',19)
for i,(im,title) in enumerate([(a,'Layered mane'),(b,'Mane off — same lion body')]):
 y=i*(a.height+29);d.text((8,y+4),title,fill=INK,font=font);can.paste(im,(0,y+29))
can.save(HERE/'Lion_Mane_Comparison_3x.png')
tests=[]
for f in M['frames']:
 m=f['stem'];im=np.array(Image.open(R/f'{m}.png'));z=np.load(R/f'{m}.npz');hit=z['hit'].astype(bool);mask=im[:,:,3]>0
 assert np.array_equal(mask,hit.sum(axis=2)>=2)
 assert label(mask,np.ones((3,3)))[1]==1, m
 assert np.isfinite(z['depth'][hit]).all() and np.isfinite(z['normal'][hit]).all()
 assert np.max(abs(np.linalg.norm(z['normal'][hit],axis=1)-1))<1e-5
 assert set(f['sockets'])==set(M['frames'][0]['sockets']) and len(f['sockets'])==51
 tests.append(dict(frame=m,connected=True,sockets=51,backend=f['backend'],bbox=f['bbox']))
a=T.T.make_model('lion_00')[0];b=T.T.make_model('lion_bare')[0]
assert a.sockets==b.sockets
(HERE/'validation.json').write_text(json.dumps(dict(frame_count=len(tests),frame_tests=tests,pose_checks=M['pose_checks'],mane_off_sockets_identical=True,crops=bboxes),indent=2))
print('PASS',len(tests),'SDF frames; all GIF frames exact; mane toggle sockets unchanged')
