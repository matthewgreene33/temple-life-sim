"""Sample the externally gated neck region of each candidate across four shell/rim families."""
from generate import build
from tortoise import engine as E, shell as SH, anatomy as A
from tortoise.necks import NECKS
import numpy as np,json
from pathlib import Path
records={}
for id in NECKS:
 for shell,rim in [('B','R0'),('C','R0'),('D','R0'),('H','B3'),('F','B4')]:
  m=build(neck=id,shell=shell,rim_profile=rim);f=m['frames']['body'];sp=m['spec'].shell;pts=[]
  for p,o in zip(m['prims'],m['owner']):
   if o!='neck':continue
   if p['kind']==0:
    phi=np.linspace(0,np.pi,25);theta=np.arange(48)*2*np.pi/48;ph,th=np.meshgrid(phi,theta);u=np.stack([np.sin(ph)*np.cos(th),np.sin(ph)*np.sin(th),np.cos(ph)],axis=-1).reshape(-1,3);pts.append(p['a']+(u*p['b'])@p['E']);continue
   a,b=p['a'],p['b'];v=b-a;v/=np.linalg.norm(v);u=np.cross(v,[1.,0,0]);u/=np.linalg.norm(u);w=np.cross(v,u);ang=np.arange(48)*2*np.pi/48;dirs=np.cos(ang)[:,None]*u+np.sin(ang)[:,None]*w
   pts.extend((1-t)*a+t*b+dirs*((1-t)*p['r1']+t*p['r2']) for t in np.linspace(0,1,9))
  pts=np.concatenate(pts);x,y,z=((pts-f.c)@f.R).T;pts=pts[(z>sp.Lf*.60+.05)&(abs(x)<sp.W*.60-.05)];after,_=SH.sample(E.lib(),m['shell'],pts)
  records[id+'/'+shell]={'samples':len(pts),'inside_shell':int((after<-.001).sum()),'min_distance':float(after.min()) if len(after) else None}
  assert np.isfinite(E.pack(m['prims'])['R']).all()
assert NECKS['beta_sage'].points==A.B().neck and NECKS['beta_sage'].radii==A.B().nrad
Path('neck_review/socket_checks.json').write_text(json.dumps(records,indent=2));print('cases',len(records),'sampled',sum(r['samples'] for r in records.values()),'intersection cases',[(k,r['inside_shell']) for k,r in records.items() if r['inside_shell']])
