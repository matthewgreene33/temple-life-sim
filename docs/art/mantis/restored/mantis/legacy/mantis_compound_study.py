"""Model-space compound-eye study; run beside repository beast_mantis.py and sdf3d.py."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from beast_mantis import model, pose, render_part, W, H, v
from sdf3d import E, rot_y, rot_x
BG=(48,57,61)
GREEN=[(0,0,0),(35,39,18),(60,69,29),(87,103,42),(115,133,56),(147,159,76),(180,188,105)]
VIOLET=[(0,0,0),(37,24,48),(62,40,73),(90,56,101),(117,76,126),(149,101,151),(182,132,174)]
GOLD=[(0,0,0),(67,43,22),(116,78,24),(166,119,34),(208,165,48),(239,204,75),(255,230,125)]
def eye_geometry(parts,anim,frame,full):
    shift,pitch,yaw,flick=pose(anim,frame)
    tail=rot_y(-yaw*.45)@rot_x(pitch*.36);turn=rot_y(yaw)@rot_x(pitch)
    eyes=[]
    def mount(center,normal,size,up):
        normal=normal/np.linalg.norm(normal);t=np.cross(up,normal);t/=np.linalg.norm(t);R=np.stack([t,np.cross(normal,t),normal],axis=1)
        def facet(p,n,li):
            q=(p-center)@R
            grain=(np.sin(q[:,0]*4.8+q[:,1]*2.4)*np.sin(q[:,1]*4.8))>.55
            pupil=(q[:,0]**2+(q[:,1]-.12)**2<.65**2)&(q[:,2]>size*.45)
            return np.where(pupil,np.maximum(.08,li*.43),li*(1-.10*grain))
        eyes.append(E('extra_eyes',center,(size,size*.91,size*.80),xform=R,center=center,shade=facet))
    for s in (-1,1):
        for i in ([1,3,5] if full else [2,5]):
            c,r=parts['body'][i].args;n=tail@v(s,.25,0);n/=np.linalg.norm(n)
            mount(c+n*(r[0]-.4),n,3.1 if i!=5 else 2.5,tail@v(0,1,0))
        for t in ([.34,.70] if full else [.55]):
            a,b,ra,rb=parts['body'][7].args;c=a+(b-a)*t;r=ra+(rb-ra)*t;n=turn@v(s*.78,-.15,.63);n/=np.linalg.norm(n)
            mount(c+n*(r-.45),n,2.7,turn@v(0,1,0))
        arm=parts['arm_left' if s>0 else 'arm_right'];a,b,ra,rb=arm[2].args;axis=b-a;axis/=np.linalg.norm(axis)
        n=turn@v(s,0,.3);n-=axis*(n@axis);n/=np.linalg.norm(n)
        mount(a+(b-a)*.32+n*(ra-.8),n,2.65,axis)
    a,b,ra,rb=parts['body'][7].args;t=.48 if full else .34;c=a+(b-a)*t;n=turn@v(0,-.22,1);n/=np.linalg.norm(n)
    mount(c+n*(ra+(rb-ra)*t-.4),n,3.1,turn@v(0,1,0))
    return eyes

def render(anim,frame,yaw,cache,full):
    key=(anim,frame,yaw);parts=model(anim,frame,anatomy=True)
    if key not in cache:cache[key]={name:render_part(name,ps,yaw) for name,ps in parts.items()}
    layers=dict(cache[key]);layers['extra_eyes']=render_part('extra_eyes',eye_geometry(parts,anim,frame,full),yaw)
    rgb=np.full((H,W,3),BG,dtype=np.uint8);best=np.full((H,W),np.inf);owner=np.full((H,W),-1,dtype=int)
    for j,(name,(idx,n,depth)) in enumerate(layers.items()):
        visible=(idx>0)&(depth<best);rgb[visible]=np.array(GOLD if name in ('eyes','extra_eyes') else VIOLET if full else GREEN)[idx[visible]];best[visible]=depth[visible];owner[visible]=j
    assert np.any(owner==7),(anim,frame,yaw)
    print(anim,frame,yaw,full,flush=True)
    return rgb

def board(rows,labels,columns,title,sub,dest):
    font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
    allm=np.stack([np.any(im!=BG,axis=2) for row in rows for im in row]);yy,xx=np.nonzero(allm.any(axis=0));x0=max(0,xx.min()-3);x1=min(W,xx.max()+4);y0=max(0,yy.min()-3);y1=min(H,yy.max()+4)
    cw=(x1-x0)*3+12;ch=(y1-y0)*3+30
    im=Image.new('RGB',(24+cw*len(columns),90+len(rows)*(ch+34)),(31,38,41));d=ImageDraw.Draw(im)
    d.text((14,12),title,font=ImageFont.truetype(bold,26),fill=(242,240,223));d.text((14,45),sub,font=ImageFont.truetype(font,16),fill=(180,192,193))
    for i,row in enumerate(rows):
        y=78+i*(ch+34);d.text((14,y),labels[i],font=ImageFont.truetype(bold,20),fill=(242,240,223))
        for j,rgb in enumerate(row):
            x=12+j*cw;d.rounded_rectangle((x,y+28,x+cw-5,y+ch+28),8,fill=BG);d.text((x+8,y+33),columns[j],font=ImageFont.truetype(font,15),fill=(225,225,215));tile=Image.fromarray(rgb[y0:y1,x0:x1]).resize(((x1-x0)*3,(y1-y0)*3),Image.Resampling.NEAREST);im.paste(tile,(x+4,y+54))
    im.save(dest)
if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser();p.add_argument('--output',default='mantis_compound_model_space.png');p.add_argument('--motion-output');a=p.parse_args()
    cache={};rows=[[render('idle',0,yaw,cache,full) for yaw in (0,90,-90,180)] for full in (True,False)]
    board(rows,['Thousand-Eyed Hide','Chitin + Thousand-Eyed'],['Front','Right','Left','Rear'],'MANTIS / THOUSAND-EYED','Raised model-space compound eyes • 3× game pixels',a.output)
    if a.motion_output:
        rows=[[render(anim,f,yaw,cache,False) for yaw in (90,0)] for anim,f in [('idle',0),('move',2),('scythe',3)]]
        board(rows,['Idle','Moving','Scythe strike'],['Right','Front'],'MANTIS / POSE CHECK','Same model-space eye anchors across poses • 3×',a.motion_output)
