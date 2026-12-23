from pathlib import Path
import copy,json,math
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import lion_review as L,tiger_review as T,jaguar_review as J,cougar_review as C,cheetah_review as E
from great_cat import Model
HERE=Path(__file__).parent
SPECIES={'lion':L,'tiger':T,'jaguar':J,'cougar':C,'cheetah':E}
# Preserve the species identity and width direction, and lower the croup relative to shoulders.
# Pose measurements are in original model units, not a new global game scale.
CHANGES={
'lion':dict(S=39,H=42.5,head=[0,32.5,40],pitch=-4,yaw=-24,front=[[-14,2.65,34],[13.5,2.65,24]],elbow=[[-12.2,15.7,13],[12,16.2,10.5]],rear=[[-9.4,2.65,-27],[9.4,2.65,-31]],knee=[[-9.4,22,-13],[9.4,23,-16]],hock=[[-10.2,9,-30],[10.2,10,-33]],mane='cascading',tuft=True),
'tiger':dict(S=38.5,H=43,head=[0,32,43],pitch=-4,yaw=-25,front=[[-14,2.65,36],[13,2.65,25]],elbow=[[-12,16,13],[12,16.3,11]],rear=[[-10,2.65,-29],[10,2.65,-33]],knee=[[-10,23,-14],[10,23,-18]],hock=[[-11,9,-32],[11,10,-35]]),
'jaguar':dict(S=36,H=39.7,head=[0,29.8,34],pitch=-3,yaw=-23,front=[[-14.1,2.65,29],[13.3,2.65,21]],elbow=[[-13,14,10],[12.5,14.5,8.5]],rear=[[-10.4,2.65,-25],[10.4,2.65,-29]],knee=[[-10,20,-10],[10,20.7,-14]],hock=[[-10.8,8.5,-27],[10.8,9,-30]],mane='none',tuft=False),
'cougar':dict(S=40,H=43.5,head=[0,34.5,40],pitch=-3,yaw=-24,front=[[-10.6,2.65,34],[10.2,2.65,24]],elbow=[[-9,16,13],[9,17,11]],rear=[[-8.9,2.65,-29],[8.9,2.65,-34]],knee=[[-8.5,22,-12],[8.5,23,-15]],hock=[[-9.2,9.5,-31],[9.2,10,-36]],mane='none',tuft=False),
'cheetah':dict(S=43.5,H=46.5,head=[0,36.8,41.6],pitch=-3,yaw=-26,front=[[-9.6,2.65,36],[9.4,2.65,25]],elbow=[[-8.2,19,13],[8.0,20,10.8]],rear=[[-7.4,2.65,-28],[7.4,2.65,-33]],knee=[[-7.5,24,-12],[7.5,25,-15]],hock=[[-7.8,11,-30],[7.8,12,-35]],mane='none',tuft=False)}
WIDTH={'lion':1.14,'tiger':1.16,'cheetah':1.13,'jaguar':1.0,'cougar':1.04}
def thick_model(m):
 class ThickModel(Model):
  def ell(self,p,r,b=1.0,who='hide',R=None,cut=None):
   if who in ('foreleg','hindleg'):r=np.array(r)*[m,1,m]
   if who in ('paw','toe'):r=np.array(r)*[1+.70*(m-1),1,1+.70*(m-1)]
   return super().ell(p,r,b,who,R,cut)
 return ThickModel
N=12;POSES={}
for species,Tm in SPECIES.items():
 Tm.Model=thick_model(WIDTH[species]);old=copy.deepcopy(Tm.POSES['ambush']);p=copy.deepcopy(old);p.update(CHANGES[species]);p.update(gape=1.0,ik=True,paw_pitch=[0,0],paw_yaw=[-3,4],claw_extension=[0,0]);Tm.POSES['ambush']=copy.deepcopy(p)
 POSES[species]={'old':old,'new':p}
 for i in range(N):
  a=2*np.pi*i/N;breath=.5-.5*np.cos(a);q=copy.deepcopy(p);q.update(S=p['S']+1.45*breath,H=p['H']+.48*breath,head=[0,p['head'][1]+.83*breath,p['head'][2]-.37*breath],pitch=p['pitch']+.65*breath,yaw=p['yaw']-1.15*np.sin(a),gape=1+5*breath,front_shift=[0,0,.30*breath],rear_shift=[0,0,0],tail_yaw=14*np.sin(a)+3*np.sin(2*a),tail_pitch=4*np.sin(a)-3*np.sin(2*a),tail_curl=10*np.sin(2*a));Tm.POSES[f'{species}_{i:02}']=q
