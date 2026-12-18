from reg import *
import pickle
from mantis.presets import PRESETS
TP=pickle.load(open('t_preset.pkl','rb'))
s=PRESETS['sapphire_regent'];J=A.HEAD['crowned']['jaw_mount'];o=list(J);print(o)
def sc(m):
    A.HEAD['crowned']['jaw_mount']=m;e=0
    for y in Y4:
        f=render(replace(s,yaw=y,remove=('antennae','eyes')));t=TP['regent',y];w=np.zeros((192,240),bool);w[70:125]=1;e+=int(((f.rgb!=t).any(-1)&w).sum())
    return e
b=(sc(o),o);print(b)
for st in(1,.5,.25,.1):
    go=True
    while go:
        go=False
        for k in(1,2):
            for d in(-st,st):
                m=list(b[1]);m[k]=round(m[k]+d,3);e=sc(m)
                if e<b[0]:b=(e,m);go=True
    print(st,b)
json.dump({'crowned':b[1]},open('mounts.json','w'))
