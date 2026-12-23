"""Same normal tiger, interchangeable external pinna profiles."""
import sys
import numpy as np
import locomotion as L
import tiger_review as T
from ear_profiles import PROFILES
views={'side':(90,18),'battle':(25,18),'down':(0,36),'up':(180,36),'front_detail':(0,8),'side_detail':(90,8)}
def pose(profile,gape=0):
 p=L.frame('idle',0)
 p.update(ear_profile=profile,gape=gape)
 return p
def checks():
 for gape in [0,24,44]:
  for k in PROFILES:
   T.POSES['a']=pose('round',gape);T.POSES['b']=pose(k,gape)
   a=T.make_model('a')[0];b=T.make_model('b')[0]
   assert len(a.sockets)==51 and set(a.sockets)==set(b.sockets)
   for s in a.sockets:assert np.allclose(a.sockets[s],b.sockets[s])
   A,n=a.packed();B,m=b.packed()
   mask=lambda s:~np.isin(s.owner,['ear','ear_inner'])
   assert np.array_equal(A[:n][mask(a)],B[:m][mask(b)])
 print('All 51 sockets and all non-ear primitives unchanged at three gape angles',flush=True)
if __name__=='__main__':
 v=sys.argv[1];checks()
 for k in PROFILES:
  code=f'ear_{k}';T.POSES[code]=pose(k)
  if v.endswith('_detail'):
   T.POSES[code].update(pitch=5,head=[0,49,40.5])
  T.render((code,*views[v],f'{code}_{v}'))