# Transfer the approved tiger curves relative to the new reference posture.
from attack_curves import SWIPE,BITE
from scipy.interpolate import PchipInterpolator
sp='tiger';tm=SPECIES[sp];base=tm.POSES['tiger_00']
ATTACKS={'swipe':(SWIPE,[0,.09,.18,.25,.34,.43,.50,.58,.67,.77,.88,1],[90,90,80,75,65,55,125,80,85,90,95,150]),
'bite':(BITE,[0,.12,.22,.28,.39,.48,.53,.61,.75,.88,1],[90,90,80,70,60,55,120,85,90,100,150])}
for action,(keys,times,ms) in ATTACKS.items():
 for i,t in enumerate(times):
  if i in [0,len(times)-1]:
   q=copy.deepcopy(base)
  else:
   vals=PchipInterpolator(keys[:,0],keys[:,1:],axis=0)(t);d=vals-keys[0,1:];q=copy.deepcopy(base)
   q.update(S=base['S']+d[0],H=base['H']+d[1],head=[d[6]*.65,base['head'][1]+d[2],base['head'][2]+d[3]],pitch=base['pitch']+d[4],gape=max(1,base['gape']+d[5]),front_shift=[d[6],0,d[7]],rear_shift=[d[6]*.16,0,d[7]*.14])
   if action=='swipe':
    q['front'][1]=(np.array(base['front'][1])+d[8:11]).tolist()
    q['paw_pitch']=[0,float(d[11])];q['paw_yaw']=[-3,float(4+d[12])];q['claw_extension']=[0,float(np.clip(vals[13],0,1))]
    fy=q['front'][1][1];q['elbow'][1]=[base['elbow'][1][0]+max(0,fy-3)*.29,base['elbow'][1][1]+max(0,fy-3)*.37,base['elbow'][1][2]+d[7]*.65]
    q.update(tail_yaw=float(d[14]),tail_pitch=float(d[15]),tail_curl=float(d[16]))
   else:q.update(tail_yaw=float(d[8]),tail_pitch=float(d[9]),tail_curl=float(d[10]))
  tm.POSES[f'{action}_{i:02}']=q
# Lion's threat pose: braced chest and lifted, roaring articulated head.
q=copy.deepcopy(SPECIES['lion'].POSES['lion_00']);q.update(S=47,H=43.5,head=[0,47.5,36.0],pitch=-27,yaw=-21,gape=40,front=[[-14,2.65,30],[13.5,2.65,23]],elbow=[[-12.2,22,15],[12,23,14]],tail_yaw=-14,tail_pitch=9,tail_curl=-4)
SPECIES['lion'].POSES['roar_00']=q
def render(job):
 sp,i,yaw,v=job
 code=f'{sp}_{i:02}' if isinstance(i,int) else i
 return SPECIES[sp].render((code,yaw,18,f'{code}_{v}'))
def checks():
 out={}
 for sp,Tm in SPECIES.items():
  refs=Tm.make_model(f'{sp}_00')[0].sockets;mx=0;ml=0
  for i in range(N):
   s=Tm.make_model(f'{sp}_{i:02}')[0].sockets
   assert set(s)==set(refs) and len(s)==51
   for side in ['L','R']:
    for name in ['forepaw','hindpaw']:
     k=side+'_'+name;mx=max(mx,np.linalg.norm(np.array(refs[k])-np.array(s[k])))
    for a,b in [('shoulder','elbow'),('elbow','forepaw'),('hip','stifle'),('stifle','hock')]:
     a=side+'_'+a;b=side+'_'+b;ml=max(ml,abs(np.linalg.norm(np.array(s[a])-s[b])-np.linalg.norm(np.array(refs[a])-refs[b])))
  assert mx<1e-5 and ml<1e-5,(sp,mx,ml)
  out[sp]={'paw_drift':mx,'chain_length_drift':ml,'sockets':len(refs)}
 return out
if __name__=='__main__':
 import argparse
 p=argparse.ArgumentParser();p.add_argument('--quick',action='store_true');p.add_argument('--workers',type=int,default=7);a=p.parse_args();c=checks()
 jobs=[(sp,i,25,'battle') for sp in SPECIES for i in ([0] if a.quick else range(N))]+[(sp,0,90,'side') for sp in SPECIES]
 if not a.quick:
  jobs += [('tiger',f'{act}_{i:02}',25,'battle') for act,(_,times,_) in ATTACKS.items() for i in range(len(times))]+[('tiger','swipe_06',90,'side'),('tiger','bite_04',90,'side'),('lion','roar_00',25,'battle'),('lion','roar_00',90,'side')]
 if L.serpent_gpu.name():out=[render(k) for k in jobs]
 else:
  with ProcessPoolExecutor(max_workers=a.workers) as pool:out=list(pool.map(render,jobs))
 (HERE/('quick_manifest.json' if a.quick else 'manifest.json')).write_text(json.dumps(dict(status='review',game_yaw=-25,local_yaw=25,pitch=18,duration_ms=143,poses={k:v.POSES for k,v in SPECIES.items()},checks=c,frames=out),indent=2))
