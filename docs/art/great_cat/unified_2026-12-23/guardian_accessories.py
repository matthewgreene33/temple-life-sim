"""Guardian lion accessory modules, each separately toggled, socket-derived SDF."""
import numpy as np
from great_cat import unit
from scipy.interpolate import CubicSpline

def relief_curl(s,c,n,size,turn,phase,owner='guardian_scroll',ridge='guardian_scroll_ridge',width=1.0):
 c=np.array(c,float);n=unit(np.array(n,float))
 ref=np.array([0,0,1.]);u=unit(np.cross(n,ref)) if abs(np.dot(n,ref))<.94 else np.array([1.,0.,0.]);v=unit(np.cross(n,u))
 B=np.column_stack([u,v,n])
 s.ell(c,[size*width,size,size*.49],.20,owner,B)
 t=np.linspace(0,2*np.pi*1.15,17);rad=size*(.79-.65*t/t[-1]);angle=turn*t+phase
 # Single sculpted coil, with proud ridge and pronounced hollow between its arms.
 pts=[c+u*rr*np.cos(a)*width+v*rr*np.sin(a)+n*(size*(.47+.10*j/(len(t)-1))) for j,(rr,a) in enumerate(zip(rad,angle))]
 for i,(a,b) in enumerate(zip(pts[:-1],pts[1:])):
  ra=size*(.235-.078*i/(len(pts)-1));rb=size*(.235-.078*(i+1)/(len(pts)-1))
  s.cone(a,b,ra,rb,.075,ridge)
 s.ell(pts[-1],[size*.21]*3,.08,ridge)

def temple_curls(s,h,R,K):
 def w(c):return h+R@(np.asarray(c)*K)
 def ell(c,r,b):s.ell(w(c),np.asarray(r)*K,b*K,'mane',R)
 # Higher, smoother scalloped mantle follows the temple-statue silhouette.
 ell([0,-.8,-8.9],[10.0,8.5,8.2],.93)
 ell([0,-7.0,-7.2],[8.2,6.4,5.7],.8)
 ell([0,5.0,-12.5],[8.5,6.0,7.8],.9)
 def curl(c,n,r,turn=1,phase=0,width=1.):
  relief_curl(s,w(c),R@unit(np.asarray(n,float)),r*K,turn,phase,'mane','mane_highlight',width)
 # A staggered, readable collar of fewer / larger spirals, arranged in carved rows.
 for a in (-1,1):
  for j,(x,y,z,r) in enumerate([(8.7,6.5,-5.2,3.45),(10.5,1.6,-4.6,3.65),(10.0,-4.7,-5.5,3.65),(6.4,-9.0,-5.4,3.4)]):
   curl([a*x,y,z],[a*.78,(y+1)*.06,.62],r,a,.7+j*.7)
  for j,(x,y,z,r) in enumerate([(10.5,5.1,-12.0,3.65),(11.0,-1.8,-11.5,3.65),(8.0,-7.3,-11.1,3.4),(9.3,2.8,-17.7,3.8)]):
   curl([a*x,y,z],[a*.9,(y+1)*.06,-.17],r,a,1.4+j*.75)
 for j,(x,y,z,r) in enumerate([(-5.4,9.2,-9.1,3.80),(0,10.8,-8.3,3.8),(5.4,9.2,-9.1,3.8),(-3.8,10.2,-15.1,3.7),(3.8,10.2,-15.1,3.7)]):
  curl([x,y,z],[x*.04,.91,.20 if j<3 else -.47],r,1 if x>=0 else -1,j*.72)
 for j,(x,y,z,r) in enumerate([(-5.7,5.3,-18.2,3.6),(0,6.7,-20,3.7),(5.7,5.3,-18.2,3.6),(-4.1,-1.9,-18,3.5),(4.1,-1.9,-18,3.5)]):
  curl([x,y,z],[x*.05,y*.055,-1.0],r,1 if x>=0 else -1,j*.66)
 for j,x in enumerate([-3.5,3.5]):curl([x,-10.2,-4.6],[x*.07,-.66,.76],3.25,1 if x>0 else -1,j*.9)
 return s

