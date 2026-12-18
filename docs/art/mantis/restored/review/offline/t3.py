from targets import *
HL=('head','eyes','mandibles','antennae');ALL=('body','arm_left','arm_right')+HL
T={}
def cells(f,key,x0s,w,y0,h,k,yaw,layers):
    im=load(f);c=im.copy()
    for (x,y) in x0s:pass
HN='classic arrowhead shield crowned longface hammerhead conehead hooded broadjaw domed'.split()
for b,f in enumerate(('mantis_head_review.png','mantis_head_review_02.png')):
    im=load(f)
    for r in range(5):
        y=148+211*r
        for c,(yaw,x) in enumerate(((0,180),(-90,395),(90,612),(180,828))):
            n=HN[b*5+r];t,v,i=get(im,(x,y+2,x+200,y+200),3,yaw,HL);T['head',n,yaw]=(t,v);print(n,yaw,i)
EN='compound slit round socket glow fire frost thunder mist jade ink plague ruby_slit sapphire_facets amethyst ringed horizontal_pupil cross_pupil spiral opal bloodshot eclipse amber_mosaic star_pupil'.split()
for b,f in enumerate(('mantis_eye_style_review.png','mantis_eye_style_review_02.png')):
    im=load(f)
    for j in range(12):
        x=24+368*(j%3);y=130+246*(j//3)
        for yaw,a,w in((0,18,160),(90,225,110)):
            t,v,i=get(im,(x+a,y+42,x+a+w,y+205),3,yaw,HL);T['eye',EN[b*12+j],yaw]=(t,v)
        print(EN[b*12+j],i)
JN='classic hooked serrated crusher needle stag tusk shovel crescent trident axe corkscrew scorpion antler_jaw cage sickles'.split()
for b,f in enumerate(('mantis_mandible_review.png','mantis_mandible_review_02.png')):
    im=load(f)
    for j in range(8):
        x=24+540*(j%2);y=134+348*(j//2)
        for yaw,a,w in((0,20,260),(90,330,160)):
            t,v,i=get(im,(x+a,y+40,x+a+w,y+312),4,yaw,HL);T['jaw',JN[b*8+j],yaw]=(t,v)
        print(JN[b*8+j],i)
AN='classic whip hook club feather fork beaded spiral'.split()
im=load('mantis_antenna_review.png')
for j in range(8):
    x=24+564*(j%2);y=130+310*(j//2)
    for yaw,a,w in((0,20,260),(90,360,160)):
        t,v,i=get(im,(x+a,y+42,x+a+w,y+270),3,yaw,HL);T['antenna',AN[j],yaw]=(t,v)
    print(AN[j],i)
im=load('mantis_spiral_revision.png')
for r,n in enumerate(('spiral_old','spiral_new')):
    for c,yaw in enumerate((0,90,180,-90)):
        x=24+280*c;y=110+335*r;t,v,i=get(im,(x+4,y+40,x+266,y+284),3,yaw,HL);T['antenna',n,yaw]=(t,v);print(n,yaw,i)
SN='classic saw sickle cleaver hook fork crescent thorn'.split()
im=load('mantis_scythe_review.png')
for j in range(8):
    x=24+736*(j%2);y=124+388*(j//2)
    for yaw,a,w in((0,40,290),(90,380,340)):
        t,v,i=get(im,(x+a,y+42,x+a+w,y+350),3,yaw,('body','head','eyes'));T['scythe',SN[j],yaw]=(t,v)
    print(SN[j],i)
for n,f in (('sword','mantis_sword_arm_review.png'),('scimitar','mantis_scimitar_refined.png')):
    im=load(f)
    for yaw,x,y in((0,20,134),(90,758,134),(-90,20,556),(180,758,556)):
        c=im.copy();c[y+4:y+34,x+6:x+110]=BG
        t,v,i=get(c,(x+4,y+4,x+718,y+402),3,yaw,('body','head','eyes'));T['scythe',n,yaw]=(t,v);print(n,yaw,i)
pickle.dump(T,open('t_anat.pkl','wb'))
