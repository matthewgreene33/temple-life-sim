"""Current open random Serpent look generator with explicit quarantine.
The historical random_five_review/generate.py is deliberately archived and
unconstrained for reproducing prior first-draw specimens. Use this module now.
"""
from pathlib import Path
import argparse,random,secrets,json
from concurrent.futures import ProcessPoolExecutor
import serpent_catalog as S
import serpent_random_quality as Q

HOODED_NECK_CHANCE = .15

def roll_raw(seed,count,hood_chance=HOODED_NECK_CHANCE):
    rng=random.Random(seed)
    mats=Q.random_aspects(S.ASPECTS,S.MATERIALS)
    # Only actual volumetric/material overlays are sampled as extra marks, since
    # stripe, belly and spot marks are rolled directly in their respective layers.
    overlay_mats=[m for m in mats if S.MATERIALS.get(m,{}).get('overlays')]
    def override(body):
        return 'inherit' if rng.random()<.45 else rng.choice(mats)
    def optional_pattern():
        d={}
        for category,options in S.PATTERNS.items():
            p=rng.choice((None,*options))
            if p is not None:d[category]=p
        return d
    result=[]
    for i in range(count):
        head=rng.choice(S.HEADS);neck=(rng.choice(S.NECKS) if hood_chance == .5 else ('hooded' if rng.random() < hood_chance else 'plain'));body=rng.choice(mats)
        eyes=rng.choice(S.STYLES)
        tail=rng.choice(S.TT.TYPES);back=rng.choice(S.BA.TYPES)
        tailmat=override(body) if tail!='none' else 'inherit';backmat=override(body) if back!='none' else 'inherit'
        parts=[]
        h=rng.choice(('none','none','none','horn','horns'))
        if h!='none':parts.append(h)
        if rng.random()<.2:parts.append('spines')
        patterns={k:[p,body if rng.random()<.45 else rng.choice(mats)] for k,p in optional_pattern().items()}
        mark=rng.choice(overlay_mats) if rng.random()<.35 else None
        marks=[mark] if mark and mark!=body else []
        d=dict(head=head,neck=neck,eye_style=eyes,material=body,marks=marks,parts=parts,patterns=patterns,
               body_accessory=back,body_accessory_material=backmat,tail_tip=tail,tail_material=tailmat,mouth=True)
        S.from_game_look(d) # validate only; never reject for aesthetics
        result.append(d)
    return result

def generate(seed,count,hood_chance=HOODED_NECK_CHANCE):
    result=[]
    for raw in roll_raw(seed,count,hood_chance):
        look,changes=Q.cohere(raw)
        _,plan=S.from_game_look(look)
        Q.verify(look,plan)
        result.append({'rolled':raw,'look':look,'changes':changes})
    return result

def render_job(job):
    n,look,view,dest=job
    spec,plan=S.from_game_look(look,facing=view)
    im,em,m,c=S.render(spec,Path(dest)/f'snake_{n:02d}_{view}.png',plan_override=plan)
    assert im.getbbox() and len(m['eyes'])==2
    return (n,view)

if __name__=='__main__':
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument('--seed',type=int,default=None)
    a.add_argument('--count',type=int,default=5)
    a.add_argument('--out',type=Path,default=Path('random_quality_looks.json'))
    a.add_argument('--render',type=Path,help='Optional actual battle/side SDF sprite directory')
    a.add_argument('--workers',type=int,default=4)
    args=a.parse_args();seed=args.seed if args.seed is not None else secrets.randbits(64)
    result={'seed':seed,'count':args.count,'mode':'open random v3; 15% independent hood; quarantine + structural slots only','draws':generate(seed,args.count)}
    args.out.parent.mkdir(parents=True,exist_ok=True)
    args.out.write_text(json.dumps(result,indent=2))
    print(args.out)
    if args.render:
        args.render.mkdir(parents=True,exist_ok=True)
        jobs=[(i,r['look'],v,args.render) for i,r in enumerate(result['draws'],1) for v in ('battle','left')]
        with ProcessPoolExecutor(max_workers=args.workers) as ex:
            for done in ex.map(render_job,jobs):print(*done,flush=True)
