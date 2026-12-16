"""Offline: rules for the 24 eye styles in eye-local 3D coordinates, on exactly registered originals."""
from e4 import *
import json
from sklearn.tree import DecisionTreeClassifier as DT
UW=Q/ER
SH=(I==6)&(UW[:,0]<.2)&(UW[:,1]>.35)
def feats(U,Uw,I):
    x,y,z=U.T;t=np.radians(28.);u=x*np.cos(t)-z*np.sin(t);f=x*np.sin(t)+z*np.cos(t);r=np.hypot(u,y);a=np.arctan2(y,u)
    s=((I==6)&(Uw[:,0]<.2)&(Uw[:,1]>.35)).astype(float);cap=x*.472+y*.03+z*.881
    return np.column_stack([I,s,x,y,z,u,f,r,a,cap,np.abs(u),np.abs(y),u+y,u-y,np.cos(5*a),np.sin(5*a),np.cos(a-r*5),np.sin(a-r*5),np.cos(a-r*8),np.sin(a-r*8),np.sin(x*13+y*5)*np.cos(y*12-x*3),np.sin(u*9)*np.sin(y*9),np.cos(u*14)*np.cos(y*14)])
F=feats(U,UW,I.astype(float))
TP=pickle.load(open('t_preset.pkl','rb'))
out={}
for st in ST:
    c=COL[st];pal=sorted(set(c));y=np.array([pal.index(a) for a in c])
    t=DT(min_samples_leaf=1,random_state=0,ccp_alpha=0.0).fit(F,y);T_=t.tree_
    nodes=[[int(T_.value[i][0].argmax())] if T_.children_left[i]<0 else [int(T_.feature[i]),round(float(T_.threshold[i]),5),int(T_.children_left[i]),int(T_.children_right[i])] for i in range(T_.node_count)]
    ol=collections.Counter(col for y_,r_,c_,col,i_ in rows(st) if i_==1).most_common(1)[0][0]
    out[st]=dict(outline=ol,palette=[str(p) for p in pal],nodes=nodes);print(st,len(pal),len(nodes),'train',round(float(t.score(F,y)),4))
json.dump(out,open('/home/claude/work/out/mantis_restored/mantis/data/eyes.json','w'),separators=(',',':'))
