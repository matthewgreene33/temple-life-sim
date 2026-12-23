"""Great Cat predator study; all creature geometry rendered through shared SDF marcher.
Actual disciple is a composite of existing project's native indexed layers.
"""
from pathlib import Path
import ctypes as ct, json, math, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.interpolate import CubicSpline
from scipy.ndimage import label
from great_cat import Model,unit,rx,ry,rz
from jaw_profiles import shape as jaw_shape
from ear_profiles import sculpt as sculpt_ear
from natural_layers import smooth,noise3
import serpent_gpu
from surface_polish import light_samples
HERE=Path(__file__).parent
W,H=296,180; PIVOT=(148,134); SCALE=1.4
# shoulder height, hip height, skull height, skull z, head pitch, yaw, actual foot xyz and elbow/hock targets
# Each static pose re-articulates the shared geometry and socket names.
POSES={
 # Raised pelvis with lowered (but broad) shoulders and a head lifted into an actual roar.
 'raised_roar':dict(S=37,H=49,head=(0,42.5,36),pitch=-24,yaw=-17,gape=44,front=[(-14,2.65,34),(13,2.65,28)],rear=[(-10,2.65,-30),(10,2.65,-36)],elbow=[(-12,13,15),(12,15,16)],knee=[(-10,25,-17),(10,24,-21)],hock=[(-11,10,-32),(11,11,-36)],tail=4),
 # Spring-loaded, with chin low and front paws set well out in front.
 'ambush':dict(S=34,H=46,head=(0,29,40.5),pitch=-3,yaw=-12,gape=0,front=[(-14,2.65,37),(13,2.65,28)],rear=[(-10,2.65,-29),(10,2.65,-33)],elbow=[(-13,12,15),(12,13,13)],knee=[(-10,21,-15),(10,22,-19)],hock=[(-11,9,-32),(11,10,-35)],tail=5),
 # Upright roar, both shoulders and jaw raised. Strong, braced limbs instead of a walk stance.
 'high_roar':dict(S=49,H=45,head=(0,49,34.5),pitch=-23,yaw=-20,gape=41,front=[(-14,2.65,25),(12,2.65,24)],rear=[(-10,2.65,-31),(10,2.65,-35)],elbow=[(-12,24,18),(11,24,18)],knee=[(-10,24,-18),(10,23,-20)],hock=[(-11,10,-34),(11,10,-37)],tail=6),
 # Same new body in a relatively straight, walking-ready rest frame for shape comparison.
 'walk_rest':dict(S=49,H=44,head=(0,43,36.5),pitch=2,yaw=-8,gape=0,front=[(-11,2.65,26),(10,2.65,18)],rear=[(-9,2.65,-30),(9,2.65,-23)],elbow=[(-10,23,18),(10,24,20)],knee=[(-9,23,-18),(9,23,-17)],hock=[(-10,10,-32),(9,10,-28)],tail=0),
}
def two_link(start,target,L1,L2,pole):
    start,target,pole=np.array(start,float),np.array(target,float),np.array(pole,float)
    delta=target-start;length=np.linalg.norm(delta);axis=unit(delta)
    distance=np.clip(length,abs(L1-L2)+.04,L1+L2-.04)
    target=start+axis*distance
    along=(L1*L1-L2*L2+distance*distance)/(2*distance)
    bend=np.sqrt(max(0,L1*L1-along*along))
    normal=pole-start;normal=normal-axis*np.dot(normal,axis)
    if np.linalg.norm(normal)<.001:
      normal=np.array([0.,0.,-1.]);normal-=axis*np.dot(normal,axis)
    return start+axis*along+unit(normal)*bend,target
