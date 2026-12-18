from anat import *
from mantis.presets import PRESETS
from mantis import engine as N
from scipy.optimize import differential_evolution
TP=pickle.load(open('t_preset.pkl','rb'))
def samples():
    D=[]
    for src,ys in(('board',(0,90)),('regent',Y4)):
        for y in ys:
            if src=='board':s=spec('eye','spiral',y);pv=PV[y];c0=cell('eye','spiral',y);t=c0['t'];f=c0['f']
            else:s=replace(PRESETS['sapphire_regent_ruby'],yaw=y);pv=(120,138);t=TP['regent2',y];f=render(s)
            ps=A.build(s.body,s.head,s.jaw,s.antenna,s.scythe)['eyes'];c=N.capture(ps,y,None,pv);yy,xx=c['px'];I=c['idx'][yy,xx];P=c['P'];cen=np.array([p.args[0] for p in ps])[c['pid']];U=(P-cen)/np.array([p.args[1] for p in ps])[c['pid']]
            Y,X=yy+c['y'],xx+c['x'];ok=(f.owner[Y,X]==f.names.index('eyes'))&(I>1);col=np.array(['%02x%02x%02x'%tuple(q) for q in t[Y,X]])
            sg=np.where(c['pid']==0,-1.,1.)
            for i in np.nonzero(ok)[0]:D.append((src,y,c['pid'][i],I[i],*U[i],sg[i],col[i]))
    return D
D=samples();src=np.array([d[0] for d in D]);I=np.array([d[3] for d in D]);U=np.array([d[4:7] for d in D]);sg=np.array([d[7] for d in D]);col=np.array([d[8] for d in D]);yaw=np.array([d[1] for d in D])
PALS={'50304d','241c15','fae1a2','fff3cc','bf8a57','e2b37c'}
print(len(D),collections.Counter(col).most_common(10))
for i in range(2,8):print(i,collections.Counter(col[I==i]).most_common(6))
dark=(col=='50304d');use=np.array([c in PALS-{'241c15'} for c in col]);print(use.sum(),dark.sum())
def field(p,mir):
    th,ph,k,m,o,pw=p;X=U*np.c_[sg if mir else np.ones_like(sg),np.ones(len(U)),np.ones(len(U))];ax=np.array([np.sin(th)*np.cos(ph),np.sin(ph),np.cos(th)*np.cos(ph)]);e1=np.array([np.cos(th),0,-np.sin(th)]);e2=np.cross(ax,e1);a=np.arctan2(X@e2,X@e1);r=np.hypot(X@e1,X@e2);b=X@ax<0
    return np.sin(m*a+k*r+o)
