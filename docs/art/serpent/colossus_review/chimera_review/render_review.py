from dataclasses import replace,asdict
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import random,secrets,json,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import serpent_catalog as S
OUT=Path(__file__).resolve().parent;BG='#465157'
ARM=(('arms_left','mantis_classic_scythe','inherit',1.),('arms_right','mantis_classic_scythe','inherit',1.))
def choose():
    seed=secrets.randbits(64);rng=random.Random(seed);mat=rng.choice(S.ASPECTS[1:])
    # Randomize distinct eye style, primary hide, optional back spines, pattern, and
    # optionally the independently materialized donor arms. Keep requested donor head/arms.
    arm_mat=rng.choice(S.ASPECTS[1:]) if rng.random()<.45 else 'inherit'
    head_mat=rng.choice(S.ASPECTS[1:]) if rng.random()<.25 else 'inherit'
    arms=tuple((x[0],x[1],arm_mat,1.) for x in ARM)
    pats=() if mat.startswith('snake_') else tuple(rng.choice(v) for v in S.PATTERNS.values() if rng.random()<.35)
    marks=(rng.choice([x for x in S.ASPECTS[1:21] if x!=mat]),) if rng.random()<.20 else ()
    style=rng.choice(S.STYLES)
    a=S.Spec(material=mat,eye_style=style,spines=rng.random()<.5,marks=marks,patterns=pats,attachments=arms+(('head','tortoise_triceratops',head_mat,1.),))
    print('Random:',json.dumps(asdict(a)),seed,flush=True)
    return seed,a
def job(x):
    name,s=x;f=f'{name}_{s.facing}_{s.anim}_{s.frame}';im,em,m,c=S.render(s,OUT/'raw'/f'{f}.png')
    b=im.getbbox();assert b and b[0]>0 and b[1]>0 and b[2]<S.CANVAS[0] and b[3]<S.CANVAS[1],(f,b)
    own=np.array(m['owners'])[c['pid']]
    counts={p:int(np.count_nonzero(c['cov']&(own==p))) for p in ('chimera_arms_left','chimera_arms_right','chimera_head')}
    print(f,counts,flush=True)
    if s.facing in ('battle','down'): assert counts['chimera_arms_left'] and counts['chimera_arms_right'],(f,counts)
    return im
def bounds(ims):
    b=[i.getbbox() for i in ims];return min(x[0] for x in b)-7,min(x[1] for x in b)-7,max(x[2] for x in b)+7,max(x[3] for x in b)+7
def panel(im,b,z):
    a=im.crop(b);a=a.resize((a.width*z,a.height*z),Image.Resampling.NEAREST);p=Image.new('RGB',a.size,BG);p.paste(a,(0,0),a);return p
def gif(ims,name,z=2,fps=7):
    b=bounds(ims);p=[panel(im,b,z) for im in ims];p[0].save(OUT/name,save_all=True,append_images=p[1:],duration=round(1000/fps),loop=0,disposal=2,optimize=False)
    with Image.open(OUT/name) as g:assert g.n_frames>=5;print(name,g.n_frames,g.size,flush=True)
def board(ims,labels,name,z):
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',15);panels=[panel(im,bounds([im]),z) for im in ims];ww=[max(p.width,170) for p in panels]
    b=Image.new('RGB',(sum(ww)+8*(len(panels)+1),max(x.height for x in panels)+32),BG);d=ImageDraw.Draw(b);x=8
    for p,w,l in zip(panels,ww,labels):d.text((x,7),l,font=font,fill='#efede0');b.paste(p,(x+(w-p.width)//2,30));x+=w+8
    b.save(OUT/name)
if __name__=='__main__':
    existing=OUT/'random_triceratops_look.json'
    if existing.exists():
        doc=json.loads(existing.read_text());seed=doc['seed'];a,_=S.from_game_look(doc['runtime_look'])
    else:seed,a=choose()
    default=S.Spec(material='neutral',attachments=ARM);mantis=replace(default,attachments=ARM+(('head','mantis_classic_head','inherit',1.),))
    (OUT/'random_triceratops_look.json').write_text(json.dumps({'seed':seed,'spec':asdict(a),'runtime_look':{'body':'body','head':'blunt','material':a.material,'marks':list(a.marks),'eye_style':a.eye_style,'parts':['spines'] if a.spines else [],'patterns':{k:[p,a.material] for k,ps in S.PATTERNS.items() for p in a.patterns if p in ps},'chimera_attachments':[{'socket':x[0],'donor':x[1],'material':x[2],'scale':x[3]} for x in a.attachments]}},indent=2))
    # prioritize first frames for a quick fit check.
    jobs=[('serpent_arms',default),('triceratops',a),('mantis_head',mantis)]
    jobs += [(name,replace(s,frame=i)) for name,s in [('serpent_arms',default),('triceratops',a)] for i in range(1,6)]
    jobs += [(name,replace(s,facing='left')) for name,s in [('serpent_arms',default),('triceratops',a),('mantis_head',mantis)]]
    jobs += [('triceratops',replace(a,facing='down')),('triceratops',replace(a,facing='up'))]
    with ProcessPoolExecutor(max_workers=6) as ex:
        ims=list(ex.map(job,jobs))
    gif([ims[0],*ims[3:8]],'Serpent_Mantis_Scythes_Idle.gif')
    gif([ims[1],*ims[8:13]],'Serpent_Triceratops_Mantis_Chimera_Idle.gif')
    board([ims[1],ims[14]],['Battle -25°','Side -90°'],'Serpent_Triceratops_Chimera_Views.png',2)
    board([ims[0],ims[1],ims[2]],['Serpent head','Triceratops head','Mantis head'],'Serpent_Chimera_Native.png',1)
    board([ims[0],ims[13]],['Battle -25°','Side -90°'],'Serpent_Mantis_Scythes_Views.png',2)
    board([ims[16],ims[17]],['Front 0°','Rear 180°'],'Serpent_Chimera_Front_Rear.png',2)
