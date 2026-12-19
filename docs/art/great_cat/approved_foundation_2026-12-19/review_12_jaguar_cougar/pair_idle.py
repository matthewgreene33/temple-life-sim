from pathlib import Path
import copy,json
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import jaguar_review as J,cougar_review as C
HERE=Path(__file__).parent;N=12
SPECIES={'jaguar':J,'cougar':C}
for key,T in SPECIES.items():
 rest=copy.deepcopy(T.POSES['ambush'])
 for i in range(N):
  a=2*np.pi*i/N;b=.5-.5*np.cos(a);p=copy.deepcopy(rest)
  p.update(S=rest['S']+1.9*b,H=rest['H']+.65*b,head=[0,rest['head'][1]+1.20*b,rest['head'][2]-.5*b],pitch=rest['pitch']+1.25*b,yaw=rest['yaw']-1.5*np.sin(a),gape=3+6*b,ik=True,
           front_shift=[0,0,.42*b],rear_shift=[0,0,0],tail_yaw=20*np.sin(a)+4*np.sin(2*a),tail_pitch=7*np.sin(a)-4*np.sin(2*a),tail_curl=13*np.sin(2*a),paw_pitch=[0,0],paw_yaw=[0,0],claw_extension=[0,0],mane='none',tuft=False)
  T.POSES[f'{key}_{i:02}']=p
def run(k):
 key,i,yaw,view=k;T=SPECIES[key];code=f'{key}_{i:02}';return T.render((code,yaw,18,f'{code}_{view}'))
def check(key):
 T=SPECIES[key];r=T.make_model(f'{key}_00')[0].sockets;mx=0;ml=0
 for i in range(N):
  s=T.make_model(f'{key}_{i:02}')[0].sockets;assert set(s)==set(r)
  for side in ['L','R']:
   for name in ['forepaw','hindpaw']:
    k=side+'_'+name;mx=max(mx,np.linalg.norm(np.array(r[k])-np.array(s[k])))
   for a,b in [('shoulder','elbow'),('elbow','forepaw'),('hip','stifle'),('stifle','hock')]:
    a=side+'_'+a;b=side+'_'+b
    ml=max(ml,abs(np.linalg.norm(np.array(s[a])-s[b])-np.linalg.norm(np.array(r[a])-r[b])))
 assert mx<1e-6 and ml<1e-6
 return dict(max_paw_drift=mx,max_chain_length_drift=ml,sockets=len(r))
if __name__=='__main__':
 import argparse
 a=argparse.ArgumentParser();a.add_argument('--quick',action='store_true');a.add_argument('--workers',type=int,default=7);a=a.parse_args()
 jobs=[(key,i,yaw,view) for key in SPECIES for i in ([0] if a.quick else range(N)) for yaw,view in [(25,'battle'),(90,'side')]]
 checks={key:check(key) for key in SPECIES}
 if J.serpent_gpu.name():out=[run(k) for k in jobs]
 else:
  with ProcessPoolExecutor(max_workers=a.workers) as pool:out=list(pool.map(run,jobs))
 (HERE/('quick_manifest.json' if a.quick else 'manifest.json')).write_text(json.dumps(dict(status='review',game_yaw=-25,local_camera_yaw=25,pitch=18,duration_ms=143,pose_checks=checks,frames=out,poses={key:T.POSES for key,T in SPECIES.items()}),indent=2))