def make_model(code):
 p=POSES[code];s=Model();S,H=p['S'],p['H'];head=np.array(p['head'],float);R=ry(p['yaw'])@rx(p['pitch']);C=12.1;K=p.get("head_scale",1.19)
 chest=np.array(p.get("chest_scale",[1,1,1]));waist=np.array(p.get("waist_scale",[1,1,1]));hind=np.array(p.get("hind_scale",[1,1,1]));neck=p.get("neck_width",1.)
 fo=np.array(p.get('front_shift',[0,0,0]),float);ho=np.array(p.get('rear_shift',[0,0,0]),float)
 def shift(z):
  u=np.clip((z+25)/45,0,1);return ho*(1-u)+fo*u
 def body(loc):return np.asarray(loc,float)+shift(loc[2])
 ref=POSES['ambush']
 # Broad thorax, visibly narrower lumbar, raised pelvis articulated separately.
 slope=np.degrees(np.arctan2(H-S,42.0))
 s.ell(body([0,S-12,4]),np.array([C,12.0,19.5])*chest,2.6,'hide',rx(slope*.70-4))
 s.ell(body([0,(S+H)*.5-8.5,-11]),np.array([7.9,8.0,15.7])*waist,2.9,'hide',rx(slope*.80+5))
 s.ell(body([0,H-9.5,-26]),np.array([10.8,10.4,12.7])*hind,2.7,'hide',rx(-10))
 s.ell(body([0,S-11.5,17.5]),np.array([13.2,12.5,11.0])*chest,2.5,'hide',rx(-12))
 # Separate shoulder/chest from skull. Taper from muscular root through visible neck isthmus.
 n0=body([0,S-8.0,20]);n1=head+R@[0,-1.7*K,-6.4*K];mid=n0+(n1-n0)*.53
 s.limb(n0,mid,8.0*neck,6.9*neck,2.0,'hide')
 s.limb(mid,n1,5.6*neck,5.6*neck,1.55,'neck')
 s.ell(n1,np.array([5.65,5.35,5.9])*neck,1.25,'neck',R)
 for i,a in enumerate((-1,1)):
  side='L' if a<0 else 'R';sh=body([a*10.2,S-12.7,19.5])
  el=np.array(p['elbow'][i],float);fp=np.array(p['front'][i],float)
  hip=body([a*7.8,H-10.3,-25]);knee=np.array(p['knee'][i],float);hock=np.array(p['hock'][i],float);hp=np.array(p['rear'][i],float)
  if p.get('ik',False):
   rsh=np.array([a*10.2,ref['S']-12.7,19.5]);rel=np.array(ref['elbow'][i]);rfp=np.array(ref['front'][i])
   el,fp=two_link(sh,fp,np.linalg.norm(rsh-rel),np.linalg.norm(rel-rfp),el)
   rhip=np.array([a*7.8,ref['H']-10.3,-25]);rk=np.array(ref['knee'][i]);rh=np.array(ref['hock'][i])
   knee,hock=two_link(hip,hock,np.linalg.norm(rhip-rk),np.linalg.norm(rk-rh),knee)
  # Wrist lies along the lower foreleg at fixed distance from the paw.
  d=unit(el-fp);wr=fp+d*4.2;wr[1]=max(wr[1],5.5)
  for name,point in [('shoulder',sh),('elbow',el),('carpus',wr),('forepaw',fp),('hip',hip),('stifle',knee),('hock',hock),('hindpaw',hp)]:s.socket(side+'_'+name,point)
  # Feline mobile scapula rises along the rib cage; separate it from the tubular foreleg.
  blade=body([sh[0]*.78,S-4.4,sh[2]-6.4])
  clav=sh+np.array([0.,2.1,-1.8])
  s.limb(blade,clav,4.4,4.8,.95,'foreleg')
  # Scapula rises along the shoulder blade; triceps blends into a narrower elbow.
  top=body([a*10.0,S-5.4,12.2]);s.limb(top,el,5.6,6.5,2.35,'foreleg')
  s.limb(sh,el,4.25,4.4,1.65,'foreleg')
  s.limb(el,wr,3.2,3.65,1.4,'foreleg');s.limb(wr,fp,2.6,2.6,1.05,'foreleg')
  # Feline hindquarter is muscular at the femur, angular at stifle and hock.
  s.limb(hip,knee,5.6,6.5,2.35,'hindleg')
  s.ell(body([a*7.1,H-12.3,-25.5]),[5.7,9.3,7.5],2.0,'hindleg',rx(-20))
  s.limb(knee,hock,3.9,3.8,1.6,'hindleg')
  s.limb(hock,hp,2.5,2.6,1.2,'hindleg')
  for kind,foot in [('fore',fp),('hind',hp)]:
   paw=p.get("paw_width",1.)*(1.0 if kind=='fore' else .91);raised=foot[1]>10
   fpitch=p.get('paw_pitch',[0,0])[i] if kind=='fore' else 0
   fyaw=p.get('paw_yaw',[0,0])[i] if kind=='fore' else 0
   F=ry(fyaw)@rx(fpitch if p.get('ik') else (-15 if raised else 0))
   extension=p.get('claw_extension',[0,0])[i] if kind=='fore' else 0
   s.ell(foot,[4.65*paw,2.65,4.45*paw],.8,'paw',F)
   for j in range(4):
    u=j-1.5;pos=foot+F@[u*2.18*paw,-.63,(3.15 if abs(u)<1 else 2.72)*paw]
    s.ell(pos,[1.43*paw,1.86,2.05*paw],.37,'toe',F@ry(-u*6))
    tip=pos+F@[0,-.14,1.90*paw];s.socket(side+'_'+kind+'_claw_'+str(j),tip)
    if extension>.04:
     end=tip+F@np.array([0,-1.3,3.65])*extension
     s.cone(tip,end,.66*extension,.12*extension,.10,'claw')
 # Head local coordinates and all sockets move/rotate together.
 def he(loc,rad,b=1,who='head',r=None,cut=None):
  s.ell(head+R@(np.asarray(loc)*K),np.asarray(rad)*K,b*K,who,R if r is None else R@r,cut)
 def socket(k,loc):s.socket(k,head+R@(np.asarray(loc)*K))
 # An anatomically motivated hinge axis crosses the posterior jaw joints.
 hinge=np.array([0,-1.7,-3.5]);gape=rx(p['gape'])
 socket('neck_head',[0,-.8,-6]);socket('jaw_hinge',hinge)
 def lower(pos,rad,blend,who='jaw',rot=None):
  if who=='jaw': pos,rad=jaw_shape(p.get('jaw_profile','natural'),pos,rad)
  he(hinge+gape@(np.asarray(pos)-hinge),rad,blend,who,gape if rot is None else gape@rot)
 def world(loc):return head+R@(np.asarray(loc)*K)
 def jaw_world(loc):return world(hinge+gape@(np.asarray(loc)-hinge))
 def hc(a,b,ra,rb,blend,who,move=False):
  xf=jaw_world if move else world;s.cone(xf(a),xf(b),ra*K,rb*K,blend*K,who)
 def tooth(points,radii,who,move=False):
  for j in range(len(points)-1):hc(points[j],points[j+1],radii[j],radii[j+1],.04,who,move)
 # Skull and maxilla: most of the forward skull lies above the upper tooth row.
 # Muzzle is a bridge plus two short whisker pads; pads roll up slightly as the cat snarls.
 he([0,.2,-1.65],[7.6,6.2,7.15],1.58)
 he([0,-.30,3.0],[6.15,3.95,5.15],1.15)
 he([0,.42,6.1],[3.65,2.60,4.5],1.10,'head',rx(-17))
 lift=min(.65,p['gape']/70)
 he([0,-1.57+lift,7.6],[4.30,1.98,2.85],.75,'muzzle')
 # Horseshoe-like lower jaw: paired rami run from the lateral condyles to chin.
 # A solid chin bridges the two sides, carrying lower lip, tongue, gums and teeth.
 for a in (-1,1):
  lower([a*4.62,-2.65,-2.1],[1.79,2.95,2.75],.87,'jaw',rx(-15))
  lower([a*4.45,-4.0,1.8],[1.85,1.94,3.8],.68,'jaw',rx(9))
  lower([a*3.55,-4.22,5.15],[1.85,1.65,3.55],.58,'jaw',ry(-a*11))
 lower([0,-4.27,7.0],[3.70,1.48,2.45],.65,'jaw')
 lower([0,-3.94,4.65],[3.38,1.27,3.85],.64,'jaw')
 # The sealed lip envelope surrounds the canine tips only when the jaw is closed.
 seal=np.clip(1-p['gape']/13,0,1)
 if seal>0:
  for a in (-1,1):
   lower([a*3.28,-4.32,7.18],[1.4*seal+.35,1.75*seal+.30,1.60*seal+.40],.82,'jaw')
 # Real black lower lip ridge defines the mouth seam, but is tucked into the fur.
 for a in (-1,1):
  lower([a*3.46,-3.29,5.5],[.49,.43,2.93],.15,'lower_lip',ry(-a*7))
 lower([0,-3.26,8.05],[3.10,.42,.82],.14,'lower_lip')
 # Oral cavity is recessed at the back: skin stretches near the hinge, not a flat black disk.
 if p['gape']>3:
  stretch=p['gape']/45
  for a in (-1,1):
   he([a*4.15,-2.9-stretch*.9,-.85],[1.38,2.65+stretch*.65,2.85],.28,'mouth',rx(9+13*stretch))
  he([0,-4.10-stretch*.40,1.75],[3.55,2.35+stretch*.24,3.05],.34,'mouth',rx(15))
  # Upper palate tucked beneath maxilla; lower palate rotates with jaw.
  he([0,-2.8+lift,5.8],[3.45,.53,3.65],.14,'upper_gum')
  lower([0,-3.0,4.7],[3.0,.62,3.7],.14,'lower_gum')
  lower([0,-2.73,4.6],[2.2,.64,2.65],.12,'tongue',rx(2))
  lower([0,-2.74,6.55],[1.78,.56,1.57],.12,'tongue',rx(-6))
 # Upper and lower dental arcades remain attached to their respective jaw parts.
 if p['gape']>7:
  for a in (-1,1):
   root=np.array([a*3.26,-2.35,7.82])
   tooth([root,root+[a*.03,-1.55,-.15],root+[-a*.15,-3.05,-.62]],[1.06,.70,.12],'upper_tooth')
   # Slightly shorter lower canines and distinct small premolars.
   tooth([[a*3.27,-3.11,7.02],[a*3.30,-1.96,7.18],[a*3.14,-.72,7.35]],[.71,.46,.11],'lower_tooth',True)
   for j in range(3):
    zz=5.8-j*1.35
    tooth([[a*(3.5+.19*j),-3.03,zz],[a*(3.5+.19*j),-3.94,zz-.14]],[.50,.18],'upper_tooth')
    tooth([[a*(3.45+.18*j),-3.17,zz-.28],[a*(3.41+.18*j),-2.32,zz-.17]],[.41,.13],'lower_tooth',True)
  for j in range(6):
   x=(j-2.5)*.87
   he([x,-2.85,8.72-.055*abs(j-2.5)],[.42,.67,.39],.03,'upper_tooth')
   lower([x*.92,-3.01,8.16-.08*abs(j-2.5)],[.37,.55,.35],.03,'lower_tooth')
 for a in (-1,1):
  side='L' if a<0 else 'R'
  # Zygomatic arch and jaw muscle over the posterior hinge. Keep side profile clean.
  he([a*5.65,-1.10,-1.25],[2.95,3.85,4.4],1.1,'head',ry(-a*12))
  he([a*2.78,-1.94+lift,7.25],[2.95,2.07,3.52],.72,'muzzle',ry(a*8))
  # Lip follows each upper pad, dark line hugs the underside rather than extending as a grin.
  he([a*2.68,-3.13+lift,7.32],[2.25,.37,2.51],.12,'upper_lip',ry(a*8))
  # Sunk eye with a low, heavy brow. Eye axis faces forward and outward.
  E=ry(a*45)@rz(-a*10);d=E[:,2];e=np.array([a*5.3,.85,4.45])
  he(e+d*.91,[2.06,1.06,1.21],.04,'lid',E)
  he(e+d*1.68,[1.60,.72,.54],0,'eye',E)
  he(e+d*2.16,[.62,.62,.19],0,'pupil',E)
  he(e+d*2.18+E[:,0]*.36+E[:,1]*.24,[.26,.23,.13],0,'eye_glint',E)
  he(e+[0,1.40,-.18]+d*.17,[2.75,1.06,1.85],.56,'head',E)
  for j in range(2):
   hc([a*5.7,-1.7-j*.9,-1.9-j*.3],[a*(6.5+j*.23),-2.8-j*.95,-3.5-j*.5],1.500,.18,.35,'head')
  socket(side+'_eye',e+d)
  ear=sculpt_ear(he,hc,head,R,K,a,p['gape'],p.get('ear_profile','round'))
  socket(side+'_ear',ear);socket(side+'_horn',[a*4.9,5.25,-.7])
  socket(side+'_mane',[a*6.2,-1.0,-4.9])
  s.socket(side+'_wing',body([a*10.2,S-3.7,11.0]))
 # Nose leather broad top, tapered lower; subtle sealed mouth seam is surface pigment.
 he([0,-.73,10.34],[2.63,.90,.86],.12,'nose',rx(-9))
 he([0,-1.36,10.17],[1.48,.85,.86],.14,'nose')
 for a in (-1,1):
  he([a*1.45,-.73,10.85],[.66,.40,.36],.03,'nostril',ry(a*19))
 he([0,-2.05+lift*.35,10.21],[.20,.60,.32],.10,'upper_lip')
 # Tail variants retain root and length approximately; taper through curved SDF chain.
 root=body([0,H-7,-34.0])
 tails={
 0:[[0,0,0],[-.5,-4,-7],[-3,-13,-16],[-7,-23,-24],[-11,-27,-33],[-15,-22,-40],[-14,-18,-43]],
 1:[[0,0,0],[1,-3,-7],[3,-7,-16],[7,-10,-25],[8,-13,-34],[9,-13,-43],[6,-10,-47]],
 2:[[0,0,0],[-1,-2,-7],[-7,-8,-15],[-15,-16,-24],[-24,-17,-30],[-30,-12,-32],[-33,-7,-30]],
 3:[[0,0,0],[2,0,-7],[8,-2,-15],[16,-7,-22],[22,-10,-29],[24,-8,-37],[20,-4,-42]],
 4:[[0,0,0],[3,3,-5],[9,8,-13],[17,11,-22],[25,7,-29],[29,-2,-31],[26,-10,-35]],
 5:[[0,0,0],[3,0,-6],[8,-3,-15],[16,-9,-24],[21,-13,-31],[24,-14,-39],[20,-9,-45]],
 6:[[0,0,0],[-2,-1,-6],[-9,-5,-13],[-18,-10,-20],[-24,-10,-26],[-28,-3,-31],[-27,4,-35]]}
 knots=root+np.array(tails[p['tail']])*p.get("tail_length",1.);rest_line=CubicSpline(np.arange(7),knots,axis=0)(np.linspace(0,6,25))
 # Articulated tail: rotate each original segment, then integrate. No stretching of arc length.
 line=[rest_line[0]]
 tw=p.get('tail_yaw',0.0);tp=p.get('tail_pitch',0.0);tc=p.get('tail_curl',0.0)
 for j,d in enumerate(np.diff(rest_line,axis=0)):
  u=(j+.5)/(len(rest_line)-1);rot=ry(tw*(.28+.72*u)+tc*u*u)@rx(tp*u+tc*.52*u*u)
  line.append(line[-1]+rot@d)
 line=np.array(line);rad=np.linspace(2.9,1.43,len(line))*p.get("tail_width",1.)
 for i in range(len(line)-1):s.cone(line[i],line[i+1],rad[i],rad[i+1],.23,'tail')
 for k,v in [('tail_root',line[0]),('tail_tip',line[-1]),('dorsal',body([0,(S+H)/2-2,0])),('withers',body([0,S,17])),('pelvis',body([0,H,-26])),('head_top',head+R@(np.array([0,6.5,-1])*K)),('chest',body([0,S-15,25]))]:s.socket(k,v)
 return s,head,R,line

