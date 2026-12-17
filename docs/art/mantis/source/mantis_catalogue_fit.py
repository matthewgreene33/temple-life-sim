"""Cross-catalogue reference-fit candidates, art-only.
Head shapes remain approved and unchanged. Fits use real 3D cone/ellipsoid
geometry and local pose frames; no reference images needed by model().
"""
import numpy as np
import mantis_anatomy as A
import mantis_head_fit as H
from mantis_ruby_duelist_v3 import spiral_parts, scimitar_parts
from beast_mantis import v,pose,arm_angles,model as base_model
from sdf3d import C,E,rot_x,rot_y,rot_z

# x/y/z length, thickness, x/y shear, z/y shear. Candidates from two-view fits.
FITS={
 'jaw':{'hooked':(1,1.09,1.09,1.135,.045,0),'serrated':(1.09,1.26,1,1.08,0,0),'crusher':(1.305,1.305,.91,1.09,.17,0),'needle':(1.09,1,1.35,1.08,0,0),'stag':(1.18,1.26,1.215,1.44,0,0),'tusk':(1,1.18,1.305,1.215,-.18,.475),'shovel':(1.09,1.17,1.18,1.18,0,0),'crescent':(1.305,1.26,1.26,1,-.35,0),'antler_jaw':(1.35,1.43,1.395,1.71,-.045,0)},
 'antenna':{'whip':(.91,1.045,.695,1.395,0,0),'hook':(1.18,1.485,.91,1.26,0,0),'club':(1,1.09,.875,1.52,0,0),'feather':(1.18,1.35,.74,1.655,0,0),'fork':(.82,1,.965,1.745,.045,-.045),'beaded':(1,1.35,1.35,1.215,0,.35)},
 'scythe':{'saw':(1.18,1.09,1.135,1.17,0,0),'sickle':(1.395,1,1.395,1.135,0,0),'cleaver':(1.045,1.045,1.215,1,0,0),'hook':(1.395,1,1.485,1.18,0,0),'fork':(1.27,1,.91,1.135,0,-.18),'thorn':(1.18,1.135,1.045,1.305,0,0)}}

# Original eye-board swatches; each tuple is dark -> light base, pupil, accent, highlight.
# Pattern geometry still requires comparison and reapproval.
EYE_COLORS={
 'compound':('463a11 e8c23a','463a11','e8c23a','ffffff'),
 'slit':('e8c23a','1a1208','e8c23a','fffbe8'),
 'round':('e8c23a','1a1208','e8c23a','fffbe8'),
 'socket':('050304 1a0e0c','050304','1a0e0c','1a0e0c'),
 'glow':('f1da89','f1da89','f1da89','ffffff'),
 'fire':('ff7a1a ff9a2a ffb040','ff7a1a','ffb040','fff8d8'),
 'frost':('78c0ec 9ad8f8 d8f4ff','78c0ec','d8f4ff','ffffff'),
 'thunder':('ffe040 f0e870 fff6b0','ffe040','fff6b0','ffffff'),
 'mist':('b4b8c0 c4c8d0 d0d4da','b4b8c0','d0d4da','f4f6f8'),
 'jade':('0e3a26 5fd09a 8af0c0','0e3a26','8af0c0','e8fff0'),
 'ink':('08080a 141418','08080a','141418','ffffff'),
 'plague':('6a7020 9aa030 c8d040','2a1e08','c8d040','f0f4b0'),
 'ruby_slit':('921c38 c73548 f16b70','350a20','f16b70','ffc7a1'),
 'sapphire_facets':('18284c 1c4678 5c9de9','18284c','5c9de9','c8ecff'),
 'amethyst':('5a2a83 8846ad c795f1','5a2a83','c795f1','f1d8ff'),
 'ringed':('2c514c edbd5b','102725','8ed9c6','fff5cb'),
 'horizontal_pupil':('a97635 dbb469 f2d38e','211c13','dbb469','fff1cb'),
 'cross_pupil':('456751 97bba0 c7e0bc','152a22','97bba0','efffe4'),
 'spiral':('50304d bf8a57 e2b37c','50304d','fae1a2','fff3cc'),
 'opal':('9c91cf 8ccccc e4a6b9 d8e6c3','9c91cf','8ccccc','fff8e5'),
 'bloodshot':('932c39 c96a66 e5c5ae','21151d','c96a66','fff0dc'),
 'eclipse':('211e36 ce532e f6a654','100e18','f6a654','fff1a8'),
 'amber_mosaic':('583b1b b6792c e9af48','25180e','e9af48','ffedb6'),
 'star_pupil':('456288 92b9d4 f4d886','122039','f4d886','fffce0')}
