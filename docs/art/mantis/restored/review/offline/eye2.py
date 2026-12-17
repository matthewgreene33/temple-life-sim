"""Second pass: rank differences by visibility. Lab colour, softened to about one native pixel, grouped into patches."""
from anat import *
import st
from mantis.presets import PRESETS
def lab(a):return cv2.cvtColor((a[:,:,::-1]/255.).astype(np.float32),cv2.COLOR_BGR2LAB)
def vis(t,im):
    d=lab(t)-lab(im);d=np.dstack([cv2.GaussianBlur(d[...,i],(0,0),.9) for i in range(3)]);e=np.sqrt((d**2).sum(-1));m=e>9;n,l,s,c=cv2.connectedComponentsWithStats(m.astype(np.uint8),connectivity=8)
    P=sorted([(float(e[l==i].sum()),int(s[i][4]),s[i][:4].tolist(),float(e[l==i].max())) for i in range(1,n) if s[i][4]>=6],reverse=True);return e,P
def allcells():
    for k in('head','eye','jaw','antenna','scythe'):
        for n,ys in keys(k).items():
            for y in sorted(ys,key=Y4.index):c=cell(k,n,y);t=c['t'].copy();t[:40 if k=='scythe' else 0]=c['im'][:40 if k=='scythe' else 0];yield (k,n,y),t,c['im']
    TP=pickle.load(open('t_preset.pkl','rb'));KY=dict(ruby_duelist='duelist',sapphire_regent='regent',sapphire_regent_ruby='regent2',viper_chimera='viper')
    for n,s in PRESETS.items():
        for y in Y4:yield('preset',n,y),TP[KY[n],y],render(replace(s,yaw=y)).rgb
    P=pickle.load(open('t_prec.pkl','rb'))
    for (n,y),t in P.items():
        if n in('gold0','jade0','bone0','bone1'):continue
        im=render(Spec(material=n.rstrip('1'),eyes='gold',yaw=y)).rgb.copy();im[np.nonzero((t!=BG).any(-1))[0].max()+1:]=BG;yield('material',n.rstrip('1'),y),t,im
    for n,f,r_,k in st.C:
        for y in(0,90):
            t=st.clean(st.o[f,r_,y]);im=render(replace(st.S1,yaw=y,**k)).rgb;occ=(im!=BG).any(-1);t[~(cv2.dilate(occ.astype(np.uint8),np.ones((15,15)))>0)]=BG;t[(np.abs(t.astype(int)-(32,37,42)).max(-1)<9)|(t.max(-1)<4)]=BG;yield('study',n,y),t,im
if __name__=='__main__':
    R=[]
    for key,t,im in allcells():e,P=vis(t,im);R.append((sum(p[0] for p in P),key,P,t,im))
    R.sort(key=lambda r:-r[0]);pickle.dump(R,open('/tmp/vis.pkl','wb'));g={}
    for r in R:g.setdefault(r[1][:2],[]).append((r[1][2],round(r[0]),[p[1] for p in r[2][:3]]))
    for k,v in sorted(g.items(),key=lambda q:-max(x[1] for x in q[1])):print(k,v)