# Discrete, hand-selected palette ramps on actual ray-hit model-space material zones.
PALETTES=np.array([
 [[56,26,28],[102,42,25],[153,66,29],[199,95,38],[231,139,57],[247,179,85]],
 [[54,45,45],[108,89,76],[157,138,112],[204,182,150],[237,218,181],[253,241,207]],
 [[13,15,20],[22,20,23],[32,27,28],[45,37,34],[61,47,39],[79,57,43]],
 [[19,17,22],[47,31,33],[79,45,44],[114,68,62],[150,91,75],[180,120,92]],
 [[45,29,15],[88,58,22],[145,98,28],[198,156,43],[238,203,85],[255,234,141]],
 [[36,28,29],[79,61,53],[130,109,87],[183,163,128],[231,216,177],[250,241,209]],
 [[10,8,12],[21,12,18],[38,19,28],[55,25,37],[70,36,47],[89,49,56]],
 [[46,16,28],[78,30,45],[121,49,62],[165,72,89],[198,97,111],[225,139,143]]
],np.uint8)
def materials(P,n,own,s,head,R,line,code):
 x,y,z=P.T;hx,hy,hz=(((P-head)@R)/1.19).T;p=POSES[code];S,H=p['S'],p['H']
 face=np.isin(own,['head','jaw','muzzle','ear']);leg=np.isin(own,['foreleg','hindleg','paw','toe']);trunk=np.isin(own,['hide','neck'])|((own=='foreleg')&(y>S-19))|((own=='hindleg')&(y>H-17));tail=own=='tail'
 # Cut through fur by angular coordinates around a varying rib centerline.
 center=np.interp(z,[-35,-25,-10,8,24,40],[H-9,H-9,(S+H)*.5-9,S-13,S-12,p['head'][1]])
 fs=np.asarray(p.get('front_shift',[0,0,0]));hs=np.asarray(p.get('rear_shift',[0,0,0]))
 u=np.clip((z+25)/45,0,1);off=hs[None,:]+u[:,None]*(fs-hs)[None,:]
 theta=np.arctan2(x-off[:,0],y-center);zz=z-off[:,2]-1.0*np.sin(theta*2.2)
 white=(trunk&(np.abs(theta)>1.98+.10*np.sin(z*.26)+.06*np.sin(z*.71)))|(leg&(np.sign(x)*n[:,0]<-.58)&(y<27))
 white|=face&(((hy<-.8)&(hz>4.0))|((hy<-1.7)&(np.abs(hx)>5.8)))
 jl=(((P-head)@R)/1.19-np.array([0,-1.7,-3.5]))@rx(p['gape'])+np.array([0,-1.7,-3.5])
 jaw=own=='jaw'
 white|=(jaw&((jl[:,1]<-4.35)|(jl[:,2]>5.75)))|(own=='muzzle')
 # More natural irregular forks, varying spacing and tapering extremities.
 dark=np.zeros(len(P),bool)
 for j,c in enumerate([-37,-28,-19,-9,2,13,24,34]):
  phase=j*2.23;ang=np.abs(theta)
  drift=(2.15*np.sin(theta*1.65+phase)+1.3*np.sin(theta*3.5-phase))*(.4+ang*.45)
  extent=1.63+.41*np.sin(phase*1.4)+.22*np.sin(theta*3+j)
  taper=np.clip((extent-ang)/.55,0,1)
  width=(1.15+.65*(.5+.5*np.cos(phase)))*(.23+.77*taper)
  dark |= trunk&(ang<extent)&(np.abs(zz-c-drift)<width)
  if j in [2,5]:
   dark |= trunk&(ang>.48)&(ang<extent*.90)&(np.abs(zz-c-drift-2.7*np.sin(ang*.95))<.65*taper)
 # Limb stripes use nearest segment, not a global Y pattern.
 for side in ['L','R']:
  for kind,joints in [('foreleg',['shoulder','elbow','carpus','forepaw']),('hindleg',['hip','stifle','hock','hindpaw'])]:
   ps=[np.array(s.sockets[side+'_'+v]) for v in joints]
   best=np.full(len(P),np.inf);u=np.zeros(len(P));ang=np.zeros(len(P));arc=0.
   for a,b in zip(ps[:-1],ps[1:]):
    axis=unit(b-a);length=np.linalg.norm(b-a);d=P-a;along=np.clip(d@axis,0,length);v=d-along[:,None]*axis;ds=(v*v).sum(axis=1)
    ii=ds<best;u[ii]=arc+along[ii];ang[ii]=np.arctan2(v[ii,0],v[ii,2]);best[ii]=ds[ii];arc+=length
   m=(own==kind)&(x*(1 if side=='R' else -1)>0)&~trunk
   stripe=abs((u+1.4*np.sin(ang*1.9)+.65*np.sin(u*.55))%7.0-3.5)<1.1
   dark|=m&stripe&(y>5)
 # Cheek stripes curve toward the muzzle; forehead markings do not hide eyes.
 a=np.abs(hx);cheek=face&(a>5.4)&(hy<1.5)&(hz<7.9)&(hy>-4.5)
 for c in [-4.2,.0,3.6]:
  dark |= cheek&(abs(hz+hy*.63-c)<.70)
 for c in [-3.1,0,3.1]:
  dark |= face&(hy>2.7)&(hz>1)&(abs(hx-c-.58*np.sin(hz*.8))<.60)
 # Lip/nose separation, dark medial lip and eye markings. Avoid cosmetic smiles.
 lip=(own=='muzzle')&(hz>6.1)&(abs(hy+3.1-.13*(hz-7.5)-min(.65,p['gape']/70))<.24)&(a<4.9)
 dark|=lip
 dark|=(own=='ear')&((n@R)[:,2]<-.28)
 # Map tail pattern along curved arc length (same count as tail bends).
 best=np.full(len(P),np.inf);u=np.zeros(len(P));arc=0.
 for a,b in zip(line[:-1],line[1:]):
  v=unit(b-a);length=np.linalg.norm(b-a);d=P-a;t=np.clip(d@v,0,length);dist=np.sum((d-t[:,None]*v)**2,axis=1);ii=dist<best;u[ii]=arc+t[ii];best[ii]=dist[ii];arc+=length
 dark|=tail&((abs(u%6.6-3.3)<1.1)|(u>arc-3.3))
 idx=np.where(white,1,0);idx[dark]=2
 idx[np.isin(own,['mouth','upper_gum','lower_gum'])]=6;idx[own=='tongue']=7;idx[np.isin(own,['upper_lip','lower_lip'])]=2;idx[np.isin(own,['upper_tooth','lower_tooth'])]=5;idx[own=='lid']=2;idx[own=='pupil']=2;idx[own=='nose']=3;idx[own=='nostril']=2;idx[own=='ear_inner']=3;idx[own=='eye']=4;idx[own=='eye_glint']=5;idx[own=='claw']=5
 # Mild directional variation modifies shade thresholds, not continuous noisy RGB.
 headlocal=((P-head)@R)/1.19;hair=noise3(P*np.array([.85,.85,.18]),11)
 hair=np.where(leg,noise3(P*np.array([.88,.20,.9]),13),hair)
 hair=np.where(face,noise3(headlocal*np.array([.8,.5,.32]),19),hair)
 # Discrete clusters, 6 ramp slots. Strong shadows carve the muscles.
 return idx,(hair-.5)*.08

