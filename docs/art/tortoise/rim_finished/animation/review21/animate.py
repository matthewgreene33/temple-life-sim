"""Review 21: experimental hinged jaw and mirrored planted foreleg swipes."""
import sys,json
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from dataclasses import replace
import numpy as np
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parent; sys.path.insert(0,str(ROOT/'engine' if (ROOT/'engine').is_dir() else ROOT.parent.parent))
from generate import build
from tortoise import anatomy as A, shell as SH, walk as W, paint as P, engine as E
PRESETS=json.loads((ROOT/'presets.json').read_text())['presets']; NAMES=['Sapphire Sickle','Amber Goliath','Aquamarine Wanderer','Topaz Sentinel','Ruby Bastion']
SIZE=(280,240);PIVOT=(140,167)
# dur, body xyz, pitch, roll, neck xyz, yaw, head pitch, jaw, foot arc (out, lift, forward, yaw, pitch)
BITE=[(140,(0,-1,-2),-3,0,(0,2,-4),0,-8,10),(160,(0,-1.5,-3),-5,0,(0,4,-6),0,-15,45),(80,(0,-.5,2),2,0,(0,2,9),0,-3,40),(100,(0,-2,4),5,0,(0,-2,14),0,8,0),(140,(0,-1,2),2,0,(0,-1,7),0,4,0)]
SWIPE=[(160,(-3,-.4,-2),-2,-6,(-2,2,-2),-12,-6,0,(5,8,-5,30,-18)),(85,(-2,1,1),0,-4,(0,1,0),0,-2,0,(8,13,4,25,-14)),(85,(1,-.6,3),3,3,(3,-1,2),16,5,0,(-3,6,12,-38,14)),(130,(1,-1,1),2,3,(2,0,1),10,4,0,(-5,2,7,-45,14)),(180,(0,0,0),0,0,(0,0,0),0,0,0,(0,0,0,0,0))]
ZERO={k:(0,0,0) for k in W.PHASE}
def posed(rest,p):
    m=A.build(rest['anatomy_spec'],p);m['spec']=rest['spec'];s=SH.CShell.from_buffer_copy(bytes(rest['shell']));f=m['frames']['body'];s.Rm[:]=f.R.T.ravel();s.c[:]=f.c;m['shell']=s;W._carry_shell_accessory(rest,m);return m

def fit(T,p):
    for f in np.linspace(1,0,51):
        q=replace(p,body=tuple(np.array(p.body)*f),body_pitch=p.body_pitch*f,body_roll=p.body_roll*f,feet={k:tuple(np.array(v)*f) for k,v in p.feet.items()},foot_yaw={k:v*f for k,v in p.foot_yaw.items()},foot_pitch={k:v*f for k,v in p.foot_pitch.items()})
        if all(abs(a-b)+.025<d<(a+b)*.999 for _,d,a,b in W.length_checks(T,q)):return q,float(f)
    raise ValueError('unreachable')

def poses(rest):
    T=rest['anatomy_spec'];factor=W.fit_gait(T);first=W.pose_at(0,T.leg_profile,factor)
    yield 'Settle',150,A.Pose(leg_reserve=W.RESERVE,feet={k:tuple(np.array(v)*.5) for k,v in first.feet.items()})
    stand=A.Pose(leg_reserve=W.RESERVE,feet=ZERO.copy());yield 'Settle',130,stand
    k=np.clip(sum(np.linalg.norm(np.array(b)-a) for a,b in zip(T.neck,T.neck[1:]))/40,.73,1.3)
    for dur,b,p,r,n,y,h,j in BITE:yield 'Bite',dur,A.Pose(leg_reserve=W.RESERVE,body=b,body_pitch=p,body_roll=r,neck=tuple(np.array(n)*k),head_yaw=y,head_pitch=h,jaw_open=j,feet=ZERO.copy())
    yield 'Bite',140,stand
    for hand,sg in [('fr',-1),('fl',1)]:
        for dur,b,p,r,n,y,h,j,foot in SWIPE:
            bx,by,bz=b;nx,ny,nz=n;x,fy,z,ang,tilt=foot; feet=ZERO.copy();feet[hand]=(sg*x,fy,z)
            yield ('Right swipe' if sg<0 else 'Left swipe'),dur,A.Pose(leg_reserve=W.RESERVE,body=(sg*bx,by,bz),body_pitch=p,body_roll=sg*r,neck=(sg*nx,ny,nz),head_yaw=sg*y,head_pitch=h,jaw_open=j,feet=feet,foot_yaw={hand:sg*ang},foot_pitch={hand:tilt})
    yield 'Recover',170,A.Pose(leg_reserve=W.RESERVE,feet={k:tuple(np.array(v)*.5) for k,v in first.feet.items()})

