"""Head-local SDF profile replay against the original modular head review.
Symmetric skull/jaw proportion edits; original rig forward axis and eye normals
are never rotated toward a view. Ancillary anatomy untouched.
"""
from pathlib import Path
import copy, json
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from concurrent.futures import ProcessPoolExecutor
from great_cat import Model
import tiger_review as T
import animation
from identity_materials import make_thick_model
T.Model=make_thick_model(1.16)
# Matcher for geometry emitted by the head builder. 'neck' is body anatomy.
HEAD={'head','jaw','muzzle','ear','ear_inner','lid','eye','pupil','nose','nostril','upper_lip','lower_lip','mouth','upper_gum','lower_gum','tongue','upper_tooth','lower_tooth'}
# Base artists' designs: broaden/shorten Ironjaw, narrow/lengthen Razorface,
# lift Crownwarden's brow crown. Original shape is unmodified.
PROFILES={
 'original':(1.,1.,1.,0.),
 'ironjaw':(1.18,1.07,.81,0.),
 'razorface':(.88,.96,1.13,0.),
 'crownwarden':(1.02,1.14,.97,.45),
}
base=T.make_model
base_mat=T.materials
def transform_profile(s,head,R,style):
 sx,sy,sz,crown=PROFILES[style]
 if style=='original':return s
 K=1.19;S=np.diag([sx,sy,sz])
 # Narrow skull and extend nose while retaining fixed neck anchor.
 anchor=np.array([0,-.8,-6])*K
 def loc(p):return R.T@(np.asarray(p)-head)
 def warp(v):
  # symmetrical, unchanged skull-forward vector; keep anchor fixed.
  return anchor+S@(v-anchor)
 def world(p):return head+R@warp(loc(p))
 def part_ell(p,owner):
  a=loc(p['a']);p['a']=world(p['a'])
  if 'c' in p:p['c']=p['a']
  # Convert the affine-transformed ellipsoid into exact axes and radii.
  Q=R.T@np.asarray(p.get('X',np.eye(3))).reshape(3,3)
  M=S@Q@np.diag(p['b'])
  U,d,_=np.linalg.svd(M)
  if np.linalg.det(U)<0:U[:,-1]*=-1
  # Eyes and nostrils retain the original orientation, maintain pupil/lid alignment.
  if owner in {'eye','lid','pupil','nose','nostril','ear_inner'}:
   U=Q;d=np.asarray(p['b'])*np.array([sx,sy,1.0])
  p.update(b=d,X=R@U,hasx=1,c=p['a'])
  # Sculpt Crownwarden's taller brow shelf without tilting skull.
  if owner=='head' and a[1]>1.0*K and a[2]>-3.0*K:
   p['a']=p['a']+R@[0,crown*K,0];p['c']=p['a']
 def transform(p,owner):
  if p['kind']==0:part_ell(p,owner)
  else:
   p['a']=world(p['a']);p['b']=world(p['b'])
   factor=(sx*sy)**.5;p['r1']*=factor;p['r2']*=factor
  if 'blend' in p:p['blend']*=min(sx,sy,sz)**.45
 for i,owner in enumerate(s.owner):
  if owner not in HEAD:continue
  transform(s.pr[i],owner)
  for cut in s.cuts.get(i,[]):transform(cut,owner)
 for k,v in list(s.sockets.items()):
  if k=='neck_head':continue
  if k=='jaw_hinge' or k=='head_top' or k.endswith(('_eye','_ear','_horn','_mane')):
   s.sockets[k]=world(v).tolist()
 return s

def make_model(code):
 style,pose=code.split('__');s,h,R,line=base(code)
 return transform_profile(s,h,R,style),h,R,line
# Posed face pigmentation is evaluated via inverse head transform. Preserve the exact body stripe field.
def material(P,n,own,s,h,R,line,code):
 style,pose=code.split('__')
 if style=='original':return base_mat(P,n,own,s,h,R,line,code)
 scale=np.array(PROFILES[style][:3]);mask=np.isin(own,list(HEAD))
 p=P.copy();normal=n.copy();a=np.array([0,-.8,-6])*1.19
 local=(p[mask]-h)@R
 p[mask]=h+(a+(local-a)/scale)@R.T
 # The normal used for stripe placement maps back into the original head-local frame.
 nloc=(normal[mask]@R)*scale;nloc/=np.maximum(np.linalg.norm(nloc,axis=1,keepdims=True),1e-9)
 normal[mask]=nloc@R.T
 return base_mat(p,normal,own,s,h,R,line,code)
