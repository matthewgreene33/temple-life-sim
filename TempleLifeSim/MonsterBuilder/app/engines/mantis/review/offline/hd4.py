import hd3
from hd3 import *
EX=dict(arrowhead=['w'],hammerhead=['w'],longface=['h'],hooded=['x'],domed=['g'],shield=['x'],broadjaw=[],crowned=[],conehead=[])
IN={('arrowhead','w'):dict(w0=3.,w1=1.,w2=-1.,wr=2.5,u0=8.5,u1=1.5,u2=-3.,ur=.4,wb=0.),('hammerhead','w'):dict(w0=2.,w1=0.5,w2=0.,wr=3.,u0=11.,u1=.5,u2=-1.,ur=1.8,wb=0.),
('longface','h'):dict(h1=-4.5,h2=3.,hr=2.2,k1=-9.,k2=5.5,kr=.9,hb=0.5),('hooded','x'):dict(x0=2.,x1=1.,x2=-5.,xr=3.5,q0=1.,q1=4.,q2=-17.,qr=.4,xb=0.5),
('domed','g'):dict(gy=3.5,gz=-1.,g1=7.,g2=6.5,g3=6.,gb=.3),('shield','x'):dict(x0=5.,x1=-1.,x2=-.5,xr=2.5,q0=8.5,q1=-3.,q2=-1.5,qr=.8,xb=0.5)}
for k in 'x0 x1 x2 xr q0 q1 q2 qr xb gy gz g1 g2 g3 gb'.split():OWN[k]='head'
_b=hd3.build
def build(d,layer=None):
    o=_b(d,layer)
    if layer in(None,'head'):
        h=o['head']
        if 'gy' in d:h.append(E('head',SK+v(0,d['gy'],d['gz']),(d['g1'],d['g2'],d['g3']),blend=max(0,d['gb'])))
        if 'x0' in d:
            for s in(-1,1):
                a=SK+v(s*d['x0'],d['x1'],d['x2']);b=SK+v(s*d['q0'],d['q1'],d['q2']);l=np.linalg.norm(a-b);ra=min(d['xr'],d['qr']+l*.98);rb=min(d['qr'],ra+l*.98);h.append(C('head',a,b,ra,rb,blend=max(0,d['xb'])))
    return o
hd3.build=build
def rnd(x,s):return round(round(x/s)*s,3)
def solve(a):
    n,seed,T_=a;rng=np.random.default_rng(seed);G=tgt(n);f=f'h4_{n}.json'
    if os.path.exists(f):d=json.load(open(f))[1]
    else:
        d=init(n);d.update(json.load(open(f'hd_{n}.json'))[1])
        for e in EX[n]:d.update(IN[n,e])
        if n=='domed':
            for k in 'h1 h2 hr k1 k2 kr hb'.split():d.pop(k)
            d.update(sy=-1.5,ry=7.5,jy=0.,jz=1.,jr=5.,ty=-7.,tz=4.,tr=1.8,bl=1.,mx=2.,my=-6.,mz=4.,nx=.8,ny=-9.,nz=5.)
        if n=='hammerhead':d.update(rx=8.)
    R={L:rend(d,L) for L in HLY};b=loss(R,G);b0=b;t0=time.time();it=0;keys=list(d);best=(b,dict(d))
    POS=('rx','ry','rz','ex_','ey_','ez_','jr','tr','wr','ur','hr','kr','xr','qr','g1','g2','g3')
    while time.time()-t0<T_ and best[0]>0:
        it+=1;fr_=(time.time()-t0)/T_;L=HLY[rng.choice(4,p=[.7,.17,.1,.03])];ks=[k for k in keys if OWN[k]==L];z=dict(d);st=rng.choice([1.,.5,.2,.1,.05],p=[.08,.17,.27,.3,.18])
        for k in rng.choice(ks,min(len(ks),rng.choice([1,2,3,4],p=[.4,.3,.2,.1])),replace=False):
            z[k]=round(z[k]+st*rng.choice([-1,1]),3)
            if rng.random()<.15:z[k]=rnd(z[k],rng.choice([.5,.1]))
        if min(z[k] for k in z if k in POS)<.1:continue
        Q=dict(R);Q[L]=rend(z,L);l=loss(Q,G);temp=max(.01,3*(1-fr_/.8))
        if l<=b or rng.random()<np.exp((b-l)/temp):
            d,R,b=z,Q,l
            if b<best[0]:best=(b,dict(d))
    json.dump(best,open(f,'w'));return n,b0,best[0],it,best[1]
if __name__=='__main__':
    Tm=float(sys.argv[1]);L=sys.argv[2:] or HN[1:]
    with ProcessPoolExecutor(2) as ex:
        for r in ex.map(solve,[(n,int(time.time())%1000+i,Tm) for i,n in enumerate(L)]):print(r[:4],{k:float(x) for k,x in r[4].items()},flush=True)
