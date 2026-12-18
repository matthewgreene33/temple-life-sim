from pathlib import Path
import sys,random,secrets,json
from dataclasses import replace,asdict
from concurrent.futures import ProcessPoolExecutor
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import serpent_catalog as S
OUT=Path(__file__).resolve().parent
def job(s):
    im,em,m,c=S.render(s)
    assert im.getbbox() and len(m['eyes'])==2
    return im
if __name__=='__main__':
    seed=secrets.randbits(64); r=random.Random(seed)
    material=r.choice(S.ASPECTS[1:])
    eye=r.choice(S.STYLES)
    horn=r.choice(['none','none','none','horn','horns'])
    spines=r.random()<.3
    mark=(r.choice([m for m in S.ASPECTS[1:21] if m!=material]),) if r.random()<.28 else ()
    # Natural hides carry species markings, so don't randomly obscure with a second print.
    pats=tuple(r.choice(v) for v in S.PATTERNS.values() if r.random()<.25) if not material.startswith('snake_') else ()
    spec=S.Spec(head='cobra',material=material,eye_style=eye,horn=horn,spines=spines,marks=mark,patterns=pats,facing='battle')
    print('Random draw:',json.dumps(asdict(spec)), 'seed:',seed,flush=True)
    jobs=[replace(spec,anim=a,frame=i) for a in ('idle','bite','crush') for i in range(S.ANIMS[a][0])]
    with ProcessPoolExecutor(max_workers=6) as ex:
        ims=list(ex.map(job,jobs))
    b=[im.getbbox() for im in ims];m=10
    crop=(min(v[0] for v in b)-m,min(v[1] for v in b)-m,max(v[2] for v in b)+m,max(v[3] for v in b)+m)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',15)
    size=((crop[2]-crop[0])*2,(crop[3]-crop[1])*2+28)
    frames=[]; durations=[]
    # Idle pose, bite, recovery, crush, recovery, repeat.
    timeline=[(i,'',200) for i in range(6)]+[(6+i,'BITE',83 if i!=3 else 125) for i in range(6)]+[(0,'',450)]+[(12+i,'CRUSH',83 if i!=3 else 125) for i in range(6)]+[(0,'',650)]
    for i,label,dt in timeline:
        sprite=ims[i].crop(crop).resize((size[0],size[1]-28),Image.Resampling.NEAREST)
        frame=Image.new('RGB',size,'#30383e');frame.paste(sprite,(0,28),sprite)
        if label:ImageDraw.Draw(frame).text((size[0]//2,12),label,font=font,fill='#efede0',anchor='mm')
        frames.append(frame);durations.append(dt)
    p=OUT/'Random_Great_Cobra_Attacks.gif'
    frames[0].save(p,save_all=True,append_images=frames[1:],duration=durations,loop=0,disposal=2,optimize=False)
    (OUT/'look.json').write_text(json.dumps({'seed':seed,'spec':asdict(spec),'plan':S.material_plan(spec),'frames':len(frames),'camera_yaw':-25},indent=2))
    with Image.open(p) as im:
      print('GIF',im.n_frames,im.size,p.stat().st_size,flush=True);assert im.n_frames>=18
      im.seek(9); im.convert('RGB').save(OUT/'bite_inspection.png')
      im.seek(16); im.convert('RGB').save(OUT/'crush_inspection.png')
