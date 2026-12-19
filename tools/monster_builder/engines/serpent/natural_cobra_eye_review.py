"""Review approved-body cobra revision, eight species hides and fixed two-eye styles."""
from pathlib import Path
from dataclasses import replace,asdict
from concurrent.futures import ProcessPoolExecutor
import json,math
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import serpent_catalog as S
import foundations as F
import natural_hides as N
import unique_eyes as U
ROOT=Path(__file__).resolve().parent;OUT=ROOT/'revision2';RAW=OUT/'raw';RAW.mkdir(parents=True,exist_ok=True)
BG='#30383e';FG='#efede0';SUB='#c4cdcb'
def f(n,b=False):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if b else '')+'.ttf',n)
def natural_job(mat,view):
    # Same neutral body/head for material comparison, except spectacled cobra.
    # The dedicated cobra anatomy demonstrates rear hood pigment.
    h='cobra' if mat=='snake_spectacled_cobra' else 'blunt'
    s=S.Spec(head=h,material=mat,facing=view)
    return f'natural_{mat}_{view}',s
def render_job(job):
    id,s=job;im,em,m,c=S.render(s,RAW/(id+'.png'));box=im.getbbox();assert box and box[0]>0 and box[1]>0 and box[2]<S.CANVAS[0] and box[3]<S.CANVAS[1],(id,box)
    error=abs(float(np.linalg.norm(np.diff(m['q'],axis=0),axis=1).sum()-m['arc'][-1]));assert error<.4,(id,error);assert len(m['eyes'])==2
    return {'id':id,'spec':asdict(s),'bounds':box,'arc_error':error}
def eyes_job(view):
    # All new styles share one exact eye geometry trace at each of two render resolutions.
    s=S.Spec(eye_style=U.NEW[0],facing=view);m,c=S.capture(s);cache={};res=[]
    for style in U.NEW:
        mm=dict(m,spec=replace(s,eye_style=style));im,em=S.paint(mm,c,cache);im.save(RAW/f'eye_{style}_{view}.png')
    # Real 5x-scale SDF close-up (not interpolated native pixels). Render only
    # the head-region view; keep camera yaw/pitch and actual model space.
    old=(F.W,F.H,F.PIVOT,F.SCALE)
    F.W,F.H=240,210;F.SCALE=7.0
    anchor=m['head_root']+m['head_frame'][:,2]*7.0
    cam=F.S.Camera(240,210,(120,105),yaw=S.FACINGS[view],pitch=24,scale=7.0,ss=2)
    cv=cam.to_cam(anchor);F.PIVOT=(120-cv[0]*F.SCALE,105+cv[1]*F.SCALE)
    c=F.capture(m,S.FACINGS[view]);cache={}
    for style in U.NEW:
        mm=dict(m,spec=replace(s,eye_style=style));im,em=S.paint(mm,c,cache);im.save(RAW/f'eye_detail_{style}_{view}.png')
    F.W,F.H,F.PIVOT,F.SCALE=old
def read(id):return Image.open(RAW/(id+'.png')).convert('RGBA')
def bounds(ids,margin=5):
    a=[read(i).getbbox() for i in ids];return (min(x[0] for x in a)-margin,min(x[1] for x in a)-margin,max(x[2] for x in a)+margin,max(x[3] for x in a)+margin)
def paste(im,id,box,x,y,z=1):
    a=read(id).crop(box)
    if z!=1:a=a.resize((a.width*z,a.height*z),Image.Resampling.NEAREST)
    im.paste(a,(x,y),a)
def cards(title,items,name,z=2,cols=2):
    # Each item same scale, common fixed crop for this facing group.
    box=bounds([id for label,id in items],7);w=(box[2]-box[0])*z;h=(box[3]-box[1])*z
    tw=max(w+20,210);th=h+39;im=Image.new('RGB',(tw*cols,48+math.ceil(len(items)/cols)*th),BG);d=ImageDraw.Draw(im);d.text((10,9),title,font=f(20,True),fill=FG)
    for i,(label,id) in enumerate(items):
        x=i%cols*tw;y=48+i//cols*th;d.text((x+10,y),label,font=f(15,True),fill=FG);paste(im,id,box,x+(tw-w)//2,y+24,z)
    im.save(OUT/name)
def pair(title,items,name,z=2):
    ids=[[f'{id}_battle',f'{id}_left'] for _,id in items];boxes=[bounds([x[v] for x in ids],7) for v in (0,1)]
    ws=[(b[2]-b[0])*z for b in boxes];hs=[(b[3]-b[1])*z for b in boxes];th=max(hs)+42;W=sum(ws)+38
    im=Image.new('RGB',(W,76+len(items)*th),BG);d=ImageDraw.Draw(im);d.text((12,8),title,font=f(20,True),fill=FG);d.text((12,40),'BATTLE -25°',font=f(15,True),fill=SUB);d.text((ws[0]+26,40),'SIDE -90°',font=f(15,True),fill=SUB)
    for i,((label,id),ps) in enumerate(zip(items,ids)):
        y=76+i*th;d.text((12,y),label,font=f(16,True),fill=FG)
        for v in (0,1):paste(im,ps[v],boxes[v],12 if v==0 else ws[0]+26,y+25,z)
    im.save(OUT/name)
