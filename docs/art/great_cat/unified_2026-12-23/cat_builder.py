"""Unified Great Cat SDF art builder. Source foundations and replay kept intact.
Every Cat layer can be selected independently; species only seed affinities.
Usage: python cat_builder.py --seed 42 --views all --out renders
"""
from pathlib import Path
import copy, json, argparse, random
from functools import lru_cache
import numpy as np
from great_cat import Model,unit,rx,ry,rz
import locomotion as L
import tiger_review as T, lion_review as Lion, jaguar_review as Jag, cougar_review as Cou, cheetah_review as Che
from catalog import *
import materials as M
import guardian_accessories as G
import foo_dog_face as F
from scipy.interpolate import CubicSpline
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
DONORS={'tiger':T,'lion':Lion,'jaguar':Jag,'cougar':Cou,'cheetah':Che}
NATIVE_BUILD=T.make_model
NATIVE_MAT=T.materials
NATIVE_PAL=T.PALETTES.copy()
BASE_BATTLE=copy.deepcopy(T.POSES['tiger_00'])
HEAD=set(('head','jaw','muzzle','ear','ear_inner','lid','eye','pupil','eye_glint','nose','nostril','upper_lip','lower_lip','mouth','upper_gum','lower_gum','tongue','upper_tooth','lower_tooth','cheek_ruff'))
MANE={'mane','mane_lock','mane_highlight'}
def select(dst,src,allow):
 for i,o in enumerate(src.owner):
  if allow(o):
   new=len(dst.pr);dst.pr.append(copy.deepcopy(src.pr[i]));dst.owner.append(o)
   if i in src.cuts:dst.cuts[new]=copy.deepcopy(src.cuts[i])
 return dst
def identical_model():
 # Archived neutral tiger retains the exact old geometry and palette.
 c=Cat();p=pose(c,'idle',0);T.POSES['base_test']=p;return NATIVE_BUILD('base_test')

def _scale_walk(t,height):
 q=L.frame('walk',t)
 for key in ('S','H'):q[key]=2.65+(q[key]-2.65)*height
 for key in ('front','rear','elbow','knee','hock'):
  a=np.array(q[key],float);a[:,1]=2.65+(a[:,1]-2.65)*height;q[key]=a
 return q
@lru_cache(maxsize=8)
def _walk_links(height):
 # Derive fixed segment lengths for the selected leg proportions, then ensure
 # every phase is reachable before rendering any frame. No per-frame resizing.
 ref=_scale_walk(0,height);poses=[_scale_walk(t/120,height) for t in range(120)]
 data=[]
 for i,a in enumerate((-1,1)):
  def anchors(p):
   return np.array([a*10.2,p['S']-12.7,19.5]),np.array([a*7.8,p['H']-10.3,-25])
  sh,hip=anchors(ref);el=ref['elbow'][i];fp=ref['front'][i];k=ref['knee'][i];ho=ref['hock'][i];rp=ref['rear'][i]
  f1=np.linalg.norm(el-sh);f2=np.linalg.norm(fp-el);r1=np.linalg.norm(k-hip);r2=np.linalg.norm(ho-k);r3=np.linalg.norm(ho-rp)
  maxf=max(np.linalg.norm(p['front'][i]-anchors(p)[0]) for p in poses)+.09
  maxr=max(np.linalg.norm(p['rear'][i]+unit(p['hock'][i]-p['rear'][i])*r3-anchors(p)[1]) for p in poses)+.09
  ff=max(1.,maxf/(f1+f2));rf=max(1.,maxr/(r1+r2));data.append((f1*ff,f2*ff,r1*rf,r2*rf,r3))
 return data
