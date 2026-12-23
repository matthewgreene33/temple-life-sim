"""Procedural guardian-lion accessory, genuine solid SDF sculpts.
Coordinates are local to the existing animated head. No raster decoration.
"""
import numpy as np
from great_cat import unit

def sculpt(s,head,R,K,style='temple_curls'):
 def world(v):return head+R@(np.asarray(v)*K)
 def ell(v,rad,b,owner='mane',basis=None):
  s.ell(world(v),np.asarray(rad)*K,b*K,owner,R if basis is None else R@basis)
 def cone(a,b,ra,rb,blend,owner):
  s.cone(world(a),world(b),ra*K,rb*K,blend*K,owner)
 # The base is a broad mantle behind the jaw. Never replaces the head mesh.
 ell([0,-1.1,-9.0],[10.4,9.0,8.7],1.25)
 ell([0,-7.2,-7.4],[8.9,7.1,6.5],1.05)
 ell([0,5.1,-11.5],[9.0,6.2,8.5],1.05)
 # Every curled lock is a relief spiral on a solid scalloped hair lobe.
 # Spiral relief follows the actual 3-D surface normal, not projection.
 def curl(c,n,size,turn=1,phase=0):
  c=np.array(c,float);n=unit(np.array(n,float))
  ref=np.array([0,0,1.]);u=unit(np.cross(n,ref)) if abs(np.dot(n,ref))<.94 else np.array([1.,0.,0.])
  v=unit(np.cross(n,u));B=np.column_stack([u,v,n])
  ell(c,[size*1.02,size*1.02,size*.49],.32,'mane',B)
  t=np.linspace(0,2*np.pi*1.18,18)
  r=size*(.83-.70*t/t[-1])
  th=turn*t+phase
  # Elevation rises toward curl's center, creating snail-shell relief.
  ps=[c+u*rr*np.cos(a)+v*rr*np.sin(a)+n*(size*(.35+.20*j/(len(t)-1))) for j,(rr,a) in enumerate(zip(r,th))]
  for i,(a,b) in enumerate(zip(ps[:-1],ps[1:])):
   # radius difference small enough for analytic tapered-cone SDF
   ra=size*(.238-.08*i/(len(ps)-1));rb=size*(.238-.08*(i+1)/(len(ps)-1))
   cone(a,b,ra,rb,.10,'mane_highlight')
  ell(ps[-1],[size*.19]*3,.12,'mane_highlight')
 # Fore collar: visible from front, side, and battle. Large side curls echo carved guardian lions.
 for a in (-1,1):
  for j,(x,y,z,r) in enumerate([(8.9,6.1,-5.4,3.2),(10.7,1.8,-4.9,3.25),(10.1,-3.8,-5.3,3.30),(7.3,-8.6,-5.0,3.25)]):
   curl([a*x,y,z],[a*.78,(y+1)*.07,.60],r,a,j*.68+.7)
 # Crown and back collar, offset rows of curls.
 for j,(x,y,z,r) in enumerate([(-5.7,9.1,-8.8,3.4),(0,10.5,-8.4,3.5),(5.7,9.1,-8.8,3.4)]):
  curl([x,y,z],[x*.055,.92,.32],r,1 if x>=0 else -1,j*.7)
 for a in (-1,1):
  for j,(x,y,z,r) in enumerate([(11.0,3.5,-11.1,3.4),(10.5,-2.6,-11.2,3.25),(7.5,-8.0,-11.3,3.1),(7.5,7.0,-16.0,3.3),(10.3,0.9,-16.3,3.3)]):
   curl([a*x,y,z],[a*.9,(y+1)*.065,-.24],r,a,j*.58+1.2)
 # Fill the crown-to-nape transition with a staggered row of proud spiral locks.
 for j,(x,y,z,r) in enumerate([(-3.3,11.0,-14.2,3.35),(3.3,11.0,-14.2,3.35),(-3.1,8.8,-18.4,3.05),(3.1,8.8,-18.4,3.05)]):
  curl([x,y,z],[x*.04,.80,-.57],r,1 if x>=0 else -1,j*.65+.35)
 # Rear-facing rosettes are visible from up/rear movement view.
 for j,(x,y,z,r) in enumerate([(-5.4,5.6,-18.2,3.25),(0,7.9,-18.3,3.1),(5.4,5.6,-18.2,3.25),(-5.6,-1,-17.3,3.0),(0,.5,-18.6,3.2),(5.6,-1,-17.3,3.0)]):
  curl([x,y,z],[x*.05,y*.06,-.95],r,1 if x>=0 else -1,j*.79)
 # Small chin fringe does not overlap the cream muzzle.
 for j in range(3):
  x=(j-1)*4.8
  curl([x,-10.2,-4.9],[x*.05,-.66,.76],2.75,1 if x>=0 else -1,j*.75)
