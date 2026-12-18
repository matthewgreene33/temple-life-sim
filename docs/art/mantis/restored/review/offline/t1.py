from targets import *
im=load('mantis_precious_materials.png')
# panels
ALL=('body','head','eyes','mandibles','antennae','arm_left','arm_right')
T={}
names=[('gold0',24,124),('gold',760,124),('bronze',24,512),('silver',760,512),('ruby',24,900),('sapphire',760,900),('amethyst',24,1288)]
for n,x,y in names:
    for yaw,a,b in((0,40,330),(90,380,720)):
        T[n,yaw],v,i=get(im,(x+a,y+42,x+b,y+350),3,yaw,ALL);print(n,yaw,i)
im=load('mantis_jade_bone_revision.png')
for n,x,y in [('jade0',24,124),('jade1',760,124),('bone0',24,512),('bone1',760,512)]:
    for yaw,a,b in((0,40,330),(90,380,720)):
        T[n,yaw],v,i=get(im,(x+a,y+42,x+b,y+350),3,yaw,ALL);print(n,yaw,i)
pickle.dump(T,open('t_prec.pkl','wb'))
from collections import Counter
for k,t in T.items():
    if k[1]==0:print(k[0],[('%02x%02x%02x'%c,n) for c,n in Counter(map(tuple,np.concatenate([T[k[0],0].reshape(-1,3),T[k[0],90].reshape(-1,3)]))).most_common(16)])
# silhouettes agree?
for y in(0,90):
    m=np.zeros((192,240),bool)
    for l in ALL:m|=neutral(y)[l][0]>0
    for n in('ruby','gold0','bone1','jade1'):print(n,y,((T[n,y]!=BG).any(-1)!=m).sum())
