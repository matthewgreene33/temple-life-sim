import sys;sys.path.insert(0,'/home/claude/work/out/mantis_restored/review')
import pickle,numpy as np
from PIL import Image,ImageDraw
from sheets import font
R={r[1]:r for r in pickle.load(open('/tmp/vis.pkl','rb'))};YN={0:'front',90:'right',-90:'left',180:'rear'};BG=np.array((48,57,61))
def pair(key,label,box=None,s=8,top=4,marks=True):
    _,k,P,t,im=R[key]
    if box is None:
        m=(t!=BG).any(-1)|(im!=BG).any(-1);y,x=np.nonzero(m);box=(y.min()-2,y.max()+3,x.min()-2,x.max()+3)
    a,b,c,d=[int(max(0,q)) for q in box];W=(d-c)*s;H=(b-a)*s;Z=Image.new('RGB',(W*2+10,H+26),(31,38,41));dr=ImageDraw.Draw(Z);dr.text((2,3),label,font=font(15,True),fill=(242,240,223))
    for j,q in enumerate((t,im)):Z.paste(Image.fromarray(q[a:b,c:d]).resize((W,H),0),(j*(W+10),26))
    if marks:
        for p in P[:top]:
            x,y,w,h=p[2];x0=W+10+(x-c)*s-3;y0=26+(y-a)*s-3
            if x+w<c or x>d or y>b or y+h<a:continue
            for o in(0,W+10):dr.rectangle((x0-o,y0,x0-o+w*s+6,y0+h*s+6),outline=(255,90,160),width=2)
    return Z
def near(key,pad=14,top=3):
    P=R[key][2][:top];x0=min(p[2][0] for p in P);y0=min(p[2][1] for p in P);x1=max(p[2][0]+p[2][2] for p in P);y1=max(p[2][1]+p[2][3] for p in P);return(y0-pad,y1+pad,x0-pad,x1+pad)
def stack(L,cols,path,title=''):
    rows=[L[i:i+cols] for i in range(0,len(L),cols)];w=max(sum(z.size[0]+20 for z in r) for r in rows);h=sum(max(z.size[1] for z in r)+16 for r in rows);Z=Image.new('RGB',(w+12,h+(70 if title else 10)),(31,38,41));d=ImageDraw.Draw(Z);y=8
    if title:d.text((12,8),title,font=font(24,True),fill=(242,240,223));d.text((12,40),'Left of each pair: original. Right: restored. Pink boxes mark what an eye would catch.',font=font(15),fill=(180,192,193));y=68
    for r in rows:
        x=12
        for z in r:Z.paste(z,(x,y));x+=z.size[0]+20
        y+=max(z.size[1] for z in r)+16
    Z.save(path);return Z.size
