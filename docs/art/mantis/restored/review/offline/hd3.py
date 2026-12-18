from hd import *
import mantis_head_fit as HF, time, json, os
from concurrent.futures import ProcessPoolExecutor
HLY=('head','eyes','mandibles','antennae')
def names(n):
    b='rx ry rz sy sz jy jz jr ty tz tr ex ey ez ex_ ey_ ez_ ax ay az mx my mz nx ny nz bl'.split()
    if n!='conehead' and n in('shield','crowned','hooded','broadjaw'):b+='w0 w1 w2 wr u0 u1 u2 ur wb'.split()
    if n in('conehead','hooded','domed'):b+='h1 h2 hr k1 k2 kr hb'.split()
    return b
def init(n):
    p=list(HF.FITTED[n]);d=dict(zip('rx ry rz sy sz jy jz jr ty tz tr ex ey ez ex_ ey_ ez_ ax ay az'.split(),p[:20]))
    d.update(mx=2.,my=d['ty']+1,mz=d['tz'],nx=.8,ny=d['ty']-2,nz=d['tz']+1,bl=1.)
    if n in('shield','crowned','hooded','broadjaw'):d.update(zip('w0 w1 w2 wr u0 u1 u2 ur'.split(),p[20:28]),wb=0.)
    if n=='conehead':d.update(h1=p[21],h2=p[22],hr=p[23],k1=p[25],k2=p[26],kr=p[27],hb=0.)
    if n=='hooded':d.update(h1=p[29],h2=p[30],hr=p[31],k1=p[33],k2=p[34],kr=p[35],hb=.35)
    if n=='domed':d.update(h1=2.,h2=0.,hr=5.,k1=5.,k2=-1.,kr=4.,hb=.5)
    A=dict(arrowhead=(2.7,4.45,1),shield=(4,4.2,0),crowned=(2.7,5.1,1.1),longface=(2.4,4.05,1),hammerhead=(4.7,3.3,1),conehead=(3.1,4.05,.9),hooded=(3.6,4.2,2.9),broadjaw=(2.8,4,1),domed=(3.3,6.5,.9))[n]
    d['ax'],d['ay'],d['az']=A;return d
def build(d,layer=None):
    o={}
    def cone(L,a,b,ra,rb,blend=0.):
        a=SK+np.array(a,float);b=SK+np.array(b,float);l=np.linalg.norm(a-b);ra=min(ra,rb+l*.98);rb=min(rb,ra+l*.98);return C(L,a,b,ra,rb,blend=max(0,blend))
    if layer in(None,'head'):
        h=[E('head',SK+v(0,d['sy'],d['sz']),(d['rx'],d['ry'],d['rz'])),cone('head',(0,d['jy'],d['jz']),(0,d['ty'],d['tz']),d['jr'],d['tr'],d['bl'])]
        if 'h1' in d:h.append(cone('head',(0,d['h1'],d['h2']),(0,d['k1'],d['k2']),d['hr'],d['kr'],d['hb']))
        if 'w0' in d:
            for s in(-1,1):h.append(cone('head',(s*d['w0'],d['w1'],d['w2']),(s*d['u0'],d['u1'],d['u2']),d['wr'],d['ur'],d['wb']))
        o['head']=h
    if layer in(None,'eyes'):o['eyes']=[E('eyes',SK+v(s*d['ex'],d['ey'],d['ez']),(d['ex_'],d['ey_'],d['ez_'])) for s in(-1,1)]
    if layer in(None,'mandibles'):o['mandibles']=[cone('mandibles',(s*d['mx'],d['my'],d['mz']),(s*d['nx'],d['ny'],d['nz']),1.4,.55) for s in(-1,1)]
    if layer in(None,'antennae'):o['antennae']=ant((d['ax'],d['ay'],d['az']),-1)+ant((d['ax'],d['ay'],d['az']),1)
    return o
OWN={}
for k in 'rx ry rz sy sz jy jz jr ty tz tr bl w0 w1 w2 wr u0 u1 u2 ur wb h1 h2 hr k1 k2 kr hb'.split():OWN[k]='head'
for k in 'ex ey ez ex_ ey_ ez_'.split():OWN[k]='eyes'
for k in 'mx my mz nx ny nz'.split():OWN[k]='mandibles'
for k in 'ax ay az'.split():OWN[k]='antennae'
VS=(0,90,180)
def tgt(n):
    o={}
    for y in VS:
        t,val=target('head',n,y,0);g=idxmap(t,GREEN);e=idxmap(t,GOLD);o[y]=(np.where(e>0,e+10,g),val)
    return o
def rend(d,L):return {y:frc.part(build(d,L)[L],y,PV[y]) for y in VS}
def comp(R,y):
    best=np.full((192,240),np.inf);out=np.zeros((192,240),int)
    for L in HLY:
        i,z=R[L][y];m=(i>0)&(z<best);out[m]=i[m]+(10 if L=='eyes' else 0);best[m]=z[m]
    return out
def loss(R,G,full=False):
    e=0;w=0
    for y in VS:
        c=comp(R,y);g,val=G[y];bad=(c!=g)&val;e+=int(bad.sum());w+=int((((c>0)!=(g>0))&val).sum())
    return e+w
def solve(a):
    n,seed,T_=a;rng=np.random.default_rng(seed);G=tgt(n);f=f'hd_{n}.json';d=init(n)
    if os.path.exists(f):d.update(json.load(open(f))[1])
    R={L:rend(d,L) for L in HLY};b=loss(R,G);b0=b;t0=time.time();it=0;keys=list(d);best=(b,dict(d));temp=0
    while time.time()-t0<T_ and best[0]>0:
        it+=1;L=HLY[rng.choice(4,p=[.5,.25,.1,.15])];ks=[k for k in keys if OWN[k]==L];z=dict(d);st=rng.choice([1.,.5,.2,.1,.05],p=[.06,.16,.26,.3,.22])
        for k in rng.choice(ks,min(len(ks),rng.choice([1,2,3,4],p=[.4,.3,.2,.1])),replace=False):z[k]=round(z[k]+st*rng.choice([-1,1]),3)
        if min(z[k] for k in z if k in('rx','ry','rz','ex_','ey_','ez_','jr','tr','wr','ur','hr','kr'))<.1:continue
        Q=dict(R);Q[L]=rend(z,L);l=loss(Q,G);temp=max(.01,2.5*(1-(time.time()-t0)/T_/.8))
        if l<=b or rng.random()<np.exp((b-l)/temp):
            d,R,b=z,Q,l
            if b<best[0]:best=(b,dict(d))
    json.dump(best,open(f,'w'));return n,b0,best[0],it,best[1]
if __name__=='__main__':
    Tm=float(sys.argv[1]);L=sys.argv[2:] or HN[1:]
    with ProcessPoolExecutor(2) as ex:
        for r in ex.map(solve,[(n,int(time.time())%1000+i,Tm) for i,n in enumerate(L)]):print(r[:4],{k:float(x) for k,x in r[4].items()},flush=True)
