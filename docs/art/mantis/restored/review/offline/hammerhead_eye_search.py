from anat import *
import mantis.generator as GG
from mantis import engine as N
from sdf3d import E
import itertools
s0=Spec(head='hammerhead');pv={y:GG.head_pivot(replace(s0,yaw=y),(120,138)) for y in Y4};SK=np.array([0,46.,14])
def flat(c,r):
    out=[]
    for y in Y4:
        for s in(-1,1):
            q=N.capture([E('eyes',SK+[s*c[0],c[1],c[2]],r)],y,None,pv[y])['idx']>0;yy,xx=np.nonzero(q);h=yy.max()-yy.min()+1;w=xx.max()-xx.min()+1
            t=q[yy.min()].sum();b=q[yy.max()].sum();l=q[:,xx.min()].sum();R=q[:,xx.max()].sum();out.append((t/w,b/w,l/h,R/h))
    return np.array(out)
c0=A.HEAD['hammerhead']['eye'];print(c0,np.round(flat(c0['c'],c0['r']),2).tolist())
res=[]
for rx,ry,rz in itertools.product((3.3,3.4,3.6,3.8,3.9),(3.3,3.4,3.6,3.8,3.9),(3.3,3.5,3.7,3.9)):
    for dx in(-.35,-.2,0,.2,.35):
        for dy in(-.3,-.15,0,.15,.3):
            for dz in(-.3,0,.3):
                c=[c0['c'][0]+dx,c0['c'][1]+dy,c0['c'][2]+dz];F=flat(c,(rx,ry,rz));bad=np.maximum(0,F-.56)*10+np.maximum(0,.25-F)*6      # want edges about half the width: neither flat nor a nub
                res.append((round(float((bad**2).sum())+.6*(abs(rx-3.6)+abs(ry-3.6)+abs(rz-3.5)+abs(dx)+abs(dy)+abs(dz)),3),round(float(F.max()),2),[round(q,2) for q in c],(rx,ry,rz)))
res.sort(key=lambda q:q[0]);print(*res[:6],sep='\n')
json.dump(res[0],open('/tmp/rd.json','w'))