def collar(s,mode=True,bell=True):
 # Chest collar is driven by the shoulder/chest sockets, not by head rotation.
 sh=(np.asarray(s.sockets['L_shoulder'])+s.sockets['R_shoulder'])/2
 C=abs(s.sockets['L_shoulder'][0]);y=sh[1]+2.;z=sh[2]
 # Broad shaped ceremonial pectoral follows the shoulder cross section.
 # The forward middle drops under the throat; ends return over the withers.
 anchors=np.array([[-C*.74,y+10,z-6],[-C*1.18,y+3,z-2],[-C*1.17,y-3.9,z+4.4],[-C*.80,y-8.6,z+8.5],[0,y-11.3,z+10.8],[C*.80,y-8.6,z+8.5],[C*1.17,y-3.9,z+4.4],[C*1.18,y+3,z-2],[C*.74,y+10,z-6]])
 curve=CubicSpline(np.arange(len(anchors)),anchors,axis=0)(np.linspace(0,len(anchors)-1,29))
 if mode:
  # Wide raised band from overlapping oriented ovals, with a thin polished border.
  for i,c in enumerate(curve):
   tangent=unit(curve[min(i+1,len(curve)-1)]-curve[max(i-1,0)])
   normal=unit(np.array([c[0]/(C*1.0), (c[1]-y)*.04, .82]))
   edge=unit(np.cross(normal,tangent));normal=unit(np.cross(tangent,edge));B=np.column_stack([tangent,edge,normal])
   s.ell(c,[2.15,2.55,.88],.44,'guardian_collar',B)
   for a in (-1,1):
    off=c+edge*(a*1.95)+normal*.25
    s.ell(off,[1.65,.42,.58],.19,'guardian_trim',B)
   if i%4==0 and i not in (0,28):
    relief_curl(s,c+normal*.75,normal,1.35,1 if c[0]>=0 else -1,.8,'guardian_collar','guardian_trim')
  # Rounded front clasp, gold face and central small bead.
  cp=anchors[4]+[0,0,1.1]
  s.ell(cp,[3.6,2.6,1.45],.28,'guardian_trim')
  s.ell(cp+[0,0,1.05],[1.60,1.59,.83],.13,'guardian_bead')
  # small brass rear connection follows the shoulders.
  back=np.array([0,y+13,z-7.5])
  for a in (-1,1):s.cone(anchors[0 if a<0 else -1],back,1.05,1.05,.28,'guardian_collar')
 if bell:
  # Bell may be worn independently on a small suspension clasp.
  cp=anchors[4]+[0,-.6,1.6]
  if not mode:
   # Anchor the independent clasp to the real chest surface in every view.
   s.cone(np.asarray(s.sockets['chest'])+[0,-2,0],cp,1.25,1.15,.22,'guardian_collar')
   s.ell(cp,[2.25,1.6,1.2],.20,'guardian_trim')
  s.cone(cp,cp+[0,-2.6,.1],.82,.82,.15,'guardian_trim')
  b=cp+[0,-4.4,.65]
  # rounded bronze temple bell, flared lip and visible bead finial.
  s.ell(b,[2.35,2.20,2.05],.21,'guardian_bell')
  s.ell(b+[0,-1.65,0],[2.85,.85,2.45],.15,'guardian_trim')
  s.ell(b+[0,-2.34,0],[1.82,.4,1.78],.12,'guardian_bell')
  s.ell(b+[0,-2.65,0],[.6,.54,.6],.08,'guardian_trim')
def limb_scrolls(s):
 # Carved cloud curls fitted to the lateral faces of the forearms and thigh.
 for a,side in [(-1,'L'),(1,'R')]:
  sh=np.asarray(s.sockets[side+'_shoulder']);el=np.asarray(s.sockets[side+'_elbow']);wr=np.asarray(s.sockets[side+'_carpus'])
  hip=np.asarray(s.sockets[side+'_hip']);st=np.asarray(s.sockets[side+'_stifle'])
  # The geometry sits along the limb, away from the paw and targetable articulation.
  for j,(base,r,off,n) in enumerate([(sh*.43+el*.57,2.30,4.5,[a*.94,.13,.25]),(el*.62+wr*.38,1.95,3.5,[a*.94,.16,.25]),(hip*.7+st*.3,3.1,5.2,[a*.96,.12,.15])]):
   n=unit(np.array(n));center=base+n*off
   relief_curl(s,center,n,r,a,.7+j*.8,'guardian_scroll','guardian_scroll_ridge',1.10)