def eye_boards():
    # Native eye crop keeps original pixels, 5x nearest enlargement to inspect
    # appearance in-game; detail panel traces independently at 7px/model unit.
    for view in ('battle','left'):
        s=S.Spec(eye_style=U.NEW[0],facing=view);m=S.build(s)
        cam=F.S.Camera(*S.CANVAS,S.PIVOT,yaw=S.FACINGS[view],pitch=24,scale=1.4,ss=2)
        p=m['head_root']+m['head_frame'][:,2]*7;v=cam.to_cam(p);x=int(S.PIVOT[0]+v[0]*1.4);y=int(S.PIVOT[1]-v[1]*1.4);box=(x-23,y-18,x+23,y+18)
        tw=248;th=243;cols=4;im=Image.new('RGB',(tw*cols,55+math.ceil(len(U.NEW)/cols)*th),BG);d=ImageDraw.Draw(im);d.text((8,8),f'TWO EYES  /  {view.upper()}  /  HIGH-RES SDF DETAIL',font=f(19,True),fill=FG)
        for i,style in enumerate(U.NEW):
            xx=i%cols*tw;yy=55+i//cols*th;d.text((xx+8,yy),U.NAMES[style],font=f(16,True),fill=FG)
            a=read(f'eye_detail_{style}_{view}');# actual independent raytrace, no stretch
            im.paste(a,(xx+4,yy+25),a)
        im.save(OUT/f'eyes_{view}_detail.png')
        tw=246;th=205;im=Image.new('RGB',(tw*cols,48+math.ceil(len(U.NEW)/cols)*th),BG);d=ImageDraw.Draw(im);d.text((8,8),f'NATIVE EYE PIXELS ×5  /  {view.upper()}',font=f(19,True),fill=FG)
        for i,style in enumerate(U.NEW):
            xx=i%cols*tw;yy=48+i//cols*th;d.text((xx+8,yy),U.NAMES[style],font=f(16,True),fill=FG);paste(im,f'eye_{style}_{view}',box,xx+8,yy+24,5)
        im.save(OUT/f'eyes_{view}_native_pixels.png')
def gif(ids,name,fps,z=2):
    box=bounds(ids,7);w=(box[2]-box[0])*z;h=(box[3]-box[1])*z;frames=[]
    for id in ids:
        im=Image.new('RGB',(w,h),BG);paste(im,id,box,0,0,z);frames.append(im)
    frames[0].save(OUT/name,save_all=True,append_images=frames[1:],duration=round(1000/fps),loop=0,disposal=2,optimize=False)
def boards():
    items=[(row[0],f'natural_{mat}') for mat,row in N.HIDES.items()]
    for v in ('battle','left'):cards(f'ICONIC NATURAL HIDES  /  {v.upper()}  /  2×',[(label,f'{id}_{v}') for label,id in items],f'natural_{v}.png')
    cards('NATURAL HIDES  /  NATIVE GAMEPLAY SCALE',[(label,f'{id}_battle') for label,id in items],'natural_native.png',1,3)
    cards('COBRA HOOD  /  BATTLE & FRONT  /  2×',[('Battle -25°','cobra_idle_battle'),('Front 0°','cobra_idle_down'),('Side -90°','cobra_idle_left'),('Back 180°','cobra_idle_up')],'cobra_views.png')
    cards('SPECTACLED COBRA  /  FRONT & REAR  /  2×',[('Battle -25°','natural_snake_spectacled_cobra_battle'),('Rear 180°','cobra_spectacled_up')],'cobra_natural.png')
    eye_boards()
    for v in ('battle','left'):gif([f'cobra_move_{v}_{i}' for i in range(8)],f'cobra_slither_{v}.gif',10,1)
if __name__=='__main__':
    jobs=[natural_job(mat,v) for mat in N.HIDES for v in ('battle','left')]
    jobs += [(f'cobra_idle_{v}',S.Spec(head='cobra',facing=v)) for v in ('battle','left','down','up')]
    jobs += [('cobra_spectacled_up',S.Spec(head='cobra',material='snake_spectacled_cobra',facing='up'))]
    jobs += [(f'cobra_move_{v}_{i}',S.Spec(head='cobra',anim='move',facing=v,frame=i)) for v in ('battle','left') for i in range(8)]
    jobs += [(f'cobra_{a}_{v}_{i}',S.Spec(head='cobra',anim=a,facing=v,frame=i)) for a in ('bite','crush') for v in ('battle','left') for i in range(6)]
    results=[]
    with ProcessPoolExecutor(max_workers=6) as ex:
        eye_f=[ex.submit(eyes_job,v) for v in ('battle','left')]
        for r in ex.map(render_job,jobs):results.append(r);print(r['id'],flush=True)
        for t in eye_f:t.result()
    (OUT/'validation.json').write_text(json.dumps(results,indent=2));boards()
