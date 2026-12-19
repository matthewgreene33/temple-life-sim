from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import label
import numpy as np,json
HERE=Path(__file__).parent;R=HERE/'renders'
M=json.loads((HERE/'manifest.json').read_text());S=M['schedule'];BG=(73,75,72);INK=(244,232,218)
def load(m,i,v):return Image.open(R/f'{m}_{i:02}_{v}.png').convert('RGBA')
def big(im,n):return im.resize((im.width*n,im.height*n),Image.Resampling.NEAREST)
def bbox_all(v):
 bounds=[load(m,i,v).getbbox() for m,s in S.items() for i in range(len(s['times']))]
 return (min(b[0] for b in bounds)-5,min(b[1] for b in bounds)-5,max(b[2] for b in bounds)+5,max(b[3] for b in bounds)+5)
bboxes={v:bbox_all(v) for v in ('battle','side')}
disc=Image.open(HERE/'Disciple_Battle_Ally_Native.png').convert('RGBA');disc=big(disc.crop(disc.getbbox()),2)
def frames(m,v,n,encounter=False):
 ims=[big(load(m,i,v).crop(bboxes[v]),n) for i in range(len(S[m]['times']))]
 output=[]
 for im in ims:
  if encounter:
   # Existing disciple is a static scale marker, not a simulated opponent. Fixed placement per frame.
   c=Image.new('RGB',(im.width+115,im.height+35),BG);c.paste(im,(105,5),im);c.paste(disc,(55,c.height-18-disc.height),disc)
  else:
   c=Image.new('RGB',im.size,BG);c.paste(im,(0,0),im)
  output.append(c)
 return output
def save_gif(arr,path,durations):
 # Palette and durations retained; GIF disposal=2 to avoid stale trailing parts.
 arr[0].save(path,save_all=True,append_images=arr[1:],duration=durations,loop=0,disposal=2,optimize=False)
 with Image.open(path) as f:
  assert f.n_frames==len(arr),(path,f.n_frames,len(arr))
  for i,src in enumerate(arr):
   f.seek(i);assert np.array_equal(np.array(f.convert('RGB')),np.array(src)),(path,i)
for m,s in S.items():
 save_gif(frames(m,'battle',3,True),HERE/f'{m.title()}_Battle_3x.gif',s['ms'])
 save_gif(frames(m,'side',3,False),HERE/f'{m.title()}_Side_3x.gif',s['ms'])
 save_gif(frames(m,'battle',1,False),HERE/f'{m.title()}_Native_1x.gif',s['ms'])
# A still hit-pose sheet to inspect exactly what contacts and not rely on playback.
choices=[('idle',0,'Stalking idle'),('swipe',4,'Swipe windup'),('swipe',6,'Swipe impact'),('bite',4,'Bite open'),('bite',6,'Bite impact')]
ims=[]
for m,i,lab in choices:
 im=big(load(m,i,'battle').crop(bboxes['battle']),3);ims.append((lab,im))
cw=ims[0][1].width+18;ch=ims[0][1].height+39
b=Image.new('RGB',(cw,ch*len(ims)),BG);d=ImageDraw.Draw(b);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',20)
for j,(lab,im) in enumerate(ims):
 y=j*ch;d.text((9,y+8),lab,fill=INK,font=font);b.paste(im,(9,y+32),im)
b.save(HERE/'Combat_Motion_Keyframes_3x.png')
# Validation of every frame, fixed pivot. All contact/chain lengths checked in animation.py.
tests=[]
for f in M['frames']:
 m=f['stem'];im=np.array(Image.open(R/f'{m}.png'));z=np.load(R/f'{m}.npz');hit=z['hit'].astype(bool);mask=im[:,:,3]>0
 assert np.array_equal(mask,hit.sum(axis=2)>=2)
 assert label(mask,np.ones((3,3)))[1]==1
 assert np.isfinite(z['depth'][hit]).all() and np.isfinite(z['normal'][hit]).all()
 assert np.max(abs(np.linalg.norm(z['normal'][hit],axis=1)-1))<1e-5
 assert set(f['sockets'])==set(M['frames'][0]['sockets']) and len(f['sockets'])==51
 tests.append(dict(frame=m,connected=True,sockets=51,backend=f['backend'],bbox=f['bbox']))
# Attack must transition cleanly back to same exact pose/render.
for m in ('swipe','bite'):
 for v in ('battle','side'):
  assert np.array_equal(np.array(load(m,0,v)),np.array(load(m,len(S[m]['times'])-1,v))), (m,v,'endpoints')
  assert np.array_equal(np.array(load(m,0,v)),np.array(load('idle',0,v))), (m,v,'idle transition')
(HERE/'validation.json').write_text(json.dumps(dict(frame_count=len(tests),frame_tests=tests,pose_checks=M['pose_checks'],exact_attack_loop_endpoints=True,exact_idle_start_pose=True,crops=bboxes),indent=2))
print('PASS',len(tests),'frames; attacks match idle start at both ends; all GIF frames verified')
