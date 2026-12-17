from reg import *
from hd import PV,T
import pickle
def spec(k,n,y):
    s=Spec(material='chitin',jaw_material='pale_chitin',eyes='gold',yaw=y,remove=('body','arm'),blade='steel')
    if k=='scythe':return replace(s,scythe=n,remove=(),arm_material='arm_chitin',jaw_material='')
    if k!='jaw':s=replace(s,jaw_material='')
    return replace(s,**{{'head':'head','eye':'eyes','jaw':'jaw','antenna':'antenna'}[k]:n.replace('_new','').replace('_old','')})
def cell(k,n,y,ref=None):
    f=render(spec(k,n,y),pivot=(120,138) if k=='scythe' else PV[y]);im=f.rgb;t,val=T[k,n,y];best=None;m=(im!=BG).any(-1)
    for dy in range(-9,10):
        for dx in range(-4,5):
            q=np.roll(t,(dy,dx),(0,1));vv=np.roll(val,(dy,dx),(0,1));e=int(((q!=im).any(-1)&vv).sum())
            if best is None or e<best[0]:best=(e,dy,dx,q,vv)
    e,dy,dx,q,vv=best;qm=(q!=BG).any(-1);q=q.copy();q[~vv]=BG;im2=im.copy();im2[~vv]=BG
    return dict(diff=e,sil=int(((qm!=m)&vv).sum()),n=int((qm&vv).sum()),t=q,im=im2,f=f,d=(q!=im2).any(-1))
REJ='trident axe corkscrew scorpion cage sickles crescent_scythe spiral spiral_old'.split()
def keys(k):
    from collections import defaultdict
    o=defaultdict(list)
    for a,n,y in T:
        if a==k:o[n].append(y)
    return {n:v for n,v in o.items() if (k=='eye' or n not in REJ) and (k,n)!=('scythe','crescent')}
if __name__=='__main__':
    for k in (sys.argv[1:] or ['head','eye','jaw','antenna','scythe']):
        for n,ys in keys(k).items():
            R=[cell(k,n,y) for y in sorted(ys,key=Y4.index)];print(k,n,[(r['diff'],r['sil'],r['n']) for r in R],flush=True)
