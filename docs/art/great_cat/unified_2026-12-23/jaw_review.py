"""Same natural tiger, four interchangeable lower jaw contours."""
import sys,copy
import numpy as np
import locomotion as L
import tiger_review as T
from jaw_profiles import PROFILES
views={'side':(90,18),'battle':(25,18),'down':(0,36),'up':(180,36)}
def pose(profile,gape):
 p=L.frame('idle',0)
 p.update(jaw_profile=profile,gape=gape,pitch=-7 if gape else -14)
 return p
def checks():
 for gape in [0,12,24,36,44]:
  for k in PROFILES:
   T.POSES['a']=pose('natural',gape); T.POSES['b']=pose(k,gape)
   a=T.make_model('a')[0];b=T.make_model('b')[0]
   assert a.owner==b.owner and len(a.sockets)==51
   for s in a.sockets: assert np.allclose(a.sockets[s],b.sockets[s])
   A,n=a.packed();B,m=b.packed()
   assert n==m
   assert np.array_equal(A[:n][np.array(a.owner)!='jaw'],B[:n][np.array(a.owner)!='jaw'])
 print('All non-jaw primitives and 51 sockets unchanged at five gape angles',flush=True)
if __name__=='__main__':
 v=sys.argv[1];checks()
 for k in PROFILES:
  for gape in ([0,36] if v in ('side','battle','down') else [0]):
   p=pose(k,gape);code=f'jaw_{k}_{gape}';T.POSES[code]=p
   T.render((code,*views[v],f'{code}_{v}'))


