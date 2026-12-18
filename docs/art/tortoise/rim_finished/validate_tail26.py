from generate import build
from tortoise.wild_tails import WILD_TAILS
from tortoise.legs import LEGS
from tortoise import anatomy as A,shell as SH,engine,paint
from tortoise.walk import pose_at
import numpy as np
from PIL import Image
P=engine.lib()
def points_for(s):
    if s['kind']==1:
        return [s['a']*(1-f)+s['b']*f+v*(s['r1']*(1-f)+s['r2']*f) for f in [0,.25,.5,.75,1] for v in np.vstack([np.zeros(3),np.eye(3),-np.eye(3)])]
    return [s['a']]+[s['a']+s['E'].T@(s['b']*v) for v in np.vstack([np.eye(3),-np.eye(3)])]
worst=[]
for k in WILD_TAILS:
 for leg in LEGS:
  m=build(tail=k,legs=leg,head='loggerhead',neck='beta_sage',eyes='amber_round')
  B=m['frames']['body'];T=m['anatomy_spec']
  for t in np.arange(16)/16:
   p=pose_at(t,leg);R=A.rz(p.body_roll)@A.rx(-T.tilt-p.body_pitch);center=A.V(0,T.rim,0)+A.V(*p.body); Q=R@B.R.T
   for solid,o in zip(m['prims'],m['owner']):
    if o!='tail':continue
    a=Q@(solid['a']-B.c)+center
    if solid['kind']==1:
     b=Q@(solid['b']-B.c)+center;y=min(a[1]-solid['r1'],b[1]-solid['r2'])
    else:E=solid['E']@Q.T;y=a[1]-np.linalg.norm(E[:,1]*solid['b'])
    worst.append((float(y),k,leg,float(t)))
print('minimum walking nominal clearance',sorted(worst)[:3],flush=True)
for k in WILD_TAILS:
 for shell in ['A','F','C','J']:
  m=build(tail=k,shell=shell,head='loggerhead',neck='beta_sage',legs='balanced',eyes='amber_round')
  points=[v for s,o in zip(m['prims'],m['owner']) if o=='tail' and not s.get('tail_socket',True) for v in points_for(s)]
  d,_=SH.sample(P,m['shell'],points)
  print(k,shell,'min sampled distal shell clearance',round(float(d.min()),2),flush=True)
m=build(tail='alligator',head='loggerhead',neck='beta_sage',legs='balanced',eyes='amber_round',wrinkles='ancient')
old=np.asarray(Image.open('../Great_Tortoise_Tail_Review_24/tail_review24/alligator_side.png').convert('RGBA'))
new=paint.render(m,-90,size=(276,205),pivot=(138,146))['rgba']
print('Approved natural tail pixels unchanged',np.array_equal(old,new))
