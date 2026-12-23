import copy,sys
import numpy as np
from polish_run import thick_model
import tiger_review as T
T.Model=thick_model(1.16)
ref=copy.deepcopy(T.POSES['walk_rest'])
ref.update(yaw=0,ik=False)
T.POSES['movement_original']=ref
def pose(name,S,H,head,pitch,front,rear):
 p=copy.deepcopy(ref);p.update(S=S,H=H,head=head,pitch=pitch,front=front,rear=rear)
 for i,a in enumerate((-1,1)):
  sh=np.array([a*10.2,ref['S']-12.7,19.5]);hip=np.array([a*7.8,ref['H']-10.3,-25])
  e,f,k,h,r=[np.array(ref[x][i]) for x in ['elbow','front','knee','hock','rear']]
  ns=sh+[0,S-ref['S'],0];nh=hip+[0,H-ref['H'],0]
  el,fp=T.two_link(ns,front[i],np.linalg.norm(sh-e),np.linalg.norm(e-f),e)
  target=np.array(rear[i])+h-r
  knee,hock=T.two_link(nh,target,np.linalg.norm(hip-k),np.linalg.norm(k-h),k)
  p['elbow'][i]=el.tolist();p['front'][i]=fp.tolist()
  p['knee'][i]=knee.tolist();p['hock'][i]=hock.tolist()
  assert np.allclose(hock,target)
  assert np.allclose(fp,front[i])
 T.POSES['movement_'+name]=p
pose('level',46,44,(0,45,39),-4,[[-10,2.65,25],[10,2.65,19]],[[-9,2.65,-29],[9,2.65,-24]])
pose('reach',45,44,(0,43,43),-3,[[-10.5,2.65,29],[10,2.65,14]],[[-9,2.65,-24],[9,2.65,-33]])
pose('alert',46,44,(0,44,40.5),-14,[[-10,2.65,28],[10,2.65,17]],[[-9,2.65,-25],[9,2.65,-32]])
T.H += 32
for v,yaw in [('front',0),('side',90),('rear',180)]:
 if v==sys.argv[1]:
  for p in ['alert']:
   code='movement_'+p
   T.render((code,yaw,36,'movement_camera_'+v))




