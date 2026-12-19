"""Composable natural coat/marking/fur/accessory layer candidates.
All pigment fields are evaluated on actual ray-hit model coordinates. No image
inputs, screen-space paint, or hard species restrictions. Static rest poses only.
"""
import numpy as np
from dataclasses import dataclass,asdict

@dataclass(frozen=True)
class Look:
 coat:str='tawny'
 pattern:str='none'
 face:str='plain'
 fur:str='short'
 mane:str='none'
 cheek:str='none'
 tail:str='plain'

# Species-affinity preset merely supplies defaults; manual Look accepts any choice.
LOOKS={
 'Lion':Look('lion_gold','none','lion','short','full_lion','none','tuft'),
 'Tiger':Look('tiger_orange','tiger_stripes','tiger','short','none','tiger_ruff','rings'),
 'Jaguar':Look('jaguar_gold','jaguar_rosettes','jaguar','short','none','none','jaguar_bands'),
 'Cougar':Look('cougar_tawny','none','cougar','short','none','none','dark_tip'),
 'Cheetah':Look('cheetah_gold','cheetah_spots','cheetah','short','none','none','rings_tip'),
}
COATS={
 'tawny':([176,129,85],[225,204,164]),
 'lion_gold':([198,155,94],[240,218,176]),
 'tiger_orange':([217,121,42],[245,232,208]),
 'jaguar_gold':([218,166,68],[242,230,191]),
 'cougar_tawny':([177,145,108],[235,218,187]),
 'cheetah_gold':([222,174,91],[244,231,192]),
}
def unit(v):return v/np.maximum(np.linalg.norm(v),1e-8)
def smooth(a,b,x):
 t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def mix(a,b,w):
 return a*(1-w[:,None])+np.asarray(b)*w[:,None]

def accessories(s,h,q,look):
 K=q['head'];C=q['chest'];S=q['shoulder'];NK=q['neck']
 def ell(loc,rad,blend,owner,R=None):s.ell(h+np.asarray(loc)*K,np.asarray(rad)*K,blend*K,owner,R)
 # Full (not a sphere) mane: cheek curtains, swept nape, broad bib, 18 tapered locks.
 # Scale from local head socket and neck/chest proportions, preserving muzzle.
 if look.mane=='full_lion':
  breadth=max(12.0,C*1.42)/K
  ell([0,-1.2,-9.2],[breadth,12.5,12.5],2.4,'mane')
  ell([0,6.9,-11.9],[breadth*.79,7.3,10.1],2.0,'mane')
  ell([0,-9.9,-7.0],[breadth*.86,10.8,9.2],2.1,'mane')
  for side in (-1,1):
   # cheek falls, crown swept backward away from ears, ruff along shoulder blades
   for j in range(6):
    z=-2.9-j*2.65;y=1.9-j*.38+1.0*np.sin(j*1.7)
    # Long locks individually taper downward and back.
    p=h+np.array([side*(breadth*.78),y,z])*K
    tip=h+np.array([side*(breadth*.83+.9*np.sin(j*1.8)-.18*j),-12.5-2.3*np.sin(j*1.14)-.32*j,z-4.0-1.6*np.sin(j*1.32)])*K
    s.cone(p,tip,(4.2-.17*j)*K,.32*K,.96*K,'mane_lock')
   for j in range(3):
    p=h+np.array([side*(3.2+j*3.6),8.3-j*.5,-11.7])*K
    tip=h+np.array([side*(5.1+j*4.0),8.6-j*2.6,-24.0+j*1.7])*K
    s.cone(p,tip,(4.1-.35*j)*K,.62*K,.85*K,'mane_lock')
  for j in range(5):
   x=(j-2)*3.4
   p=h+np.array([x,9.3-abs(j-2)*.75,-9.3-j*.36])*K
   tip=h+np.array([x*1.13,12.6-abs(j-2)*1.65+np.sin(j*1.8),-15.0-j*.9])*K
   s.cone(p,tip,(3.15-.23*abs(j-2))*K,.32*K,.74*K,'mane_lock')
  for j in range(5):
   x=(j-2)*3.15;p=h+np.array([x,-7.0,-3.3])*K
   tip=h+np.array([x*.75,-20.8+abs(j-2)*1.65,-2.2-abs(j-2)*1.6])*K
   s.cone(p,tip,2.8*K,.36*K,.75*K,'mane_lock')
 if look.cheek=='tiger_ruff':
  for a in (-1,1):
   for j in range(3):
    p=h+np.array([a*(7.3-.5*j),-2.4-j*1.1,.8-j*1.45])*K
    tip=h+np.array([a*(11.0-.35*j),-5.0-j*1.3,-1.8-j*1.7])*K
    s.cone(p,tip,(2.35-.28*j)*K,.38*K,.5*K,'cheek_ruff')
 if look.tail=='tuft':
  ts=[p for p,o in zip(s.pr,s.owner) if o=='tail']
  tip=np.asarray(s.sockets['tail_tip']);last=ts[-2]['a'];v=unit(tip-last)
  x=unit(np.cross(v,[0,0,1]));z=unit(np.cross(x,v));R=np.column_stack([x,v,z])
  rad=q['tail_rad']
  s.ell(tip-v*rad*.65,[rad*1.22,rad*2.32,rad*1.12],.62,'tail_tuft',R)
  s.cone(tip-v*rad*.3,tip+v*rad*1.75,rad*.92,.2,.43,'tail_tuft')
  for i in (-1,1):
   s.cone(tip-v*rad*.25,tip+v*rad*1.30+i*x*rad*.65,rad*.53,.15,.35,'tail_tuft')

