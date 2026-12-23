from pathlib import Path
import copy, json, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import lion_review as lion, tiger_review as tiger, cheetah_review as cheetah
from great_cat import Model, FORMS
from natural_layers import Look, COATS, coat_color, smooth, noise3
from identity_materials import SPECIES
r=random.Random(22121955)
body=r.choice(['cheetah','lion','tiger'])
pattern=r.choice([p for p in ['tiger_stripes','jaguar_rosettes','cheetah_spots'] if not p.startswith(body)])
coat=r.choice(list(COATS))
paws=r.choice([p for p in ['cheetah','lion','tiger','jaguar'] if p!=body])
mane=r.choice(['none','full_lion'])
T,code,width=SPECIES[body]
# Start from the approved animated idle pose, all four leg shapes retained and widened together.
p=copy.deepcopy(T.POSES['ambush'])
p['mane']='cascading' if mane=='full_lion' else 'none'
p['tuft']=False
# Preserve body and limb sockets. Adjust far hind foot in its ground plane,
# with IK keeping leg segment lengths; paws are separate transverse geometry.
p['ik']=True
# Stagger the two hind feet at the original camera, retaining grounded ankle height.
for k in ('rear','hock'):
 for i,(dx,dz) in enumerate(((2,-13),(0,6))):
  x,y,z=p[k][i];p[k][i]=(x+dx,y,z+dz)
T.POSES["mix"]=p
# Actual paw-size scalars from the independent approved anatomy studies.
paw_native={'lion':1.0*1.098,'tiger':1.0*1.112,'cheetah':.76*1.091,'jaguar':1.14}
paw_factor=paw_native[paws]/({'lion':1.0,'tiger':1.0,'cheetah':.76}[body])
class LayerModel(Model):
 def ell(self,pos,rad,b=1.,who='hide',R=None,cut=None):
  rad=np.asarray(rad,float)
  if who in ('foreleg','hindleg'):rad=rad*[width,1,width]
  elif who in ('paw','toe'):
   # Scale the actual toe offsets about its nearest registered paw anchor.
   feet=[np.asarray(v) for k,v in self.sockets.items() if k.endswith('paw')]
   foot=min(feet,key=lambda x:np.linalg.norm(x-pos))
   pos=foot+(np.asarray(pos)-foot)*[paw_factor,1,paw_factor]
   rad=rad*[paw_factor,1,paw_factor]
  return super().ell(pos,rad,b,who,R,cut)
T.Model=LayerModel
q=dict(FORMS[body.title()])
q.update(shoulder=p['S'],hip=p['H'],head_y=p['head'][1],head_z=p['head'][2],head={'lion':1.24,'tiger':1.19,'cheetah':.87}[body],chest_floor=p['S']-24,waist_floor=(p['S']+p['H'])/2-17)
look=Look(coat,pattern,{'tiger_stripes':'tiger','cheetah_spots':'cheetah','jaguar_rosettes':'jaguar'}[pattern],'short',mane,'none','rings_tip')
# Reuse the existing model-space pattern shader on the approved articulated anatomy.
# Render through its original indexed palette pipeline, keeping separate facial and mane zones.
import face_cleanup
T.PALETTES=np.concatenate((cheetah.PALETTES,face_cleanup.FOREHEAD[None,:,:],face_cleanup.WHISKER[None,:,:]))
primary,cream=map(np.array,COATS[coat])
# Natural colors are independent of the pattern's black pigment.
T.PALETTES[0]=np.clip(primary[None,:]*np.array([.36,.57,.78,.98,1.13,1.25])[:,None],0,255)
T.PALETTES[1]=np.clip(cream[None,:]*np.array([.30,.49,.70,.86,1.0,1.08])[:,None],0,255)
def mixed_material(P,n,own,s,head,R,line,code):
 local=(P-head)@R
 # Transform the posed head back to its own face coordinates.
 face=np.isin(own,['head','jaw','muzzle','ear','cheek_ruff'])
 pp=P.copy();nn=n.copy()
 pp[face]=head+local[face];nn[face]=n[face]@R
 oo=own.copy();oo[oo=='neck']='hide'
 c=coat_color(pp,nn,oo,s,head,q,look)
 # Discrete independently shaded natural pigment, cream and marks.
 idx=np.zeros(len(P),int)
 shade_white=(c[:,0]>primary[0]+7)&(c[:,1]>primary[1]+10)
 idx[shade_white]=1
 dark=(c[:,0]<primary[0]*.57)&(c[:,1]<primary[1]*.65)
 idx[dark]=11
 # Solid creature parts retain existing indexed non-fur material palettes.
 idx[np.isin(own,['mouth','upper_gum','lower_gum'])]=6;idx[own=='tongue']=7
 idx[np.isin(own,['upper_lip','lower_lip','nostril','lid','pupil','nose'])]=2
 idx[np.isin(own,['upper_tooth','lower_tooth','claw'])]=5
 idx[own=='ear_inner']=3;idx[own=='eye']=4
 idx[np.isin(own,['mane','mane_lock','tail_tuft'])]=8;idx[own=='mane_highlight']=9
 idx=face_cleanup.apply(idx,P,n,own,head,R,q['head'],T.POSES[code]['gape'])
 fur=(noise3(P*np.array([.85,.85,.18]),11)-.5)*.05
 # Stable lighting bands on facial fur; same microvariation as before elsewhere.
 fur[np.isin(own,face_cleanup.FACIAL_FUR)]=0.
 return idx,fur
T.materials=mixed_material
print(dict(body=body,pattern=pattern,coat=coat,paws=paws,mane=mane),flush=True)
out=Path('renders');out.mkdir(exist_ok=True)
for view,yaw in [('battle',25),('side',90)]:
 T.render(('mix',yaw,18,'mixed_'+view))
images=[Image.open(out/f'mixed_{v}.png').convert('RGBA') for v in ('battle','side')]
bg=(59,67,68); font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',18)
crop=lambda i: i.crop(i.getbbox())
b,s=map(crop,images)
width=max(b.width*3,s.width*3,550)+28
height=b.height*3+s.height*3+max(b.height,s.height)+112
board=Image.new('RGB',(width,height),bg);d=ImageDraw.Draw(board)
y=4
for title,im,scale in [('Battle angle · 3×',b,3),('Side view · 3×',s,3),('Native battle · 1×',b,1)]:
 d.text((12,y),title,font=font,fill=(237,231,205));y+=26
 im=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
 board.paste(im,((width-im.width)//2,y),im);y+=im.height+8
board.save('Great_Cat_Random_Mixed_01.png')
Path('mixed_cat_recipe.json').write_text(json.dumps(dict(seed=22121955,body=body,legs=body,paws=paws,material=coat,pattern=pattern,mane=mane),indent=2))
