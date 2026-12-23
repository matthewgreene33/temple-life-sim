"""Original SDF cat combat motion. Review only. No gameplay changes."""
from pathlib import Path
import json, copy, math, os
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.interpolate import PchipInterpolator
import tiger_review as T
HERE=Path(__file__).parent
REST=copy.deepcopy(T.POSES['ambush'])
def idle(t):
 # ~1.7s breathing cycle with planted paws; tail distal sections lag/flip.
 a=2*np.pi*t;b=.5-.5*np.cos(a);p=copy.deepcopy(REST)
 p.update(S=REST['S']+2.15*b,H=REST['H']+.65*b,head=[0,REST['head'][1]+1.35*b,REST['head'][2]-.55*b],pitch=REST['pitch']+1.25*b,yaw=REST['yaw']-1.5*np.sin(a),gape=3.0+6.0*b,ik=True,
  front_shift=[0,0,.42*b],rear_shift=[0,0,0],tail_yaw=20*np.sin(a)+4*np.sin(2*a),tail_pitch=7*np.sin(a)-4*np.sin(2*a),tail_curl=13*np.sin(2*a),paw_pitch=[0,0],paw_yaw=[0,0],claw_extension=[0,0])
 return p

# t, S, H, head_y, head_z, head_pitch, gape, front shift x,z, near striking paw x,y,z, paw pitch,yaw, claw flex, tail yaw,pitch,curl
# Far forepaw and rear feet stay on their original ground contacts. At strike the right paw sweeps inward.
SWIPE=np.array([
 [0,34,46,29,40.5,-3,3,0,0,13,2.65,28,0,0,0,0,0,0],
 [.12,36,46,31,39.5,-5,7,-.7,-1,15,6,25,-12,8,.10,8,3,4],
 [.25,40,45.3,35,38,-8,13,-2,-2,21,25,22,-35,12,.72,17,8,5],
 [.34,41,45,36.5,39,-10,16,-2.6,.5,23,32,27,-36,9,1,21,11,-6],
 [.43,37,46,33,43,2,13,-1.7,5.0,15,23,42,-24,-12,1,7,4,-12],
 [.50,35,46.5,31,46,5,13,-2,9,-7,15,48,-11,-30,1,-14,-6,-10],
 [.58,34,46,30,45,4,8,-1,6,-4,8,42,7,-36,.86,-20,-10,2],
 [.70,35,46,31,42,0,6,-.8,3.0,9,8,34,-3,-10,.45,-10,-3,10],
 [.84,34.5,46,29.8,41,-2,4,-.3,.8,13,3,29,-2,0,.05,-2,0,5],
 [1,34,46,29,40.5,-3,3,0,0,13,2.65,28,0,0,0,0,0,0],
],float)
# t, S,H, head_y,head_z,pitch,gape, front shift x,z, tail yaw,pitch,curl.
BITE=np.array([
 [0,34,46,29,40.5,-3,3,0,0,0,0,0],
 [.15,37,45,33,36,-9,12,0,-2,10,4,4],
 [.28,39,44.7,36,35,-15,43,0,-3,18,7,8],
 [.39,35.5,46,32,45,-5,49,0,4,7,1,-6],
 [.48,33.5,46.5,28.8,50,5,16,0,7,-12,-7,-6],
 [.53,33,46.5,28,51,7,0,0,7,-18,-4,-3],
 [.61,34,46,29,48,5,0,0,5,-14,-1,3],
 [.75,36,45.8,31,43,0,5,0,2,-6,3,6],
 [.88,34.5,46,29.8,41,-2,4,0,.6,-2,1,3],
 [1,34,46,29,40.5,-3,3,0,0,0,0,0]
],float)
def sample(keys,t):return PchipInterpolator(keys[:,0],keys[:,1:],axis=0)(t)
def swipe(t):
 s,h,hy,hz,pitch,gape,sx,sz,x,y,z,pp,py,claw,ty,tp,tc=sample(SWIPE,t)
 p=copy.deepcopy(REST);p.update(S=float(s),H=float(h),head=[sx*.65,float(hy),float(hz)],pitch=float(pitch),gape=max(0,float(gape)),
 front_shift=[float(sx),0,float(sz)],rear_shift=[float(sx*.18),0,float(sz*.13)],ik=True,
 tail_yaw=float(ty),tail_pitch=float(tp),tail_curl=float(tc),paw_pitch=[0,float(pp)],paw_yaw=[0,float(py)],claw_extension=[0,float(np.clip(claw,0,1))])
 p['front'][1]=[float(x),float(y),float(z)]
 # Strong lateral pole preserves anatomy; swing-side elbow bends rearward and tracks the swipe.
 p['elbow'][1]=[12+max(0,float(y)-3)*.29,13+max(0,float(y)-3)*.37,13+float(sz)*.65]
 return p
