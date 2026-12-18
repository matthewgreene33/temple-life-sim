from hd import *
import json,os,time
from concurrent.futures import ProcessPoolExecutor
P0=model(anatomy=True)
AN='whip hook club feather fork beaded spiral spiral_old spiral_new'.split();JN='hooked serrated crusher needle stag tusk shovel crescent antler_jaw'.split()
REJ='trident axe corkscrew scorpion cage sickles'.split()
def kind(n):return 'antenna' if n in AN else 'jaw'
def views(n):return (0,90,180,-90) if n in('spiral_old','spiral_new') else (0,90)
def off(n,y):
    # every anatomy board places the skull on a constant tile pixel; constants verified on the Classic cell
    return None
B={}
def base(k,y):
    if (k,y) not in B:
        best=np.full((192,240),np.inf);c=np.zeros((192,240),int)
        for L in('head','eyes','mandibles','antennae'):
            if L==('antennae' if k=='antenna' else 'mandibles'):continue
            i,z=frc.part(P0[L],y,PV[y]);m=(i>0)&(z<best);c[m]=i[m]+(10 if L=='eyes' else 0);best[m]=z[m]
        B[k,y]=(c,best)
    return B[k,y]
def target(n,y):
    k=kind(n);t,val=T[k,n,y]
    # register on eyes (always visible, unchanged)
    c,_=base(k,y);e=idxmap(t,GOLD);ref=np.where(c>10,c-10,0);best=None
    for dy in range(-9,10):
        for dx in range(-3,4):
            s=(np.roll(e,(dy,dx),(0,1))!=ref).sum();best=min(best or (9**9,),(int(s),dy,dx))
    r=lambda a:np.roll(a,best[1:],(0,1));t=r(t);val=r(val);g=np.zeros((192,240),int)
    for o,p in((0,GREEN),(10,GOLD),(20,PALE)):
        m=idxmap(t,p);g[m>0]=m[m>0]+o
    return g,val,best
def from_prims(ps):
    pts=[];ed=[]
    def node(p,r):
        for i,q in enumerate(pts):
            if np.linalg.norm(np.array(q[:3])-p)<.05 and abs(q[3]-r)<.1:return i
        pts.append([*(round(float(x)*20)/20 for x in p),max(.1,round(float(r)*20)/20)]);return len(pts)-1
    for p in ps:
        if p.kind=='cone':
            a,b,ra,rb=p.args
            if a[0]<=0:continue
            ed.append([node(a-SK,ra),node(b-SK,rb),0.])
        else:
            if p.args[0][0]<=0:continue
            i=node(p.args[0]-SK,max(p.args[1]));ed.append([i,i,0.])
    return dict(pts=pts,edges=ed)
def prims(D,L='a'):
    o=[]
    for s in(-1,1):
        for e in D['edges']:
            a,b=D['pts'][e[0]],D['pts'][e[1]];A=SK+v(s*a[0],a[1],a[2])
            if e[0]==e[1]:o.append(E(L,A,(a[3],a[3],a[3]),blend=0));continue
            Bb=SK+v(s*b[0],b[1],b[2]);l=np.linalg.norm(A-Bb)
            if l<1e-3:continue
            ra=min(a[3],b[3]+l*.98);rb=min(b[3],ra+l*.98);o.append(C(L,A,Bb,ra,rb,blend=max(0.,e[2]) if o else 0.))
    return o
def start(n):
    f=f'ch_{n}.json'
    if os.path.exists(f):return json.load(open(f))
    if kind(n)=='antenna':
        import mantis_antenna_fit as A
        if n=='spiral_new':
            q=A.antenna_parts('spiral','classic');return from_prims(q)
        nodes,edges=A.GEOMETRY[n.replace('_old','')];return dict(pts=[[round(float(x)*20)/20 for x in p] for p in nodes],edges=[[i,j,0.] for i,j in edges])
    import mantis_catalogue_fit as Q,mantis_anatomy as MA
    return from_prims(Q.head_parts('classic','compound',n,'classic','idle',0)['mandibles'])
def rend(D,n):
    ps=prims(D);return {y:frc.part(ps,y,PV[y]) for y in views(n)}
def loss(R,n,G,o):
    e=0;k=kind(n)
    for y in G:
        g,val,_=G[y];c,b=base(k,y);c=c.copy();i,z=R[y];m=(i>0)&(z<b);c[m]=i[m]+o;bad=(c!=g)&val;e+=int(bad.sum())+int(((c>0)!=(g>0))[val].sum())
    return e
def solve(a):
    n,seed,Tm=a;rng=np.random.default_rng(seed);o=0 if kind(n)=='antenna' else 20;G={y:target(n,y) for y in views(n)};D=start(n);R=rend(D,n);b=loss(R,n,G,o);b0=b;best=(b,json.dumps(D));t0=time.time();it=0
    while time.time()-t0<Tm and best[0]>0:
        it+=1;f=(time.time()-t0)/Tm;Z=json.loads(json.dumps(D));st=rng.choice([1.,.5,.2,.1,.05],p=[.1,.2,.3,.25,.15])
        if rng.random()<.04:e=Z['edges'][rng.integers(len(Z['edges']))];e[2]=round(max(0,e[2]+rng.choice([-.5,.5,-.2,.2])),2)
        else:
            j=rng.integers(len(Z['pts']));p=Z['pts'][j]
            for k in rng.choice(4,rng.choice([1,2,3],p=[.5,.35,.15]),replace=False):p[k]=round(p[k]+st*(.4 if k==3 else 1)*rng.choice([-1,1]),3)
            if p[3]<.08:continue
            if rng.random()<.1:q=rng.integers(4);p[q]=round(p[q]*2)/2 if q<3 else max(.1,round(p[q],1))
        Q=rend(Z,n);l=loss(Q,n,G,o);temp=max(.01,3*(1-f/.8))
        if l<=b or rng.random()<np.exp((b-l)/temp):
            D,R,b=Z,Q,l
            if b<best[0]:best=(b,json.dumps(D))
    json.dump(json.loads(best[1]),open(f'ch_{n}.json','w'));return n,b0,best[0],it,[G[y][2] for y in G]
if __name__=='__main__':
    Tm=float(sys.argv[1]);L=sys.argv[2:] or AN[:6]+['spiral_new']+JN
    with ProcessPoolExecutor(2) as ex:
        for r in ex.map(solve,[(n,int(time.time())%1000+i,Tm) for i,n in enumerate(L)]):print(r,flush=True)