def noise3(P,seed=0):
 """Continuous deterministic value noise at local/rest-model coordinates."""
 i=np.floor(P).astype(np.int64);f=P-i;f=f*f*(3-2*f);out=np.zeros(len(P))
 for a in (0,1):
  for b in (0,1):
   for c in (0,1):
    p=i+[a,b,c]
    n=np.sin(p[:,0]*127.1+p[:,1]*311.7+p[:,2]*74.7+seed*17.3)*43758.5453
    out+=(n-np.floor(n))*(f[:,0] if a else 1-f[:,0])*(f[:,1] if b else 1-f[:,1])*(f[:,2] if c else 1-f[:,2])
 return out

def fur_field(P,own):
 # Hair grows predominantly toward tail on the trunk; downward along limbs,
 # diagonally across cheeks. Long mane locks use a separate, higher contrast field.
 trunk=noise3(P*np.array([1.12,1.1,.21]),11)
 limbs=noise3(P*np.array([1.0,.21,1.19]),13)
 head=noise3((P+np.column_stack([P[:,1]*.25,np.zeros(len(P)),np.zeros(len(P))]))*np.array([1.08,.59,.34]),19)
 long=noise3(P*np.array([.89,.15,.87]),31)
 leg=np.isin(own,['foreleg','hindleg','paw','toe'])
 face=np.isin(own,['head','jaw','muzzle','ear','cheek_ruff'])
 mane=np.isin(own,['mane','mane_lock','tail_tuft'])
 val=np.where(leg,limbs,np.where(face,head,trunk))
 return np.where(mane,1+(long-.5)*.34,1+(val-.5)*.17)

