from targets import *
ALL=('body','head','eyes','mandibles','antennae','arm_left','arm_right')
B=('body',)
T={}
def panel4(f,key,x=(20,400),y=(114,575),h=450,w=360):
    im=load(f)
    for yaw,(i,j) in{0:(0,0),90:(0,1),-90:(1,0),180:(1,1)}.items():
        x0,y0=x[j],y[i]
        # blank label area
        c=im.copy();c[y0+4:y0+32,x0+6:x0+110]=BG
        T[key,yaw],v,info=get(c,(x0+4,y0+4,x0+w-4,y0+h-5),3,yaw,ALL);print(key,yaw,info)
panel4('mantis_ruby_duelist.png','duelist',y=(114,608),h=482)
panel4('mantis_sapphire_regent.png','regent');panel4('mantis_sapphire_regent_ruby_balanced.png','regent2')
panel4('mantis_viper_chimera.png','viper',y=(114,476),h=350)
pickle.dump(T,open('t_preset.pkl','wb'))
from collections import Counter
for k in('duelist','regent','regent2','viper'):print(k,[('%02x%02x%02x'%c,n) for c,n in Counter(map(tuple,np.concatenate([T[k,y].reshape(-1,3) for y in(0,90,-90,180)]))).most_common(40)])
P=pickle.load(open('t_prec.pkl','rb'))
for k,b,y in(('duelist','ruby',0),('duelist','ruby',90),('regent','sapphire',0),('regent','sapphire',90),('regent2','sapphire',90),('viper','sapphire',90)):
    m=(neutral(y)['body'][0]>0);d=(T[k,y]!=P[b,y]).any(-1)&m;print(k,y,'body px differing from precious board',d.sum(),'of',m.sum())