def bite(t):
 s,h,hy,hz,pitch,gape,sx,sz,ty,tp,tc=sample(BITE,t)
 p=copy.deepcopy(REST);p.update(S=float(s),H=float(h),head=[float(sx),float(hy),float(hz)],pitch=float(pitch),gape=max(0,float(gape)),ik=True,
 front_shift=[float(sx),0,float(sz)],rear_shift=[0,0,float(sz*.14)],tail_yaw=float(ty),tail_pitch=float(tp),tail_curl=float(tc),paw_pitch=[0,0],paw_yaw=[0,0],claw_extension=[0,0])
 return p

# Explicit timings, attack events marked for art review only.
SCHEDULE={
 'idle':dict(times=[i/12 for i in range(12)],ms=[143]*12,impact=None),
 'swipe':dict(times=[0,.09,.18,.25,.34,.43,.50,.58,.67,.77,.88,1],ms=[90,90,80,75,65,55,125,80,85,90,95,150],impact=6),
 'bite':dict(times=[0,.12,.22,.28,.39,.48,.53,.61,.75,.88,1],ms=[90,90,80,70,60,55,120,85,90,100,150],impact=6),
}
for move,spec in SCHEDULE.items():
 for i,t in enumerate(spec['times']):
  T.POSES[f'{move}_{i:02}']={'idle':idle,'swipe':swipe,'bite':bite}[move](t)
def jobs(quick=False):
 if quick:
  return [(f'{move}_{i:02}',yaw,18,f'{move}_{i:02}_{view}') for move,i in [('idle',0),('idle',6),('swipe',4),('swipe',6),('swipe',7),('bite',4),('bite',6)] for view,yaw in [('battle',25),('side',90)]]
 return [(f'{move}_{i:02}',yaw,18,f'{move}_{i:02}_{view}') for move,spec in SCHEDULE.items() for i in range(len(spec['times'])) for view,yaw in [('battle',25),('side',90)]]
def check_poses():
 # Strictly check anchors and measured IK lengths before long batch.
 r,_,_,rest_tail=T.make_model('idle_00');ref=r.sockets
 ref_length=lambda a,b:np.linalg.norm(np.array(ref[a])-np.array(ref[b]))
 max_drift=0.;max_tail=0.
 for move,spec in SCHEDULE.items():
  for i in range(len(spec['times'])):
   code=f'{move}_{i:02}';s,_,_,line=T.make_model(code);p=T.POSES[code];S=s.sockets
   assert set(S)==set(ref)
   # Fixed per-side approved stance lengths; different side lengths inherited from static candidate.
   for side in ['L','R']:
    for a,b in [('shoulder','elbow'),('elbow','forepaw'),('hip','stifle'),('stifle','hock')]:
     assert abs(np.linalg.norm(np.array(S[side+'_'+a])-np.array(S[side+'_'+b]))-ref_length(side+'_'+a,side+'_'+b))<1e-6,(code,side,a,b)
    for kind in ['fore','hind']:
     if move=='swipe' and side=='R' and kind=='fore':continue
     drift=np.linalg.norm(np.array(S[side+'_'+kind+'paw'])-np.array(ref[side+'_'+kind+'paw']))
     max_drift=max(max_drift,drift)
   max_tail=max(max_tail,abs(np.linalg.norm(np.diff(line,axis=0),axis=1).sum()-np.linalg.norm(np.diff(rest_tail,axis=0),axis=1).sum()))
 print('ANCHOR AND LENGTH TEST',max_drift,max_tail,flush=True)
 assert max_drift<.02,(max_drift,'planted paw drift')
 assert max_tail<1e-7
 return dict(max_planted_paw_drift=max_drift,max_tail_length_drift=max_tail)
if __name__=='__main__':
 import argparse
 parser=argparse.ArgumentParser();parser.add_argument('--quick',action='store_true');parser.add_argument('--workers',type=int,default=6);a=parser.parse_args()
 check=check_poses();J=jobs(a.quick)
 # Avoid creating simultaneous GPU contexts. CPU workers reuse the project's fallback.
 if T.serpent_gpu.name():r=[T.render(j) for j in J]
 else:
  with ProcessPoolExecutor(max_workers=a.workers) as ex:r=list(ex.map(T.render,J))
 (HERE/('quick_manifest.json' if a.quick else 'manifest.json')).write_text(json.dumps(dict(status='prototype',game_yaw=-25,local_camera_yaw=25,pitch=18,schedule=SCHEDULE,pose_checks=check,poses={j[0]:T.POSES[j[0]] for j in J},frames=r),indent=2))