def dot_field(U,V,spacing,seed,rosette=False,radius=1.42):
 """Jittered hex-like local pattern. V is wrapped surface coordinate;
 actual profiles use model-local coordinates, independent of camera.
 No external spotted texture. Central spots make jaguar rosettes distinct.
 """
 row=np.floor(V/spacing).astype(int);col=np.floor(U/spacing).astype(int)
 dark=np.zeros(len(U));interior=np.zeros(len(U))
 for a in [-1,0,1]:
  for b in [-1,0,1]:
   j=row+a;i=col+b
   h=lambda o:np.mod(np.sin(i*117.13+j*37.77+seed*71.17+o*81.21)*43758.5453,1)
   cx=(i+.5+(j%2)*.32+(h(0)-.5)*.49)*spacing
   cy=(j+.5+(h(1)-.5)*.49)*spacing
   x=(U-cx);y=(V-cy);angle=h(2)*np.pi
   dx=np.cos(angle)*x+np.sin(angle)*y;dy=-np.sin(angle)*x+np.cos(angle)*y
   r=radius*(.78+.48*h(3));aspect=.78+.36*h(4)
   theta=np.arctan2(dy,dx);dist=np.sqrt((dx/r)**2+(dy/(r*aspect))**2)
   border=1+.12*np.sin(3*theta+h(5)*6.28)+.08*np.sin(5*theta+h(6)*6.28)
   if rosette:
    ring=smooth(.47,.59,dist)*(1-smooth(border-.10,border+.07,dist))
    # Broken flower-like rosettes instead of perfectly circular donuts.
    gaps=smooth(-.64,-.22,np.cos(theta*3+h(7)*6.28))
    ring*=.52+.48*gaps
    core=(1-smooth(.12,.30,dist))*smooth(.20,.60,h(8))
    dark=np.maximum(dark,np.maximum(ring,core))
    interior=np.maximum(interior,1-smooth(.55,.79,dist))
   else:dark=np.maximum(dark,1-smooth(border-.24,border+.08,dist))
 return dark,interior