def camera(yaw,pitch):
 y,t=np.radians([yaw,pitch]);c,z=np.cos(y),np.sin(y);a,b=np.cos(t),np.sin(t)
 return np.array([c,0,-z]),np.array([-z*b,a,-c*b]),np.array([-z*a,-b,-c*a])
def render(job):
 code,yaw,pitch,stem=job;s,head,R,line=make_model(code);A,n=s.packed();right,up,fwd=camera(yaw,pitch);L=unit(np.array([-.42,.80,.46]))
 N=W*H*4;hit=np.zeros(N,np.uint8);t=np.zeros(N);li=np.zeros(N);nc=np.zeros((N,3));nw=np.zeros((N,3));ids=np.zeros(N,np.int32)
 backend=serpent_gpu.name() or 'cpu'
 if backend!='cpu':
  o=serpent_gpu.run(A,W,H,PIVOT,SCALE,right,up,fwd,L,n);hit=o[:,0].astype(np.uint8);t=o[:,1];li=o[:,2];nc=o[:,3:6];nw=o[:,6:9];ids=o[:,9].astype(np.int32)
 else:
  fn=ct.CDLL(str(HERE/'reference/raymarch.so')).frc;ptr=lambda x:ct.c_void_p(x.ctypes.data)
  fn(ptr(A),ct.c_int(n),ct.c_int(W),ct.c_int(H),ct.c_double(PIVOT[0]),ct.c_double(PIVOT[1]),ct.c_double(SCALE),ptr(right),ptr(up),ptr(fwd),ptr(L),ptr(hit),ptr(t),ptr(li),ptr(nc),ptr(nw),ptr(ids))
 valid=hit.astype(bool);i=np.flatnonzero(valid);xx=i//4%W;yy=i//4//W;sub=i%4
 P=((xx+((sub&1)+.5)/2-PIVOT[0])/SCALE)[:,None]*right+((PIVOT[1]-yy-((sub>>1)+.5)/2)/SCALE)[:,None]*up+(t[i]-400)[:,None]*fwd
 mat,fur=materials(P,nw[i],np.array(s.owner)[ids[i]],s,head,R,line,code)
 # Ray samples are resolved into a real indexed coverage edge; no subpixel color averaging.
 sh=light_samples(A,n,P,nw[i],nc[i],L,fur,mat,np.array(s.owner)[ids[i]]);shade=np.floor(sh*6).astype(int)
 # Enamel must read at one pixel, even inside the cast oral shadow.
 shade[mat==5]=np.maximum(shade[mat==5],3)
 shade[mat==7]=np.minimum(shade[mat==7],4)
 if "shade_hook" in globals(): mat,shade=shade_hook(P,nw[i],np.array(s.owner)[ids[i]],s,head,R,line,code,mat,shade,sh)
 vals=np.zeros(N,int);vals[i]=1+mat*6+shade
 ids2=vals.reshape(H,W,4);hits=hit.reshape(H,W,4);cnt=hits.sum(axis=2);mask=cnt>=2
 # Majority material+shade pixel voting. Ties select nearest depth sample.
 best=np.zeros((H,W),int);votes=np.zeros((H,W),int);best_depth=np.full((H,W),np.inf);d=t.reshape(H,W,4)
 for j in range(4):
  a=ids2[:,:,j];f=(ids2==a[:,:,None]).sum(axis=2);sel=(a>0)&((f>votes)|((f==votes)&(d[:,:,j]<best_depth)));best[sel]=a[sel];votes[sel]=f[sel];best_depth[sel]=d[:,:,j][sel]
 rgba=np.zeros((H,W,4),np.uint8);palette=PALETTES.reshape(-1,3)
 rgba[mask,:3]=palette[best[mask]-1];rgba[mask,3]=255
 # A genuine 1px dark silhouette contour at the native pixel grid.
 pm=np.pad(mask,1);edge=mask&~(pm[:-2,1:-1]&pm[2:,1:-1]&pm[1:-1,:-2]&pm[1:-1,2:])
 # Avoid swallowing fine enamel with a solid black one-pixel border.
 enamel=mask&((best-1)//6==5)
 rgba[edge&~enamel,:3]=[13,14,19]
 rgba[edge&enamel,:3]=PALETTES[5,3]
 im=Image.fromarray(rgba);im.save(HERE/'renders'/f'{stem}.png')
 if globals().get("WRITE_CACHE",True): np.savez_compressed(HERE/'renders'/f'{stem}.npz',hit=hit.reshape(H,W,4),depth=t.reshape(H,W,4),normal=nw.reshape(H,W,4,3),owner=ids.reshape(H,W,4),primitives=A)
 b=im.getbbox(); assert min(b[0],b[1],W-b[2],H-b[3])>=2 and np.isfinite(nw[valid]).all()
 assert label(mask,structure=np.ones((3,3)))[1]==1, (stem,'disconnected')
 print(stem,backend,b,len(s.sockets),flush=True)
 return dict(pose=code,yaw=yaw,pitch=pitch,stem=stem,backend=backend,bbox=b,sockets=s.sockets,owners=s.owner,primitive_count=n)
BASE_POSES=list(POSES)
for angle in [0,16,29,44,52]:
 POSES[f'jaw_{angle}']=dict(POSES['raised_roar'],gape=angle)
JOBS=[(pose,yaw,pitch,pose+'_'+name) for pose in BASE_POSES for name,yaw,pitch in [('battle',25,18),('side',90,18)]]+[(f'jaw_{angle}',25,18,f'jaw_{angle}_battle') for angle in [0,16,29,44,52]]
if __name__=='__main__':
 with ProcessPoolExecutor(max_workers=6) as ex: result=list(ex.map(render,JOBS))
 (HERE/'manifest.json').write_text(json.dumps(dict(status='unapproved_pose_study',game_yaw=-25,local_camera_yaw=25,pitch=18,poses=POSES,scale=SCALE,pivot=PIVOT,frames=result),indent=2))


