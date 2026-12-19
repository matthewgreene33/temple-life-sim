"""Seeded, independently rolled Serpent looks using the approved catalog.

No aesthetic rerolls, no presets. A blank layer is a valid random result.
Known retired Thousand Eye / eye-count variations and separate Chimera work are excluded.
"""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import argparse,random,secrets,json,sys
import numpy as np
HERE=Path(__file__).resolve().parent;ROOT=HERE.parent;sys.path.insert(0,str(ROOT))
import serpent_catalog as S
OUT=HERE/'raw';OUT.mkdir(exist_ok=True)
def generate(seed,count):
    rng=random.Random(seed)
    mats=S.ASPECTS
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
        head=rng.choice(S.HEADS);neck=rng.choice(S.NECKS);body=rng.choice(mats)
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
def job(args):
    i,look,view=args;s,p=S.from_game_look(look,facing=view)
    path=OUT/f'snake_{i:02d}_{view}.png'
    im,em,m,c=S.render(s,path,plan_override=p)
    b=im.getbbox()
    assert b and b[0]>0 and b[1]>0 and b[2]<S.CANVAS[0] and b[3]<S.CANVAS[1],(i,view,b)
    assert len(m['eyes'])==2
    print(i,view,b,flush=True)
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('--seed',type=int,default=None);a.add_argument('--count',type=int,default=5);a=a.parse_args()
    seed=a.seed if a.seed is not None else secrets.randbits(64)
    looks=generate(seed,a.count)
    data=dict(seed=seed,count=a.count,selection='independent seeded RNG, first draw, no aesthetic rerolls',looks=looks)
    (HERE/'random_looks.json').write_text(json.dumps(data,indent=2))
    for i,look in enumerate(looks,1):
        (HERE/f'snake_{i:02d}.json').write_text(json.dumps(look,indent=2))
        print(i,look,flush=True)
    print('SEED',seed,flush=True)
    with ProcessPoolExecutor(max_workers=8) as ex:list(ex.map(job,[(i,look,v) for i,look in enumerate(looks,1) for v in ('battle','left')]))