def coat_color(P,n,own,s,h,q,look):
 x,y,z=P.T; head=(P-h)/q['head'];hx,hy,hz=head.T
 primary,cream=COATS[look.coat];base=np.tile(primary,(len(P),1)).astype(float)
 skin=np.isin(own,['hide','foreleg','hindleg','paw','toe','head','jaw','muzzle','ear','cheek_ruff','tail'])
 body=np.isin(own,['hide','foreleg','hindleg','paw','toe'])
 head_skin=np.isin(own,['head','jaw','muzzle','ear','cheek_ruff'])
 leg=np.isin(own,['foreleg','hindleg','paw','toe'])
 # Continuous countershade using lower-facing surfaces and chest/pelvic geometry.
 belly=smooth(.22,.80,-n[:,1])*(1-smooth(4.0,q['chest']*.98,np.abs(x)))*smooth(7,19,y)
 chest_white=smooth(14*q['span'],27*q['span'],z)*(1-smooth(q['chest_floor']+2,q['shoulder']-11,y))*(1-smooth(4,10,np.abs(x)))
 legwhite=leg*smooth(.30,.85,-np.sign(x)*n[:,0])*(1-smooth(6,24,y))
 facewhite=np.maximum(smooth(3.0,7.4,hz)*(1-smooth(-3.5,-.6,hy)),smooth(5,9,np.abs(hx))*(1-smooth(-1.5,1.5,hy)))
 fade=np.maximum.reduce([belly*.90*body,chest_white*.96*body,legwhite*.58,facewhite*head_skin])
 if look.coat=='tiger_orange':fade=np.maximum(fade,(head_skin*(smooth(-4,-1.5,-hy))*smooth(3,7,np.abs(hx)))*.9)
 if look.coat=='cougar_tawny':fade=np.maximum(fade,body*(1-smooth(q['chest_floor']-3,q['chest_floor']+6,y))*smooth(.25,.9,-n[:,1]))
 base=mix(base,cream,fade)
 # Slight dorsal tone difference follows three-dimensional height and normals.
 dorsal=smooth(.2,.85,n[:,1])*body
 base=mix(base,np.array(primary)*.83,dorsal*.36)
 tail=np.isin(own,['tail','tail_tuft'])
 root=np.asarray(s.sockets['tail_root']);tip=np.asarray(s.sockets['tail_tip'])
 tail_u=np.clip((root[2]-z)/(root[2]-tip[2]),0,1.15)
 ink=np.array([37,28,25]);dark=np.zeros(len(P))
 zrel=z/q['span'];cy=q['hip']-9
 center_y=np.interp(zrel,[-37,-25,-12,8,23,38],[cy,cy,(q['waist_floor']+q['hip'])/2,(q['chest_floor']+q['shoulder'])/2,q['shoulder']-10,q['head_y']])
 theta=np.arctan2(x,y-center_y)
 # Pattern fields: body circumference and axial coordinates; lower limbs mapped separately.
 v=theta*((q['chest']+q['pelvis'])/2);u=zrel
 lower=leg*(1-smooth(14,27,y))
 trunk=body*(1-lower)
 if look.pattern=='tiger_stripes':
  d=np.zeros(len(P))
  for j,c in enumerate(np.arange(-38,42,6.8)):
   phase=j*1.71
   yr=(y-q['chest_floor'])/(q['shoulder']-q['chest_floor'])
   # Irregular tapered vertical bands, bifurcated at shoulder, wrap over spine.
   zc=c+2.2*np.sin(theta*1.32+phase)+.9*np.sin(theta*3.8+phase)+.5*np.sin(x*.23+j)
   lower_tip=.12+.23*(.5+.5*np.sin(phase*3))
   width=(1.1+.62*(.5+.5*np.sin(phase)))*(.72+.30*smooth(lower_tip,.94,yr))
   f=(1-smooth(width*.58,width+.32,np.abs(zrel-zc)))*smooth(lower_tip-.22,lower_tip+.07,yr)
   fork=(1-smooth(.35,.82,np.abs(zrel-(zc+2.2))))*smooth(.48,.85,yr)*(1-smooth(.88,1.0,yr))*(j%3==0)
   d=np.maximum(d,np.maximum(f,fork))
  legcurve=y+.72*np.sin(z*.58)+.4*np.sin(x*.65)
  lband=1-smooth(.7,1.18,np.abs((legcurve+2.0)%6.1-3.05))
  dark=np.maximum(dark,d*trunk);dark=np.maximum(dark,lband*lower*smooth(3,6,y))
 elif look.pattern in ('jaguar_rosettes','cheetah_spots'):
  isj=look.pattern=='jaguar_rosettes'
  m,inside=dot_field(u,v,7.4 if isj else 4.95,31 if isj else 72,isj,2.70 if isj else 1.32)
  if isj:base=mix(base,np.array(primary)*.85,inside*trunk*.48)
  dark=np.maximum(dark,m*trunk)
  # Each limb uses segment-local axis and circumferential angle, so spots
  # do not stretch as a vertical stripe across a thin leg.
  lu=np.zeros(len(P));lv=np.zeros(len(P));best=np.full(len(P),np.inf)
  for side in ('L','R'):
   for kind,names in [('fore',['shoulder','elbow','carpus','forepaw']),('hind',['hip','stifle','hock','hindpaw'])]:
    coords=[np.array(s.sockets[side+'_'+name]) for name in names]
    arc=0.
    for b1,b2 in zip(coords[:-1],coords[1:]):
     axis=unit(b2-b1);length=np.linalg.norm(b2-b1)
     rel=P-b1;un=rel@axis;t=np.clip(un,0,length)
     off=rel-t[:,None]*axis;dist=np.sum(off*off,axis=1)
     transverse=unit(np.cross(axis,[0,0,1]));normal=unit(np.cross(axis,transverse))
     ang=np.arctan2(off@normal,off@transverse)
     appropriate=(own==kind+'leg')|np.isin(own,['toe','paw'])
     choose=(dist<best)&appropriate
     lu[choose]=(arc+t)[choose];lv[choose]=(ang*np.maximum(np.linalg.norm(off,axis=1),1.2))[choose];best[choose]=dist[choose]
     arc+=length
  m,_=dot_field(lu,lv,4.4 if isj else 3.85,54,False,1.18 if isj else 1.06)
  # Full leg scope; blend uppermost shoulder markings into torso.
  leg_weight=leg*(1-smooth(q['shoulder']-15,q['shoulder']-6,y))
  dark=dark*(1-leg_weight)+m*leg_weight*smooth(2.2,6,y)
 # Head markings are separate from body pattern for unrestricted combinations.
 if look.face=='tiger':
  # Crown stripes and cheeks around clean amber eyes, white cheek ruff.
  fx=np.abs(hx);cz=(hz-0.8*hy)
  cheek=1-smooth(.38,.93,np.abs((cz+1.0)%3.8-1.9))
  cheek*=smooth(5.0,7.4,fx)*(1-smooth(3.3,6.2,hy))
  forehead=1-smooth(.37,.85,np.abs((hx+np.sin(hy*.65)*.75+1.2)%3.25-1.625))
  forehead*=smooth(1.8,3.4,hy)*smooth(1,4,hz)
  dark=np.maximum(dark,head_skin*np.maximum(cheek,forehead))
  base=mix(base,cream,(own=='cheek_ruff')*.84)
 elif look.face in ('jaguar','cheetah'):
  m,_=dot_field(hz+np.sign(hx)*hx*.65,hy,3.15,18,False,.73 if look.face=='cheetah' else .90)
  dark=np.maximum(dark,head_skin*m*(1-smooth(5,8,hz))*smooth(-5,-2.7,hy))
  if look.face=='cheetah':
   # Tear stripe from inner eye down along whisker pad toward mouth.
   line_x=5.15+.34*(hy-1.0)
   near=(1-smooth(.55,1.10,np.abs(np.abs(hx)-line_x)))*smooth(-5.2,-4.0,hy)*(1-smooth(1.5,2.65,hy))*smooth(4.4,6.2,hz)
   dark=np.maximum(dark,head_skin*near)
 elif look.face=='cougar':
  # Dark whisker corners framing a cream chin; dark ear backs.
  dots=np.exp(-((np.abs(hx)-5.3)/1.9)**2-((hy+2.8)/1.25)**2-((hz-7.9)/2.1)**2)
  dark=np.maximum(dark,head_skin*dots*.89)
 # Independent tail pattern on actual tail geometry.
 rings=1-smooth(.105,.18,np.abs((tail_u*9)%1-.45))
 if look.tail in ('rings','jaguar_bands'):dark=np.maximum(dark,rings*tail*smooth(.06,.2,tail_u))
 if look.tail=='rings_tip':dark=np.maximum(dark,rings*tail*smooth(.45,.68,tail_u))
 if look.tail in ('dark_tip','rings_tip','jaguar_bands'):dark=np.maximum(dark,tail*smooth(.86,.97,tail_u))
 # Dark ear backs (not inner ear). Muzzle and nose leather remain independent.
 if look.face in ('tiger','jaguar','cougar','cheetah'):
  dark=np.maximum(dark,(own=='ear')*smooth(.12,.8,-n[:,2])*.92)
 base=mix(base,ink,np.clip(dark*skin,0,1))
 # Small white ear-back spot on tiger; leave interior cartilage distinct.
 if look.face=='tiger':
  white=(own=='ear')*smooth(.32,.75,-n[:,2])*(1-smooth(1.7,2.8,np.abs(np.abs(hx)-8.3)))*(1-smooth(.8,2.0,np.abs(hy-7.0)))
  base=mix(base,[234,220,191],white)
 # Furred material zones; muzzle stays pale but cheek stripes/tear marks must
 # remain visible, so face pale is blended only where dark field isn't present.
 muzzle=(own=='muzzle')*(1-np.clip(dark,0,1))
 base=mix(base,cream,muzzle*.90)
 base=mix(base,cream,(own=='jaw')*.68*(1-dark))
 for owner,col in {'ear_inner':[111,77,64],'lid':[44,32,24],'eye':[201,155,58],'pupil':[20,19,15],'nose':[66,44,46]}.items():base[own==owner]=col
 if look.mane=='full_lion':
  mane=np.isin(own,['mane','mane_lock'])
  # Warm lower throat, darker nape and shoulder locks, strand variation.
  mn=smooth(-17.0,9.5,hy)
  acol=mix(np.tile([75,43,27],(len(P),1)),[139,86,45],mn)
  back=smooth(-18,-3,hz);acol=mix(acol,[105,61,35],back*.34)
  base[mane]=acol[mane]
 if look.tail=='tuft':base[own=='tail_tuft']=[81,49,34]
 if look.fur=='short':
  fac=fur_field(P,own)
  base[skin|np.isin(own,['mane','mane_lock','tail_tuft'])]*=fac[skin|np.isin(own,['mane','mane_lock','tail_tuft'])][:,None]
 return np.clip(base,0,255)