OLD=ROOT.parent/'Tortoise_Walk_Attack_20'
def job(idx):
    rest=build(**PRESETS[idx]);T=rest['anatomy_spec'];d=ROOT/f'{idx+1:02}';d.mkdir(exist_ok=True);meta=[]
    for i in range(8):
        path=d/f'{i:02}.png';old=OLD/f'{idx+1:02}'/f'{i:02}.png'
        if path.exists(): canvas=Image.open(path)
        elif old.exists():
            im=Image.open(old);canvas=Image.new('RGBA',SIZE);canvas.paste(im,(14,12));canvas.save(path)
        else:
            canvas=Image.fromarray(P.render(W.model_at(rest,i/8,W.fit_gait(T)),-25,pivot=PIVOT,size=SIZE)['rgba']);canvas.save(path)
        meta.append(dict(action='Walk',duration=280,box=canvas.getbbox(),fit=1))
    base=meta[0]['box'];x0,y0=max(0,base[0]-26),max(0,base[1]-25);x1,y1=min(SIZE[0],base[2]+26),min(SIZE[1],base[3]+23)
    for i,(action,dur,p) in enumerate(poses(rest),8):
        q,f=fit(T,p);path=d/f'{i:02}.png';m=posed(rest,q)
        if not path.exists():
            # Reuse identical planted rest frames within this same sequence.
            if i in (15,20,25):
                canvas=Image.open(d/'09.png');canvas.save(path)
            else:
                canvas=Image.new('RGBA',SIZE);im=Image.fromarray(P.render(m,-25,pivot=(PIVOT[0]-x0,PIVOT[1]-y0),size=(x1-x0,y1-y0))['rgba']);b=im.getbbox();assert b and b[0]>0 and b[1]>0 and b[2]<im.width and b[3]<im.height,(idx,i,b,im.size);canvas.paste(im,(x0,y0));canvas.save(path)
        canvas=Image.open(path);meta.append(dict(action=action,duration=dur,box=canvas.getbbox(),fit=f,jaw=q.jaw_open,feet=q.feet));print(idx+1,i,action,round(f,2),flush=True)
    (d/'meta.json').write_text(json.dumps(meta,indent=2));return meta

def assemble(records):
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',16);small=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',12)
    def bounds(rec):
        b=[a['box'] for a in rec];return (min(x[0] for x in b)-4,min(x[1] for x in b)-4,max(x[2] for x in b)+4,max(x[3] for x in b)+4)
    for j,rec in enumerate(records):
        box=bounds(rec);frames=[]
        for i,a in enumerate(rec):
            s=Image.open(ROOT/f'{j+1:02}'/f'{i:02}.png').crop(box);s=s.resize((s.width*3,s.height*3),Image.Resampling.NEAREST);board=Image.new('RGB',(s.width+20,s.height+57),(49,57,63));d=ImageDraw.Draw(board);d.text((10,7),NAMES[j],font=font,fill='white');d.text((10,28),a['action'].upper(),font=small,fill=(240,203,139));board.paste(s,(10,49),s);frames.append(board)
        frames[0].save(ROOT/f'{j+1:02}_{NAMES[j].lower().replace(" ","_")}.gif',save_all=True,append_images=frames[1:],duration=[a['duration'] for a in rec],loop=0,disposal=2,optimize=False)
    box=bounds([a for rec in records for a in rec]);cw,ch=box[2]-box[0],box[3]-box[1];frames=[]
    for i,a in enumerate(records[0]):
        board=Image.new('RGB',((cw+14)*3,(ch+28)*2+34),(49,57,63));d=ImageDraw.Draw(board);d.text((10,8),'GREAT TORTOISES | '+a['action'].upper(),font=font,fill='white')
        for j,n in enumerate(NAMES):
            x=7+j%3*(cw+14);y=34+j//3*(ch+28);d.text((x,y),n,font=small,fill='white');s=Image.open(ROOT/f'{j+1:02}'/f'{i:02}.png').crop(box);board.paste(s,(x,y+20),s)
        frames.append(board)
    frames[0].save(ROOT/'all_five_native.gif',save_all=True,append_images=frames[1:],duration=[a['duration'] for a in records[0]],loop=0,disposal=2,optimize=False)
    (ROOT/'review.json').write_text(json.dumps(records,indent=2))
if __name__=='__main__':
    E.lib()
    with ProcessPoolExecutor(max_workers=4) as pool:records=list(pool.map(job,range(5)))
    assemble(records)