def stable_walk(p,height):
 for i,a in enumerate((-1,1)):
  f1,f2,r1,r2,r3=_walk_links(height)[i]
  sh=np.array([a*10.2,p['S']-12.7,19.5]);hip=np.array([a*7.8,p['H']-10.3,-25])
  fp=np.array(p['front'][i]);rp=np.array(p['rear'][i]);target=rp+unit(np.array(p['hock'][i])-rp)*r3
  el,end=T.two_link(sh,fp,f1,f2,sh+[a*1.8,-4,-16])
  knee,ho=T.two_link(hip,target,r1,r2,np.array(p['knee'][i]))
  assert np.linalg.norm(end-fp)<.02 and np.linalg.norm(ho-target)<.02
  p['elbow'][i]=el.tolist();p['knee'][i]=knee.tolist();p['hock'][i]=ho.tolist()
def pose(c,kind='idle',t=0):
 if kind=='battle':
  p=copy.deepcopy(BASE_BATTLE)
 else:p=L.frame('idle' if kind=='detail' else kind,t)
 if kind=='detail':p.update(pitch=5,head=[0,49,40.5])
 # Base cat locomotion is unchanged for Tiger; other coordinated leg sets
 # use an affine vertical reach from the ground, maintaining planted feet.
 height=LEGS[c.legs][1]
 for key in ('S','H'):p[key]=2.65+(p[key]-2.65)*height
 for key in ('front','rear','elbow','knee','hock'):
  q=np.array(p[key],float);q[:,1]=2.65+(q[:,1]-2.65)*height;p[key]=q.tolist()
 h=np.array(p['head'],float);h[1]=2.65+(h[1]-2.65)*height
 nw,dz,dy=NECKS[c.neck];h+=[0,dy,dz];p['head']=h.tolist()
 tail,tl,tw=TAILS[c.tail]
 p.update(chest_scale=CHESTS[c.chest],waist_scale=WAISTS[c.waist],hind_scale=HINDS[c.hind],neck_width=nw,head_scale=HEADS[c.head][1],jaw_profile=c.jaw,ear_profile=c.ears,paw_width=PAWS[c.paws]/PAWS['tiger'],tail=tail,tail_length=tl,tail_width=tw,mane='none',tuft=False)
 # Battle base pose from approved renderer uses IK. The other length profiles
 # use explicit joints so the old tiger chain cannot pull their paws off-ground.
 if height!=1:
  p['ik']=False
  if kind=='walk':stable_walk(p,height)
 return p

def model_type(c):
 class LayerModel(Model):
  def ell(self,p,r,b=1.,who='hide',R=None,cut=None):
   if who in ('foreleg','hindleg'):r=np.array(r)*[LEGS[c.legs][0],1,LEGS[c.legs][0]]
   if who in ('paw','toe'):r=np.array(r)*[PAWS['tiger'],1,PAWS['tiger']]
   return super().ell(p,r,b,who,R,cut)
 return LayerModel

def affine_head(s,h,R,c):
 K=HEADS[c.head][1];scale=np.array(HEADS[c.head][2]);crown=HEADS[c.head][3]
 if np.allclose(scale,1) and not crown:return
 S=np.diag(scale);anchor=np.array([0,-.8,-6])*K
 def loc(p):return R.T@(np.array(p)-h)
 def w(p):return h+R@(anchor+S@(loc(p)-anchor))
 def warp(p,owner):
  a=loc(p['a']);p['a']=w(p['a'])
  if p['kind']==0:
   Q=R.T@np.asarray(p.get('X',np.eye(3))).reshape(3,3);U,d,_=np.linalg.svd(S@Q@np.diag(p['b']))
   if np.linalg.det(U)<0:U[:,-1]*=-1
   if owner in {'eye','lid','pupil','eye_glint','nose','nostril','ear_inner'}:
    U=Q;d=np.asarray(p['b'])*np.array([scale[0],scale[1],1.])
   p.update(b=d,X=R@U,hasx=1,c=p['a'])
   if owner=='head' and a[1]>K and a[2]>-3*K:p['a']=p['a']+R@[0,crown*K,0];p['c']=p['a']
  else:
   p['b']=w(p['b']);f=np.sqrt(scale[0]*scale[1]);p['r1']*=f;p['r2']*=f
  if 'blend' in p:p['blend']*=min(scale)**.45
 for i,o in enumerate(s.owner):
  if o in HEAD:
   warp(s.pr[i],o)
   for cut in s.cuts.get(i,[]):warp(cut,o)
 for k,v in list(s.sockets.items()):
  if k in ('jaw_hinge','head_top') or k.endswith(('_eye','_ear','_horn','_mane')):s.sockets[k]=w(v).tolist()