T.materials=material;T.make_model=make_model
# Use forward-facing walk rest rather than battle yaw for the orthographic views.
walk=copy.deepcopy(T.POSES['walk_rest']);walk.update(yaw=0,ik=False)
battle=copy.deepcopy(T.POSES['idle_00'])
# Keep the approved battle camera; apply known four-leg readability stagger.
# This changes only hind pose; we still compare every head on the exact same body.
for k in ('rear','hock'):
 for i,(dx,dz) in enumerate(((2,-11),(0,5))):
  x,y,z=battle[k][i];battle[k][i]=[x+dx,y,z+dz]
views=[('Front',0,24,'walk'),('Rear',180,24,'walk'),('Side',90,24,'walk'),('Battle',25,18,'battle')]
jobs=[]
for style in PROFILES:
 for pose,p in [('walk',walk),('battle',battle)]:T.POSES[style+'__'+pose]=copy.deepcopy(p)
 for v,yaw,pitch,pose in views:jobs.append((style+'__'+pose,yaw,pitch,'head_'+style+'_'+v.lower()))
# Validate the same underlying rig, primitive equality beyond head, and a single forward axis in all views.
for pose in ('walk','battle'):
 bs,bh,bR,bl=base('original__'+pose)
 for style in PROFILES:
  s,h,R,line=T.make_model(style+'__'+pose)
  assert np.allclose(h,bh) and np.array_equal(R,bR) and np.array_equal(line,bl)
  for i,o in enumerate(bs.owner):
   if o not in HEAD:
    for k,v in bs.pr[i].items():assert np.array_equal(v,s.pr[i][k]),(style,pose,i,k)
  for k,v in bs.sockets.items():
   if k not in ['head_top','jaw_hinge'] and not k.endswith(('_eye','_ear','_horn','_mane')):assert np.array_equal(v,s.sockets[k])
with ProcessPoolExecutor(max_workers=8) as e:manifest=list(e.map(T.render,jobs))
bg=(44,52,55);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',17);big=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',22)
# Four view sheet for the requested alignment fix, plus the baseline for comparison.
for style in PROFILES:
 images=[Image.open('renders/head_'+style+'_'+v.lower()+'.png').convert('RGBA') for v,_,_,_ in views]
 crops=[i.crop(i.getbbox()) for i in images];cw=max(440,max(i.width for i in crops)*3+24);ch=max(i.height for i in crops)*3+45
 board=Image.new('RGB',(cw*2,ch*2+145),bg);d=ImageDraw.Draw(board)
 for k,((v,*_),a) in enumerate(zip(views,crops)):
  x=(k%2)*cw;y=(k//2)*ch;d.text((x+12,y+8),v+' · 3×',font=font,fill='white')
  im=a.resize((a.width*3,a.height*3),Image.Resampling.NEAREST);board.paste(im,(x+(cw-im.width)//2,y+ch-8-im.height),im)
 d.text((12,ch*2+6),'Native scale · 1×',font=font,fill='white')
 for k,a in enumerate(crops):
  x=k*cw//2;board.paste(a,(x+(cw//2-a.width)//2,ch*2+120-a.height),a)
 board.save('Great_Cat_'+style.title()+'_Four_View.png')
# Heads enlarged in same three meaningful angles; rear shows skull and ear shape.
# Crop based on SDF primitive-derived head positions to avoid unrelated body.
cellw=250;cellh=250;board=Image.new('RGB',(cellw*4,cellh*4+52),bg);d=ImageDraw.Draw(board)
for j,(v,*_) in enumerate(views):d.text((j*cellw+14,12),v,font=big,fill='white')
for i,style in enumerate(PROFILES):
 for j,(v,yaw,pitch,pose) in enumerate(views):
  m,h,R,_=T.make_model(style+'__'+pose)
  rt,up,_=T.camera(yaw,pitch);cx=int(T.PIVOT[0]+T.SCALE*(h@rt));cy=int(T.PIVOT[1]-T.SCALE*(h@up))
  a=Image.open('renders/head_'+style+'_'+v.lower()+'.png').convert('RGBA').crop((cx-29,cy-25,cx+29,cy+24)).resize((232,196),Image.Resampling.NEAREST)
  x=j*cellw;y=45+i*cellh;board.paste(a,(x+9,y+20),a)
  if j==0:d.text((x+12,y+220),style.title(),font=big,fill=(248,211,154))
board.save('Great_Cat_Head_Alignment_Review.png')
Path('head_profile_manifest.json').write_text(json.dumps(manifest,indent=2))
print('PASS: original head axes, neck, non-head primitives and body sockets unchanged')
