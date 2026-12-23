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
from natural_layers import smooth,noise3,dot_field
import serpent_gpu
from surface_polish import light_samples
HERE=Path(__file__).parent
W,H=296,180; PIVOT=(148,134); SCALE=1.4
# shoulder height, hip height, skull height, skull z, head pitch, yaw, actual foot xyz and elbow/hock targets
# Each static pose re-articulates the shared geometry and socket names.
POSES={
 'ambush':dict(S=32.5,H=41,head=(0,28,32),pitch=-3,yaw=-12,gape=3,front=[(-14.1,2.65,29),(13.3,2.65,23)],rear=[(-10.4,2.65,-25),(10.4,2.65,-29)],elbow=[(-13,12,11),(12.5,13,9)],knee=[(-10,19,-11),(10,20,-14)],hock=[(-10.8,8.5,-27),(10.8,9,-30)],tail=5)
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
 p=POSES[code];s=Model();S,H=p['S'],p['H'];head=np.array(p['head'],float);R=ry(p['yaw'])@rx(p['pitch']);C=13.4;K=1.22
 fo=np.array(p.get('front_shift',[0,0,0]),float);ho=np.array(p.get('rear_shift',[0,0,0]),float)
 def shift(z):
  u=np.clip((z+25)/45,0,1);return ho*(1-u)+fo*u
 def body(loc):return np.asarray(loc,float)+shift(loc[2])
 ref=POSES['ambush']
 # Broad thorax, visibly narrower lumbar, raised pelvis articulated separately.
 slope=np.degrees(np.arctan2(H-S,42.0))
 s.ell(body([0,S-12,2]),[C,12.6,15.1],2.6,'hide',rx(slope*.70-4))
 s.ell(body([0,(S+H)*.5-8.8,-9]),[10.4,9.1,12.8],2.9,'hide',rx(slope*.80+5))
 s.ell(body([0,H-9.1,-21]),[11.6,10.4,10.6],2.7,'hide',rx(-10))
 s.ell(body([0,S-11.5,14.0]),[14.5,13.0,9.4],2.5,'hide',rx(-12))
 # Separate shoulder/chest from skull. Taper from muscular root through visible neck isthmus.
 n0=body([0,S-8.0,15.9]);n1=head+R@[0,-1.7*K,-6.4*K];mid=n0+(n1-n0)*.53
 s.limb(n0,mid,8.8,7.8,2.0,'hide')
 s.limb(mid,n1,6.2,6.0,1.55,'neck')
 s.ell(n1,[6.25,5.8,6.2],1.25,'neck',R)
 for i,a in enumerate((-1,1)):
  side='L' if a<0 else 'R';sh=body([a*11.1,S-12.7,15.7])
  el=np.array(p['elbow'][i],float);fp=np.array(p['front'][i],float)
  hip=body([a*8.3,H-10.3,-20]);knee=np.array(p['knee'][i],float);hock=np.array(p['hock'][i],float);hp=np.array(p['rear'][i],float)
  if p.get('ik',False):
   rsh=np.array([a*11.1,ref['S']-12.7,15.7]);rel=np.array(ref['elbow'][i]);rfp=np.array(ref['front'][i])
   el,fp=two_link(sh,fp,np.linalg.norm(rsh-rel),np.linalg.norm(rel-rfp),el)
   rhip=np.array([a*8.3,ref['H']-10.3,-20]);rk=np.array(ref['knee'][i]);rh=np.array(ref['hock'][i])
   knee,hock=two_link(hip,hock,np.linalg.norm(rhip-rk),np.linalg.norm(rk-rh),knee)
  # Wrist lies along the lower foreleg at fixed distance from the paw.
  d=unit(el-fp);wr=fp+d*4.2;wr[1]=max(wr[1],5.5)
  for name,point in [('shoulder',sh),('elbow',el),('carpus',wr),('forepaw',fp),('hip',hip),('stifle',knee),('hock',hock),('hindpaw',hp)]:s.socket(side+'_'+name,point)
  # Feline mobile scapula rises along the rib cage; separate it from the tubular foreleg.
  blade=body([sh[0]*.78,S-4.4,sh[2]-6.4])
  clav=sh+np.array([0.,2.1,-1.8])
  s.limb(blade,clav,4.9,5.4,.95,'foreleg')
  # Scapula rises along the shoulder blade; triceps blends into a narrower elbow.
  top=body([a*10.9,S-5.4,10.0]);s.limb(top,el,6.6,7.3,2.45,'foreleg')
  s.limb(sh,el,4.9,5.0,1.65,'foreleg')
  s.limb(el,wr,3.75,4.15,1.4,'foreleg');s.limb(wr,fp,3.05,3.1,1.05,'foreleg')
  # Feline hindquarter is muscular at the femur, angular at stifle and hock.
  s.limb(hip,knee,6.1,6.8,2.15,'hindleg')
  s.ell(body([a*7.9,H-11.9,-20.5]),[6.1,8.7,7.6],2.0,'hindleg',rx(-20))
  s.limb(knee,hock,4.2,4.25,1.6,'hindleg')
  s.limb(hock,hp,2.9,3.0,1.2,'hindleg')
  for kind,foot in [('fore',fp),('hind',hp)]:
   paw=1.14 if kind=='fore' else 1.02;raised=foot[1]>10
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
 he([0,.2,-1.65],[8.85,6.8,7.0],1.58)
 he([0,-.30,3.0],[7.15,4.35,4.9],1.15)
 he([0,.78,5.95],[4.42,2.85,4.08],1.10,'head',rx(-17))
 lift=min(.65,p['gape']/70)
 he([0,-1.57+lift,7.6],[4.70,2.05,2.9],.75,'muzzle')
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
  he([a*6.1,-1.10,-1.25],[3.2,4.15,4.5],1.1,'head',ry(-a*12))
  he([a*2.87,-1.65+lift,7.12],[2.95,2.12,3.08],.67,'muzzle',ry(a*8))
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
   hc([a*6.1,-1.7-j*.9,-1.9-j*.3],[a*(7.1+j*.23),-2.8-j*.95,-3.5-j*.5],1.080,.18,.35,'head')
  socket(side+'_eye',e+d)
  # Small and genuinely rounded (not upright toy ears).
  ear=sculpt_ear(he,hc,head,R,K,a,p['gape'],p.get('ear_profile','round'),anchor=[a*7.6,5.30,-1.95])
  socket(side+'_ear',ear);socket(side+'_horn',[a*4.9,5.25,-.7])
  socket(side+'_mane',[a*6.2,-1.0,-4.9])
  s.socket(side+'_wing',body([a*10.9,S-3.7,9.6]))
 # Nose leather broad top, tapered lower; subtle sealed mouth seam is surface pigment.
 he([0,-.62,10.18],[2.63,.99,.91],.13,'nose',rx(-9))
 he([0,-1.36,10.17],[1.48,.85,.86],.14,'nose')
 for a in (-1,1):
  he([a*1.45,-.73,10.85],[.66,.40,.36],.03,'nostril',ry(a*19))
 he([0,-2.05+lift*.35,10.21],[.20,.60,.32],.10,'upper_lip')
 # Mane slot: sculpted continuous base plus swept, tapered fur locks. Local transforms
 # follow the posed skull; lower shoulder curtains anchor toward neck/chest.
 if p.get('mane','none')!='none':
  def me(loc,rad,blend,who='mane',rot=None):
   s.ell(world(loc),np.asarray(rad)*K,blend*K,who,R if rot is None else R@rot)
  def lock(a,b,r0,r1,blend=.65,who='mane_lock'):
   # Rounded taper is actual geometry. Each shape is swept back/down, never a painted spike.
   hc(a,b,r0,r1,blend,who)
  # Staggered mantle; front edge is well behind nose and eyes.
  me([0,2.0,-9.3],[10.0,7.7,9.5],1.65,'mane')
  me([0,-4.3,-9.5],[10.3,7.5,9.1],1.55,'mane')
  me([0,-7.0,-5.9],[7.8,6.2,6.0],1.06,'mane')
  # Sweep across shoulder blades, not a spherical wig.
  me([0,4.8,-14.1],[9.45,5.30,7.6],1.08,'mane',rx(-10))
  me([0,5.4,-6.2],[8.4,4.55,6.5],.95,'mane')
  for a in (-1,1):
   me([a*8.10,-1.45,-6.1],[4.0,6.3,6.1],.86,'mane',rz(-a*13)@ry(-a*12))
   # Irregular cheek waterfall. Roots grouped in tiers and points angled to rear.
   for j in range(5):
    z=-2.65-2.30*j;y=2.7-.55*j+.36*np.sin(j*2.1+a*.7)
    lock([a*(8.7+.23*j),y,z],[a*(12.4+.9*np.sin(j*1.5+a)), -7.6-1.52*j+.8*np.sin(j*2.2),z-5.0-.50*j],2.65-.16*j,.36,.58,'mane_highlight' if j in (0,2) else 'mane_lock')
   # Longer locks trailing rearwards into the shoulder mantle.
   for j in range(4):
    x=a*(3.3+2.15*j);z=-10.5-.6*j
    lock([x,6.2-.54*j,z],[x+a*(2.0+.55*j),4.8-2.0*j,-21.0-.73*np.sin(j*1.9)],2.74-.18*j,.37,.54,'mane_highlight' if j==1 else 'mane_lock')
  # Crown tufts are wide and low, swept into mane instead of tall pointy spikes.
  for j in range(5):
   x=(j-2)*3.35
   lock([x,6.9-abs(j-2)*.5,-4.85],[x*1.12,11.2-abs(j-2)*.95+0.5*np.sin(j*2.1),-13.0-.75*np.sin(j*1.7)],2.68-.20*abs(j-2),.36,.62,'mane_highlight' if j in (1,2,4) else 'mane_lock')
  # Long tapered throat fringe creates an angular lion silhouette, mostly behind the chin.
  for j in range(5):
   x=(j-2)*3.05
   lock([x,-6.1,-3.45],[x*.87,-17.0+abs(j-2)*1.35+.65*np.sin(j*1.55),-8.6-.72*abs(j-2)],2.48-.14*abs(j-2),.37,.48,'mane_lock')
 # Tail variants retain root and length approximately; taper through curved SDF chain.
 root=body([0,H-7,-29.2])
 tails={
 0:[[0,0,0],[-.5,-4,-7],[-3,-13,-16],[-7,-23,-24],[-11,-27,-33],[-15,-22,-40],[-14,-18,-43]],
 1:[[0,0,0],[1,-3,-7],[3,-7,-16],[7,-10,-25],[8,-13,-34],[9,-13,-43],[6,-10,-47]],
 2:[[0,0,0],[-1,-2,-7],[-7,-8,-15],[-15,-16,-24],[-24,-17,-30],[-30,-12,-32],[-33,-7,-30]],
 3:[[0,0,0],[2,0,-7],[8,-2,-15],[16,-7,-22],[22,-10,-29],[24,-8,-37],[20,-4,-42]],
 4:[[0,0,0],[3,3,-5],[9,8,-13],[17,11,-22],[25,7,-29],[29,-2,-31],[26,-10,-35]],
 5:[[0,0,0],[3,0,-6],[8,-3,-15],[16,-9,-24],[21,-13,-31],[24,-14,-39],[20,-9,-45]],
 6:[[0,0,0],[-2,-1,-6],[-9,-5,-13],[-18,-10,-20],[-24,-10,-26],[-28,-3,-31],[-27,4,-35]]}
 knots=root+np.array(tails[p['tail']])*np.array([.69,.80,.69]);rest_line=CubicSpline(np.arange(7),knots,axis=0)(np.linspace(0,6,25))
 # Articulated tail: rotate each original segment, then integrate. No stretching of arc length.
 line=[rest_line[0]]
 tw=p.get('tail_yaw',0.0);tp=p.get('tail_pitch',0.0);tc=p.get('tail_curl',0.0)
 for j,d in enumerate(np.diff(rest_line,axis=0)):
  u=(j+.5)/(len(rest_line)-1);rot=ry(tw*(.28+.72*u)+tc*u*u)@rx(tp*u+tc*.52*u*u)
  line.append(line[-1]+rot@d)
 line=np.array(line);rad=np.linspace(2.70,1.75,len(line))
 for i in range(len(line)-1):s.cone(line[i],line[i+1],rad[i],rad[i+1],.23,'tail')
 # Tail tuft independently socketed, and follows the actual posed tail tangent.
 if p.get('tuft',False):
  tip=line[-1];tangent=unit(tip-line[-3]);back=tip-tangent*2.2
  cross=unit(np.cross(tangent,[0,1,0] if abs(tangent[1])<.95 else [1,0,0]))
  other=unit(np.cross(cross,tangent));F=np.column_stack([cross,tangent,other])
  s.ell(tip+tangent*.3,[2.55,4.1,2.35],.55,'tail_tuft',F)
  s.cone(back,tip+tangent*4.2,2.25,.26,.42,'tail_tuft')
  for a in (-1,1):
   s.cone(tip-tangent*.55,tip+tangent*3.7+a*cross*.83,1.35,.20,.30,'tail_tuft')
 for k,v in [('tail_root',line[0]),('tail_tip',line[-1]),('dorsal',body([0,(S+H)/2-2,0])),('withers',body([0,S,14])),('pelvis',body([0,H,-21])),('head_top',head+R@(np.array([0,6.5,-1])*K)),('chest',body([0,S-15,22]))]:s.socket(k,v)
 return s,head,R,line

# Discrete, hand-selected palette ramps on actual ray-hit model-space material zones.
PALETTES=np.array([
 [[60,34,28],[107,63,33],[161,102,46],[208,149,71],[237,188,109],[251,216,146]],
 [[56,45,42],[105,88,74],[157,137,108],[203,181,147],[237,218,179],[254,238,202]],
 [[13,15,20],[22,20,23],[32,27,28],[45,37,34],[61,47,39],[79,57,43]],
 [[19,17,22],[47,31,33],[79,45,44],[114,68,62],[150,91,75],[180,120,92]],
 [[45,29,15],[88,58,22],[145,98,28],[198,156,43],[238,203,85],[255,234,141]],
 [[36,28,29],[79,61,53],[130,109,87],[183,163,128],[231,216,177],[250,241,209]],
 [[10,8,12],[21,12,18],[38,19,28],[55,25,37],[70,36,47],[89,49,56]],
 [[46,16,28],[78,30,45],[121,49,62],[165,72,89],[198,97,111],[225,139,143]],
 # Two warm, complementary mane families, deep roots and naturally sunlit tips.
 [[20,17,22],[45,28,28],[70,41,30],[101,59,34],[133,80,41],[163,108,57]],
 [[31,22,24],[60,37,28],[91,52,31],[128,76,39],[164,103,51],[194,130,66]],
 [[47,34,28],[83,57,36],[125,85,47],[168,117,65],[207,153,91],[237,190,128]],
],np.uint8)
def materials(P,n,own,s,head,R,line,code):
 p=POSES[code];x,y,z=P.T;local=((P-head)@R)/1.22;hx,hy,hz=local.T;S,H=p['S'],p['H']
 face=np.isin(own,['head','jaw','muzzle','ear']);leg=np.isin(own,['foreleg','hindleg','paw','toe'])
 trunk=np.isin(own,['hide','neck'])|((own=='foreleg')&(y>S-17))|((own=='hindleg')&(y>H-17))
 center=np.interp(z,[-34,-21,-9,2,17,32],[H-9,H-9,(S+H)*.5-8.8,S-12,S-11,p['head'][1]])
 theta=np.arctan2(x,y-center);idx=np.zeros(len(P),int)
 pale=(own=='muzzle')|((own=='jaw')&(hy<-3.1))|(face&(hy<-2.8)&(hz>4.0))
 under=trunk&(abs(theta)>1.98)&(n[:,1]<-.16)
 idx[under|pale|(leg&(np.sign(x)*n[:,0]<-.58)&(y<16))]=1
 # Larger spacing and restrained density: rings, not dense cheetah dots. 
 rings,inside=dot_field(z,theta*11.7,8.75,31,True,2.88)
 dark=rings*trunk
 # The limbs and neck are dappled with smaller solid markings.
 lu=np.zeros(len(P));lv=np.zeros(len(P));best=np.full(len(P),np.inf)
 for side in ('L','R'):
  for kind,names in [('fore',['shoulder','elbow','carpus','forepaw']),('hind',['hip','stifle','hock','hindpaw'])]:
   coords=[np.array(s.sockets[side+'_'+name]) for name in names];arc=0.
   for a,b in zip(coords[:-1],coords[1:]):
    axis=unit(b-a);length=np.linalg.norm(b-a);rel=P-a;t=np.clip(rel@axis,0,length);off=rel-t[:,None]*axis;dist=np.sum(off*off,axis=1)
    transverse=unit(np.cross(axis,[0,0,1]));normal=unit(np.cross(axis,transverse));angle=np.arctan2(off@normal,off@transverse)
    chosen=(dist<best)&((own==kind+'leg')|np.isin(own,['toe','paw']))
    lu[chosen]=(arc+t)[chosen];lv[chosen]=(angle*np.maximum(np.linalg.norm(off,axis=1),1.2))[chosen];best[chosen]=dist[chosen];arc+=length
 ld,_=dot_field(lu,lv,5.6,54,False,1.42)
 w=leg*(1-smooth(S-18,S-8,y));dark=dark*(1-w)+ld*w*smooth(2.3,5,y)
 fd,_=dot_field(hz+np.sign(hx)*hx*.65,hy,3.6,18,False,.9)
 dark=np.maximum(dark,face*fd*(1-smooth(5,8,hz))*smooth(-4,-2,hy))
 is_tail=own=='tail';nearest=np.full(len(P),np.inf);u=np.zeros(len(P));arc=0.;total=np.linalg.norm(np.diff(line,axis=0),axis=1).sum()
 for a,b in zip(line[:-1],line[1:]):
  axis=unit(b-a);length=np.linalg.norm(b-a);rel=P-a;t=np.clip(rel@axis,0,length);dist=np.sum((rel-t[:,None]*axis)**2,axis=1);take=(dist<nearest)&is_tail
  u[take]=(arc+t[take])/total;nearest[take]=dist[take];arc+=length
 idx[is_tail&((abs((u*7)%1-.45)<.19)|(u>.92))]=2
 idx[dark>.46]=2
 idx[(own=='ear')&((n@R)[:,2]<-.33)]=2
 idx[np.isin(own,['mouth','upper_gum','lower_gum'])]=6;idx[own=='tongue']=7
 idx[np.isin(own,['upper_lip','lower_lip','nostril','lid','pupil'])]=2
 idx[np.isin(own,['upper_tooth','lower_tooth','claw'])]=5
 idx[own=='nose']=2;idx[own=='ear_inner']=3;idx[own=='eye']=4;idx[own=='eye_glint']=5
 idx[np.isin(own,['mane','mane_lock','tail_tuft'])]=8;idx[own=='mane_highlight']=9
 hair=noise3(P*np.array([.85,.85,.18]),11)
 hair=np.where(leg,noise3(P*np.array([.88,.20,.9]),13),hair)
 hair=np.where(face,noise3(local*np.array([.8,.5,.32]),19),hair)
 return idx,(hair-.5)*.042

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
 shade[mat==4]=np.maximum(shade[mat==4],3)
 shade[mat==7]=np.minimum(shade[mat==7],4)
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
 np.savez_compressed(HERE/'renders'/f'{stem}.npz',hit=hit.reshape(H,W,4),depth=t.reshape(H,W,4),normal=nw.reshape(H,W,4,3),owner=ids.reshape(H,W,4),primitives=A)
 b=im.getbbox(); assert min(b[0],b[1],W-b[2],H-b[3])>=2 and np.isfinite(nw[valid]).all()
 assert label(mask,structure=np.ones((3,3)))[1]==1, (stem,'disconnected')
 print(stem,backend,b,len(s.sockets),flush=True)
 return dict(pose=code,yaw=yaw,pitch=pitch,stem=stem,backend=backend,bbox=b,sockets=s.sockets,owners=s.owner,primitive_count=n)