def eyes(s,c):
 _,a,b,glint=EYES[c.eyes]
 keep=Model()
 for i,o in enumerate(s.owner):
  if o=='eye_glint' and not glint:continue
  q=copy.deepcopy(s.pr[i])
  if o=='pupil' and q['kind']==0:q['b']=np.array(q['b'])*[a,b,1]
  j=len(keep.pr);keep.pr.append(q);keep.owner.append(o)
  if i in s.cuts:keep.cuts[j]=copy.deepcopy(s.cuts[i])
 keep.sockets=copy.deepcopy(s.sockets)
 return keep

def add_accessories(s,h,R,line,c,p):
 K=HEADS[c.head][1]
 def at(v):return h+R@(np.asarray(v)*K)
 def ell(v,r,b,o,basis=None):s.ell(at(v),np.asarray(r)*K,b*K,o,R if basis is None else R@basis)
 def cone(a,b,r1,r2,bl,o):s.cone(at(a),at(b),r1*K,r2*K,bl*K,o)
 def local_horn(side):
  root=np.array(s.sockets[side+'_horn']);sign=-1 if side=='L' else 1
  A=np.array([root,root+R@[sign*2,4,-.5]*K,root+R@[sign*3.8,7,-2]*K,root+R@[sign*3.3,10,-5]*K])
  pts=CubicSpline(range(4),A,axis=0)(np.linspace(0,3,10));rr=np.linspace(2.15,.14,len(pts))*K
  for j in range(len(pts)-1):s.cone(pts[j],pts[j+1],rr[j],rr[j+1],.26,'ornament_horn')
 if c.mane=='temple_curls':G.temple_curls(s,h,R,K)
 elif c.mane=='cascading':
  q=dict(p,mane='cascading',tuft=False);Lion.POSES['_mane']=q
  m,*_=Lion.make_model('_mane')
  f=K/1.24
  for i,o in enumerate(m.owner):
   if o not in MANE:continue
   a=copy.deepcopy(m.pr[i]);a['a']=h+(np.asarray(a['a'])-h)*f
   if a['kind']==0:a['b']=np.array(a['b'])*f;a['c']=a['a']
   else:a['b']=h+(np.asarray(a['b'])-h)*f;a['r1']*=f;a['r2']*=f
   a['blend']*=f;s.pr.append(a);s.owner.append(o)
 elif c.mane!='none':
  if c.mane=='short_crest':
   ell([0,4.6,-7.5],[6.4,5.4,8.0],.8,'mane')
   for j in range(5):
    x=(j-2)*2.2;cone([x,6.5,-4.4],[x*1.13,10-abs(j-2),-12],2.0,.2,.5,'mane_lock')
  elif c.mane=='royal_bib':
   ell([0,-5.6,-5.8],[9.3,7.6,6.9],1.0,'mane')
   for j in range(7):
    x=(j-3)*2.4;cone([x,-7,-3.5],[x*.85,-17+abs(j-3)*1.8,-6.4],2.2,.18,.45,'mane_lock')
  else:
   ell([0,2,-9],[10,7.0,9.2],.9,'mane')
   for a in (-1,1):
    for j in range(6):
     cone([a*(6+j*.55),5-j*1.2,-6-j*.4],[a*(10+j*.55),3-j*1.7,-19-j*.8],2.65-.14*j,.22,.45,'mane_lock')
 if c.cheek!='none':
  # root on real cheek surfaces; tame long tufts toward the neck.
  for a in (-1,1):
   if c.cheek=='beard':
    for j in range(3):cone([a*(1.9+j*1.5),-4.9,3.5-j*.5],[a*(1.4+j*1.3),-9.4-j*.3,.5-j],1.4,.17,.4,'cheek_ruff')
   else:
    ext={'tiger_ruff':3.0,'long_cheek':5.,'split_ruff':4.1}[c.cheek]
    for j in range(3):
     cone([a*(6.4-j*.35),-1.9-j*.93,.6-j*1.45],[a*(7.3+ext-j*.6),-4.6-j*1.5,-2.3-j*1.5],2.0-.26*j,.21,.47,'cheek_ruff')
 if c.tuft!='none':
  tip=line[-1];v=unit(tip-line[-3]);x=unit(np.cross(v,[0,1,0] if abs(v[1])<.95 else [1,0,0]));z=unit(np.cross(x,v));B=np.column_stack([x,v,z])
  w,l={'lion':(2.55,4.2),'brush':(3.45,5.4),'spear':(1.85,6.5),'fan':(3.6,3.5)}[c.tuft]
  s.ell(tip+v*.25,[w,l,w*.83],.55,'tail_tuft',B)
  for j in (-1,0,1):s.cone(tip-v*1.5,tip+v*l*1.13+x*j*w*.72,w*.61,.15,.3,'tail_tuft')
 a=c.accessories
 if a in ('foo_brows','foo_whiskers','foo_nose','foo_face','guardian_set'):
  F.sculpt(s,h,R,K,brows=a in ('foo_brows','foo_face','guardian_set'),whiskers=a in ('foo_whiskers','foo_face','guardian_set'),nose=a in ('foo_nose','foo_face','guardian_set'))
 if a in ('guardian_collar','guardian_bell','guardian_set'):G.collar(s,a!='guardian_bell',a!='guardian_collar')
 if a in ('limb_scrolls','guardian_set'):G.limb_scrolls(s)
 if a=='horns':
  for sd in 'LR':local_horn(sd)
 if a=='crown':
  top=np.array(s.sockets['head_top'])
  for j in range(-2,3):
   base=top+R@[j*2,0,-.5]*K;end=base+R@[j*.6,4.2-abs(j)*.8,-1]*K
   s.cone(base,end,1.44*K,.15*K,.27,'ornament_horn')
 if a=='dorsal_spines':
  for j in range(7):
   u=j/6.;base=(1-u)*np.array(s.sockets['withers'])+u*np.array(s.sockets['pelvis']);base[1]-=3.0+4*np.sin(u*np.pi)
   s.cone(base,base+[0,5.5+2.3*np.sin(u*np.pi),-3.7],2.0,.2,.4,'ornament_horn')
 if c.coat=='living_ink':
  # Attached SDF droplets rooted on real posed chest, jaw and belly surfaces.
  from math import sin,pi
  phase=p.get('tail_yaw',0)*pi/18
  for i,(root,depth,rr) in enumerate([(np.array(s.sockets['chest'])+[0,-2,1],5.8,.95),(np.array(s.sockets['jaw_hinge'])+R@[0,-3,7],4.0,.76),(np.array(s.sockets['L_shoulder'])+[-2,-4,0],5.3,.92),(np.array(s.sockets['R_hip'])+[2,-3,0],4.7,.86)]):
   depth=min(depth*(1+.12*sin(phase+i)),root[1]-1.0)
   if depth<2:continue
   mid=root+[0,-depth*.55,0];end=root+[.10,-depth,0]
   s.cone(root,mid,rr,rr*.44,.20,'ink_drip');s.cone(mid,end,rr*.44,rr*.65,.12,'ink_drip');s.ell(end,[rr*.74,rr*.94,rr*.74],.15,'ink_drip')
 if a=='ankle_guards':
  for sd in 'LR':
   for part,prox,dist in [('fore','elbow','carpus'),('hind','stifle','hock')]:
    aa=np.array(s.sockets[sd+'_'+prox]);bb=np.array(s.sockets[sd+'_'+dist]);v=unit(aa-bb);xx=unit(np.cross(v,[0,0,1]));zz=unit(np.cross(xx,v));B=np.column_stack([xx,v,zz])
    for off in (-.8,1.1):s.ell(bb+v*(2.3+off),[3.55,1.3,3.2],.17,'ornament_trim',B)

