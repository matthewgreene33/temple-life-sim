import sys
from reg import *
import pickle,frc,ch,time
from sdf3d import C
from beast_mantis import v
from mantis.presets import PRESETS
from ch import SK,target,loss,rend
TP=pickle.load(open('t_preset.pkl','rb'));KY=dict(ruby_duelist='duelist',sapphire_regent='regent')
def run(name,preset,Tm):
    s=PRESETS[preset];root=np.array(A.HEAD[s.head]['antenna_root']);r0=np.array([3.,3.,1.]);P={}
    for y in Y4:
        f=render(replace(s,yaw=y,remove=('antennae',)));t=TP[KY[preset],y];occ=(f.rgb!=BG).any(-1);base=(f.rgb==t).all(-1)
        out=(t==np.array(tuple(bytes.fromhex({'sapphire':'111d3a','ruby':'330e20'}[s.material])))).all(-1);P[y]=(occ,(t!=BG).any(-1),out,f.depth)
    def off(D):
        d=root-np.array(D['pts'][0][:3])*0-r0;return dict(D,pts=[[p[0]+d[0],p[1]+d[1],p[2]+d[2],p[3]] for p in D['pts']])
    def ex(D):
        ps=ch.prims(off(D));e=0
        for y in Y4:
            i,z=frc.part(ps,y,(120,138));occ,tm,out,dep=P[y];m=i>0;free=~occ;e+=int(((m!=tm)&free).sum());e+=int(((i==1)!=out)[free&m&tm].sum())
        return e
    G={y:target(name,y) for y in ch.views(name)};D=ch.start(name);cost=lambda D:(loss(rend(D,name),name,G,0)+ex(D));b=cost(D);b0=(loss(rend(D,name),name,G,0),ex(D));best=(b,json.dumps(D));rng=np.random.default_rng(5);t0=time.time()
    while time.time()-t0<Tm:
        f=(time.time()-t0)/Tm;Z=json.loads(json.dumps(D));st=rng.choice([1.,.5,.2,.1,.05],p=[.1,.2,.3,.25,.15]);p=Z['pts'][rng.integers(len(Z['pts']))]
        if rng.random()<.05:e=Z['edges'][rng.integers(len(Z['edges']))];e[2]=round(max(0,e[2]+rng.choice([-.5,.5,-.2,.2])),2)
        else:
            for k in rng.choice(4,rng.choice([1,2,3],p=[.5,.35,.15]),replace=False):p[k]=round(p[k]+st*(.4 if k==3 else 1)*rng.choice([-1,1]),3)
            if p[3]<.08:continue
        l=cost(Z)
        if l<=b or rng.random()<np.exp((b-l)/max(.01,3*(1-f/.8))):
            D,b=Z,l
            if b<best[0]:best=(b,json.dumps(D))
    D=json.loads(best[1]);json.dump(D,open(f'ch_{name}.json','w'));print(name,b0,'->',loss(rend(D,name),name,G,0),ex(D),flush=True)
run(sys.argv[1],sys.argv[2],float(sys.argv[3]))
