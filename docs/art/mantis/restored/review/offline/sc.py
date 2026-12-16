from hd import *
import json,os,time,collections
sys.path.insert(0,'/home/claude/work/out/mantis_restored/mantis/core')
from blade import Flat
from concurrent.futures import ProcessPoolExecutor
ARM=['2f2510','4c612f','65783c','808f4b','99a65a','b0bc69'];STEEL=['333944','78848d','97a5ae','b6c6cf','d6e8f0','e5faff'];BRASS=['3d1012','7e5433','9c7243','b99454','d7b166','f4cb78'];WRAP=['160c0e','3e2f28','4c3c34','5b4a40','6a584c','7a685a']
P0=model(anatomy=True);FIX=('body','head','eyes','mandibles','antennae')
def names(st):return (0,90,-90,180) if st in('sword','scimitar') else (0,90)
BASE={}
def base(y):
    if y not in BASE:
        best=np.full((192,240),np.inf);c=np.zeros((192,240),int)
        for k in FIX:
            i,z=frc.part(P0[k],y);m=(i>0)&(z<best);c[m]=i[m]+(10 if k=='eyes' else 0);best[m]=z[m]
        BASE[y]=(c,best)
    return BASE[y]
def tg(st):
    o={}
    for y in names(st):
        t,v_=T['scythe',st,y];g=np.zeros((192,240),int)
        for off,p in((0,GREEN),(10,GOLD),(20,ARM),(30,STEEL),(40,BRASS),(50,WRAP)):
            m=idxmap(t,p);g[m>0]=m[m>0]+off
        o[y]=(g,v_)
    return o
WR={s:P0['arm_left' if s>0 else 'arm_right'][2].args[1] for s in(-1,1)}
LOFF={1:20,2:30,3:40,4:50}
def prims(D,s,kind):
    out=[]
    pts=D['pts'];w=WR[s]
    if kind==1:out=list(P0['arm_left' if s>0 else 'arm_right'][:3])
    for e in D['edges']:
        if e[2]!=kind:continue
        a,b=pts[e[0]],pts[e[1]];A=w+v(-s*a[0],a[1],a[2]);B=w+v(-s*b[0],b[1],b[2]);l=np.linalg.norm(A-B);ra=min(a[3],b[3]+l*.98);rb=min(b[3],ra+l*.98)
        if len(e)>4 and e[4]<.995:
            n=D['nrm'][str(kind)];out.append(Flat('a',A,B,ra,rb,v(-s*n[0],n[1],n[2]),max(.12,e[4]),blend=max(0.,e[3])))
        else:out.append(C('a',A,B,ra,rb,blend=max(0.,e[3])))
    return out
def kinds(D):return sorted({1}|{e[2] for e in D['edges']})
def render(D,ys,kk=None):
    return {(k,s,y):frc.part(prims(D,s,k),y) for k in (kk or kinds(D)) for s in(-1,1) for y in ys}
def comp(R,ks,y):
    c,b=base(y);c=c.copy();b=b.copy()
    for k in ks:
        for s in(1,-1):
            i,z=R[k,s,y];m=(i>0)&(z<b);c[m]=i[m]+LOFF[k];b[m]=z[m]
    return c
def loss(R,ks,G):
    e=0
    for y,(g,val) in G.items():
        c=comp(R,ks,y);bad=(c!=g)&val;e+=int(bad.sum())+int(((c//10!=g//10)&val|((c>0)!=(g>0))&val).sum())
    return e
def start(st):
    f=f'sc_{st}.json'
    if os.path.exists(f):return up(json.load(open(f)),st)
    d=json.load(open('/home/claude/work/src/scythe_fit.json'))[st];D=dict(pts=[[round(x*20)/20 for x in p] for p in d['points']],edges=[[int(e[0]),int(e[1]),int(e[2]),0. if i else 0.] for i,e in enumerate(d['edges'])])
    for p in D['pts']:p[3]=max(.1,p[3])
    if st in('sword','scimitar'):
        n=len(D['pts']);D['pts']+= [[.4,-1.,-.2,1.5],[1.,-3.,.4,1.3]];D['edges'].append([n,n+1,4,0.])
    return up(D,st)
def up(D,st):
    D.setdefault('nrm',{'1':[0,0,1],'2':[0,0,1]})
    for e in D['edges']:
        if len(e)<5:e.append((.5 if e[2]==2 else .7 if st in('cleaver','saw','thorn') else 1.) if e[2] in(1,2) else 1.)
    return D
def solve(a):
    st,seed,Tm=a;rng=np.random.default_rng(seed);G=tg(st);D=start(st);ks=kinds(D);ys=names(st);R=render(D,ys);b=loss(R,ks,G);b0=b;best=(b,json.dumps(D));t0=time.time();it=0
    while time.time()-t0<Tm and best[0]>0:
        it+=1;fr_=(time.time()-t0)/Tm;Z=json.loads(json.dumps(D));st_=rng.choice([1.,.5,.2,.1,.05],p=[.1,.2,.3,.25,.15])
        if rng.random()<.06:e=Z['edges'][rng.integers(len(Z['edges']))];e[3]=round(max(0,e[3]+rng.choice([-.5,.5,-.2,.2,-1,1])),2);ch={e[2]}
        elif rng.random()<.1:e=Z['edges'][rng.integers(len(Z['edges']))];e[4]=round(min(1.,max(.15,e[4]+rng.choice([-.2,.2,-.1,.1,-.05,.05]))),2) if e[2] in(1,2) else 1.;ch={e[2]}
        elif rng.random()<.04:
            kk=rng.choice(['1','2']);q=rng.integers(3);Z['nrm'][kk][q]=round(Z['nrm'][kk][q]+rng.choice([-.3,.3,-.1,.1]),2);ch={int(kk)}&set(ks)
            if not ch or np.linalg.norm(Z['nrm'][kk])<.2:continue
        else:
            j=rng.integers(len(Z['pts']));p=Z['pts'][j]
            for k in rng.choice(4,rng.choice([1,2,3],p=[.5,.35,.15]),replace=False):p[k]=round(p[k]+st_*(.5 if k==3 else 1)*rng.choice([-1,1]),3)
            if p[3]<.08:continue
            if rng.random()<.1:q=rng.integers(4);p[q]=round(p[q]*2)/2 if q<3 else max(.1,round(p[q],1))
            ch={e[2] for e in Z['edges'] if j in e[:2]}
        Q=dict(R);Q.update(render(Z,ys,ch));l=loss(Q,ks,G);temp=max(.01,4*(1-fr_/.8))
        if l<=b or rng.random()<np.exp((b-l)/temp):
            D,R,b=Z,Q,l
            if b<best[0]:best=(b,json.dumps(D))
    D=json.loads(best[1]);json.dump(D,open(f'sc_{st}.json','w'));return st,b0,best[0],it
if __name__=='__main__':
    Tm=float(sys.argv[1]);L=sys.argv[2:] or ['saw','sickle','cleaver','hook','fork','thorn','sword','scimitar']
    g=tg('classic')
    R={}
    with ProcessPoolExecutor(2) as ex:
        for r in ex.map(solve,[(n,int(time.time())%1000+i,Tm) for i,n in enumerate(L)]):print(r,flush=True)