def eye_palette(name):
 ramp,pupil,accent,shine=EYE_COLORS[name];colors=[tuple(bytes.fromhex(x)) for x in ramp.split()];p=np.zeros((16,3),np.uint8);p[1]=(36,28,21)
 p[2:7]=[colors[round(i*(len(colors)-1)/4)] for i in range(5)];p[7]=p[14]=tuple(bytes.fromhex(shine));p[8]=colors[-1];p[9]=p[12]=tuple(bytes.fromhex(pupil));p[13]=tuple(bytes.fromhex(accent));return p

def _deform(p,root,s,q):
 a=np.asarray(p)-root;x,y,z=a;return root+v(x*q[0]+s*q[4]*y,y*q[1],z*q[2]+q[5]*y)
def _primitive(p,tr,q,layer=None):
 name=layer or p.layer
 if p.kind=='cone':
  a,b,ra,rb=p.args;a,b=tr(a),tr(b);ra*=q;rb*=q;d=np.linalg.norm(b-a)
  if d<1e-6:return E(name,a,(max(ra,rb),)*3)
  ra=min(ra,rb+d*.98);rb=min(rb,ra+d*.98);return C(name,a,b,ra,rb,blend=p.blend)
 c,r=p.args;return E(name,tr(c),np.asarray(r)*q)
def _head_frame(anim,frame):
 shift,pitch,yaw,flick=pose(anim,frame);origin=v(0,18,-4);turn=rot_y(yaw)@rot_x(pitch)
 return origin+shift+turn@(v(0,46,14)-origin),rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55),flick

def head_parts(style,eye,jaw,antenna,anim,frame):
 p=H.head_parts(style,eye,jaw,antenna,anim,frame);center,R,flick=_head_frame(anim,frame);fit=H.FITTED[style];classic=H.FITTED['classic'];oldcenter=v(0,46,14)
 for family,choice,key in [('jaw',jaw,'mandibles'),('antenna',antenna,'antennae')]:
  if choice not in FITS[family]:continue
  q=FITS[family][choice];neutral=H.head_parts('classic',eye,jaw if family=='jaw' else 'classic',antenna if family=='antenna' else 'classic',review_gold=True)[key]
  p[key]=[]
  for pr in neutral:
   s=1 if pr.args[0][0]>=0 else -1;root=v(0,43,18) if family=='jaw' else v(0,49,15.25)
   if family=='jaw':delta=v(0,fit[8]-classic[8],fit[9]-classic[9]);mount=oldcenter+v(0,fit[8]+1.8,fit[9]-.15);Arot=np.eye(3)
   else:delta=v(s*(fit[17]-classic[17]),fit[18]-classic[18],fit[19]-classic[19]);mount=oldcenter+v(s*fit[17],fit[18],fit[19]);Arot=rot_z(s*flick)@rot_x(flick*.4)
   def tr(a):
    z=_deform(a,root,s,q)+delta;return center+R@(mount+Arot@(z-mount)-oldcenter)
   p[key].append(_primitive(pr,tr,q[3]))
 if antenna=='spiral':
  # Use the fitted tilted-loop geometry; move its root from Shield to this head.
  old=H.FITTED['shield'];prims=spiral_parts(anim,frame);p['antennae']=[]
  for pr in prims:
   a=pr.args[0];s=1 if ((a-center)@R)[0]>=0 else -1;delta=R@v(s*(fit[17]-old[17]),fit[18]-old[18],fit[19]-old[19]);p['antennae'].append(_primitive(pr,lambda a:a+delta,1.))
 return p

def blade_parts(base,style,anim,frame,s):
 if style=='scimitar':return scimitar_parts(base,anim,frame,s)
 if style not in FITS['scythe']:return A.blade_parts(base,style,anim,frame,s)
 name='arm_left' if s>0 else 'arm_right';old=base[name];q=FITS['scythe'][style];neutral=base_model(anatomy=True);source=A.blade_parts(neutral,style,'idle',0,s)[name][3:];nw=neutral[name][2].args[1];w=old[2].args[1]
 _,pitch,yaw,_=pose(anim,frame);_,_,_,angle,hook=arm_angles(anim,frame,s);R=rot_y(yaw)@rot_x(pitch)@rot_y(s*hook)@rot_x(angle)
 def tr(a):return w+R@(_deform(a,nw,s,q)-nw)
 return {name:list(old[:3])+[_primitive(pr,tr,q[3]) for pr in source]}

def model(anim='idle',frame=0,*,head='classic',eye='compound',jaw='classic',antenna='classic',scythe='classic'):
 base=base_model(anim,frame,anatomy=True);p={**base,**head_parts(head,eye,jaw,antenna,anim,frame)}
 for s in (-1,1):p.update(blade_parts(base,scythe,anim,frame,s))
 return p