def assemble(c,p):
 code='_unified';T.POSES[code]=copy.deepcopy(p);old=T.Model;T.Model=model_type(c)
 try:s,h,R,line=NATIVE_BUILD(code)
 finally:T.Model=old
 species=HEADS[c.head][0]
 if species!='tiger':
  donor=DONORS[species];donor.POSES[code]=copy.deepcopy(p);other,oh,oR,_=donor.make_model(code)
  dest=Model()
  # Same order as original: body -> head -> tail. Exact donor skull shapes retained.
  select(dest,s,lambda o:o not in HEAD and o!='tail')
  select(dest,other,lambda o:o in HEAD)
  select(dest,s,lambda o:o=='tail')
  dest.sockets=copy.deepcopy(s.sockets)
  for k,v in other.sockets.items():
   if k in ('neck_head','jaw_hinge','head_top') or k.endswith(('_eye','_ear','_horn','_mane')):dest.sockets[k]=v
  s=dest
 affine_head(s,h,R,c);s=eyes(s,c)
 add_accessories(s,h,R,line,c,p)
 assert len(s.sockets)==51 and np.isfinite(s.packed()[0]['a']).all()
 return s,h,R,line

def render_job(job):
 c,kind,t,view,stem=job;code='_unified';p=pose(c,kind,t)
 # Build once, then use original GPU-first/CPU fallback SDF render.
 s,h,R,line=assemble(c,p);T.POSES[code]=p
 T.make_model=lambda key:(s,h,R,line)
 T.PALETTES=M.palette(c)
 T.materials=lambda P,n,o,s,h,R,line,key:M.paint(P,n,o,s,h,R,line,key,c)
 yaw,pitch={'battle':(25,18),'side':(90,36),'down':(0,36),'up':(180,36),'profile':(90,18),'detail':(0,8)}[view]
 T.shade_hook=lambda P,n,o,s,h,R,line,key,idx,sh,light:M.shade(P,n,o,s,h,R,line,key,idx,sh,light,c,T.camera(yaw,pitch))
 T.WRITE_CACHE=False
 try:
  yaw,pitch={'battle':(25,18),'side':(90,36),'down':(0,36),'up':(180,36),'profile':(90,18),'detail':(0,8)}[view]
  result=T.render((code,yaw,pitch,stem))
 finally:
  T.make_model=NATIVE_BUILD;T.materials=NATIVE_MAT;T.PALETTES=NATIVE_PAL
  del T.shade_hook
 return {key:result[key] for key in ('stem','backend','bbox','primitive_count')}

if __name__=='__main__':
 ap=argparse.ArgumentParser();ap.add_argument('--seed',type=int,default=42);ap.add_argument('--natural',action='store_true');ap.add_argument('--config');ap.add_argument('--views',default='all');ap.add_argument('--kind',choices=['idle','walk','battle'],default='idle');ap.add_argument('--frames',type=int,default=1);ap.add_argument('--prefix',default='cat');ap.add_argument('--workers',type=int,default=4);a=ap.parse_args()
 c=Cat(**json.loads(Path(a.config).read_text())) if a.config else random_cat(a.seed,a.natural)
 Path('renders').mkdir(exist_ok=True);Path('renders',a.prefix+'_config.json').write_text(json.dumps(c.as_dict(),indent=2))
 views=['battle','side','down','up'] if a.views=='all' else a.views.split(',')
 jobs=[(c,'battle' if v=='battle' else a.kind,i/a.frames,v,f'{a.prefix}_{v}_{i:02}') for v in views for i in range(a.frames)]
 with ProcessPoolExecutor(max_workers=a.workers) as pool:results=list(pool.map(render_job,jobs))
 Path('renders',a.prefix+'_manifest.json').write_text(json.dumps(results,indent=2))
