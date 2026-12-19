"""Lion body and mane candidate on the Great Cat stalking idle."""
from pathlib import Path
import copy, json
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import lion_review as T
HERE=Path(__file__).parent;REST=copy.deepcopy(T.POSES['ambush'])
N=12
def idle(t):
 a=2*np.pi*t;b=.5-.5*np.cos(a);p=copy.deepcopy(REST)
 p.update(S=REST['S']+2.15*b,H=REST['H']+.65*b,head=[0,REST['head'][1]+1.35*b,REST['head'][2]-.55*b],pitch=REST['pitch']+1.25*b,yaw=REST['yaw']-1.5*np.sin(a),gape=3+6*b,ik=True,
 front_shift=[0,0,.42*b],rear_shift=[0,0,0],tail_yaw=20*np.sin(a)+4*np.sin(2*a),tail_pitch=7*np.sin(a)-4*np.sin(2*a),tail_curl=13*np.sin(2*a),paw_pitch=[0,0],paw_yaw=[0,0],claw_extension=[0,0],mane='cascading',tuft=True)
 return p
for i in range(N):T.POSES[f'lion_{i:02}']=idle(i/N)
# Same anatomy without mane for a silhouette / compatibility review.
T.POSES['lion_bare']=dict(idle(0),mane='none')
def jobs(quick=False):
 q=[('lion_00',25,18,'lion_00_battle'),('lion_00',90,18,'lion_00_side'),('lion_bare',25,18,'lion_bare_battle'),('lion_bare',90,18,'lion_bare_side')]
 if quick:return q
 return [(f'lion_{i:02}',yaw,18,f'lion_{i:02}_{view}') for i in range(N) for yaw,view in [(25,'battle'),(90,'side')]]+q[-2:]
def check():
 ref,_,_,tail=T.make_model('lion_00');r=ref.sockets;length=lambda a,b:np.linalg.norm(np.array(r[a])-np.array(r[b]));max_drift=0;max_len=0
 for i in range(N):
  s,_,_,line=T.make_model(f'lion_{i:02}');assert set(s.sockets)==set(r)
  for side in ['L','R']:
   for k in ['forepaw','hindpaw']:
    max_drift=max(max_drift,np.linalg.norm(np.array(s.sockets[side+'_'+k])-np.array(r[side+'_'+k])))
   for x,y in [('shoulder','elbow'),('elbow','forepaw'),('hip','stifle'),('stifle','hock')]:
    max_len=max(max_len,abs(np.linalg.norm(np.array(s.sockets[side+'_'+x])-np.array(s.sockets[side+'_'+y]))-length(side+'_'+x,side+'_'+y)))
 assert max_drift<1e-6 and max_len<1e-6
 return dict(max_paw_drift=max_drift,max_chain_length_drift=max_len)
if __name__=='__main__':
 import argparse
 p=argparse.ArgumentParser();p.add_argument('--quick',action='store_true');p.add_argument('--workers',type=int,default=6);a=p.parse_args();c=check();J=jobs(a.quick)
 if T.serpent_gpu.name():res=[T.render(j) for j in J]
 else:
  with ProcessPoolExecutor(max_workers=a.workers) as e:res=list(e.map(T.render,J))
 (HERE/('quick_manifest.json' if a.quick else 'manifest.json')).write_text(json.dumps(dict(status='review',game_yaw=-25,local_camera_yaw=25,pitch=18,frames=res,poses={k:T.POSES[k] for k,_,_,_ in J},duration_ms=143,pose_checks=c),indent=2))
