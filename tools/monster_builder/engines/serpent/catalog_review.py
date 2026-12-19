"""Exhaustive individual catalog coverage, selected cross-combinations, actions.
Only reuses scene captures when the actual geometry is identical."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor,as_completed
from dataclasses import replace,asdict
import json,math,os
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import serpent_catalog as S
import foundations as F
ROOT=Path(__file__).resolve().parent;OUT=ROOT/'catalog_review_active';RAW=OUT/'raw';RAW.mkdir(parents=True,exist_ok=True)

def examples():
    b=S.Spec();g={}
    g['heads']=[(h,S.Spec(head=h)) for h in S.HEADS]  # historical/default profile review
    g['parts']=[('Single horn',replace(b,horn='horn')),('Swept pair',replace(b,horn='horns')),('Dorsal spines',replace(b,spines=True)),('Fixed two eyes',b),('Forked tongue',replace(b,frame=2)),('Open jaw / fangs',replace(b,anim='bite',frame=3))]
    g['patterns']=[(p,replace(b,patterns=(p,))) for p in S.ALL_PATTERNS]
    g['eyes']=[(k,replace(b,eye_style=k)) for k in S.STYLES]
    g['materials']=[(m,replace(b,material=m)) for m in S.ASPECTS]
    g['mixtures']=[('Stone + Burning',replace(b,head='viper',material='stone',marks=('burning',),horn='horns',spines=True,patterns=('stripes_diamond',))),('Stone + Frost',replace(b,material='stone',marks=('frost',),head='cobra',neck='hooded',patterns=('belly_wide',))),('Golden + Jade',replace(b,material='golden',marks=('jade',),head='whip',horn='horn')),('Bone + Plague',replace(b,material='bone',marks=('plague',),eye_style='ringed',patterns=('spots_rosette',))),('Ink + Eclipse',replace(b,material='ink',eye_style='eclipse')),('Thicket + Thunder',replace(b,material='thicket',marks=('thunder',),spines=True)),('Natural + Natural Red',replace(b,material='natural',marks=('natural_red',),patterns=('stripes_bands',)))]
    return g
def case_id(g,i,v):return f'{g}_{i:02d}_{v}'
def jobs():
    j=[]
    for g,items in examples().items():
        for i,(name,s) in enumerate(items):
            for v in ('battle','left'):j.append((case_id(g,i,v),g,name,replace(s,facing=v)))
    for anim in ('idle','bite','crush'):
        for f in range(S.ANIMS[anim][0]):
            for v in ('battle','left'):j.append((f'anim_{anim}_{f:02d}_{v}','animation',anim,replace(S.Spec(),anim=anim,frame=f,facing=v)))
    for v in ('battle','left','down','right','up'):
        j.append((f'moving_mix_{v}','moving_composite','Stone + Burning',replace(examples()['mixtures'][0][1],anim='move',frame=3,facing=v)))
    for i,(name,s) in enumerate(examples()['mixtures'][1:],1):
        j.append((f'moving_mix_{i:02d}','moving_composite',name,replace(s,anim='move',frame=5)))
    return j

def do_group(items):
    m,c=S.capture(items[0][3]);results=[];cache={}
    for id,g,name,s in items:
        mm=dict(m,spec=s,plan=S.material_plan(s));im,em=S.paint(mm,c,cache);bbox=im.getbbox()
        assert bbox and bbox[0]>0 and bbox[1]>0 and bbox[2]<S.CANVAS[0] and bbox[3]<S.CANVAS[1],(id,bbox)
        im.save(RAW/(id+'.png'));em.save(RAW/(id+'_e.png'))
        trace=items[0][0];q=mm['q'];err=abs(float(np.linalg.norm(np.diff(q,axis=0),axis=1).sum()-mm['arc'][-1]));assert err<.4,(id,err)
        o=np.array(mm['owners'])[c['pid']];visible={str(x):int(np.sum((o==x)&c['cov'])) for x in set(mm['owners'])}
        results.append(dict(id=id,group=g,name=name,spec=asdict(s),plan=mm['plan'],bounds=bbox,trace=trace,arc_length_error=err,visible=visible))
    cam=F.S.Camera(*S.CANVAS,S.PIVOT,yaw=S.FACINGS[items[0][3].facing],pitch=24,scale=1.4,ss=2)
    nr=np.clip((cam.to_cam(c['normal'])*.5+.5)*255,0,255).astype(np.uint8)
    Image.fromarray(np.dstack([nr,np.where(c['cov'],255,0).astype(np.uint8)])).save(RAW/(items[0][0]+'_normal.png'))
    return results
def font(n,b=False):
    p='/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if b else '')+'.ttf'
    return ImageFont.truetype(p,n) if Path(p).exists() else F.fonts(n,b)
def read(id):return Image.open(RAW/(id+'.png')).convert('RGBA')
def bounds(ids,margin=5):
    b=[read(a).getbbox() for a in ids];return (max(0,min(x[0] for x in b)-margin),max(0,min(x[1] for x in b)-margin),min(S.CANVAS[0],max(x[2] for x in b)+margin),min(S.CANVAS[1],max(x[3] for x in b)+margin))
def paste(im,sprite,x,y,box,z):
    a=sprite.crop(box)
    if z!=1:a=a.resize((a.width*z,a.height*z),Image.Resampling.NEAREST)
    im.paste(a,(x,y),a)
def grid(g,items,view,selection=None,z=2,cols=2):
    ii=list(range(len(items))) if selection is None else selection
    ids=[case_id(g,i,view) for i in ii];box=bounds(ids,7);w=(box[2]-box[0])*z;h=(box[3]-box[1])*z;tw=w+22;th=h+36
    im=Image.new('RGB',(tw*cols,43+math.ceil(len(ii)/cols)*th),F.BG);d=ImageDraw.Draw(im)
    d.text((10,8),f'GREAT SERPENT  /  {g.upper()}  /  {view.upper()} {S.FACINGS[view]}°  /  {z}×',font=font(19,True),fill='#eee9d7')
    for j,i in enumerate(ii):
        x=j%cols*tw;y=43+j//cols*th;d.text((x+11,y),items[i][0].replace('_',' ').title(),font=font(15,True),fill='#eee9d7');paste(im,read(ids[j]),x+11,y+25,box,z)
    suffix='' if selection is None else f'_{ii[0]:02d}_{ii[-1]:02d}'
    im.save(OUT/(g+'_'+view+suffix+('_native' if z==1 else '')+'.png'))
def closeup(items):
    z=5;tw=250;th=200;cols=3;im=Image.new('RGB',(cols*tw,42+math.ceil(len(items)/cols)*th),F.BG);d=ImageDraw.Draw(im)
    d.text((8,7),'EYE STYLE DETAILS  /  ACTUAL NATIVE PIXELS ×5',font=font(19,True),fill='#eee9d7')
    for i,(name,s) in enumerate(items):
        m=S.build(replace(s,facing='left'));cam=F.S.Camera(*S.CANVAS,S.PIVOT,yaw=-90,pitch=24,scale=1.4,ss=2)
        p=m['head_root']+m['head_frame'][:,2]*7;v=cam.to_cam(p);x=int(S.PIVOT[0]+v[0]*1.4);y=int(S.PIVOT[1]-v[1]*1.4)
        xx=i%cols*tw;yy=42+i//cols*th;d.text((xx+7,yy),name.title(),font=font(17,True),fill='#eee9d7')
        paste(im,read(case_id('eyes',i,'left')),xx+5,yy+25,(x-24,y-17,x+24,y+17),z)
    im.save(OUT/'eye_details.png')
def gif(anim,view):
    ids=[f'anim_{anim}_{i:02d}_{view}' for i in range(S.ANIMS[anim][0])];box=bounds(ids,8);w=(box[2]-box[0])*2;h=(box[3]-box[1])*2
    fr=[]
    for id in ids:
        a=Image.new('RGB',(w,h),F.BG);paste(a,read(id),0,0,box,2);fr.append(a)
    full=Image.new('RGB',(w,h*len(fr)))
    for i,p in enumerate(fr):full.paste(p,(0,i*h))
    pal=full.quantize(256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE);fr=[a.quantize(palette=pal,dither=Image.Dither.NONE) for a in fr]
    fr[0].save(OUT/f'{anim}_{view}.gif',save_all=True,append_images=fr[1:],duration=round(1000/S.ANIMS[anim][1]),loop=0,disposal=2,optimize=False)
def boards(results):
    groups=examples()
    for g in ('heads','parts','patterns','materials','mixtures'):
        items=groups[g];batch=8 if g in ('materials','patterns') else len(items)
        for v in ('battle','left'):
            for start in range(0,len(items),batch):
                grid(g,items,v,list(range(start,min(start+batch,len(items)))),2,2)
    grid('materials',groups['materials'],'battle',z=1,cols=4)
    closeup(groups['eyes'])
    ids=['moving_mix_battle']+[f'moving_mix_{i:02d}' for i in range(1,len(groups['mixtures']))];box=bounds(ids,7);w=box[2]-box[0];h=box[3]-box[1];tw=w+16;th=h+32
    im=Image.new('RGB',(tw*2,42+math.ceil(len(ids)/2)*th),F.BG);d=ImageDraw.Draw(im);d.text((8,8),'MOVING COMBINATIONS  /  NATIVE SCALE',font=font(19,True),fill='#eee9d7')
    for i,id in enumerate(ids):
        x=i%2*tw;y=42+i//2*th;d.text((x+8,y),next(r['name'] for r in results if r['id']==id),font=font(15,True),fill='#eee9d7');paste(im,read(id),x+8,y+25,box,1)
    im.save(OUT/'moving_materials.png')
    for a in ('idle','bite','crush'):
        for v in ('battle','left'):gif(a,v)
if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser();p.add_argument('--workers',type=int,default=5);p.add_argument('--resume',action='store_true');p.add_argument('--boards-only',action='store_true');a=p.parse_args()
    if a.boards_only:boards(json.loads((OUT/'validation.json').read_text()));raise SystemExit
    done={}
    if a.resume and (OUT/'partial.json').exists():done={r['id']:r for r in json.loads((OUT/'partial.json').read_text())}
    gr={};alljobs=jobs()
    for job in alljobs:
        if job[0] not in done:gr.setdefault(S.geometry_key(job[3]),[]).append(job)
    results=list(done.values());print(len(alljobs),'outputs,',len(gr),'traces',flush=True)
    with ProcessPoolExecutor(max_workers=a.workers) as ex:
        for f in as_completed([ex.submit(do_group,items) for items in gr.values()]):
            try:
                r=f.result();results.extend(r);(OUT/'partial.json').write_text(json.dumps(results,indent=2));print(len(results),'/',len(alljobs),r[0]['id'],flush=True)
            except Exception as err:print('ERROR',repr(err),flush=True);raise
    (OUT/'validation.json').write_text(json.dumps(results,indent=2));boards(results)
