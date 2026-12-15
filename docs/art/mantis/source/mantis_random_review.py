"""Seeded art-only combinations from preserved approved geometry. No runtime rolls."""
import random, json
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_compound_study import board
from mantis_accessory_fit import body, accessory, ACCESSORIES, LABELS
import mantis_scythe_accessories as S
SEED=42
r=random.Random(SEED)
ROLLS=list(zip(r.sample(range(6),4),r.sample(['jade','gold','bronze','silver','ruby','sapphire','amethyst'],4),r.sample(list(ACCESSORIES),4),r.sample(list(S.FORMS),4),r.sample(['eye','jade','ruby','sapphire','amethyst'],4)))
YAW=(0,90,-90,180)
def render(yaw):
    with threadpool_limits(limits=1):
        cache={k:G.capture(ps,yaw) for k,ps in body(0).items() if k!='body'}
        default_eye=G.P['eye'].copy();out=[]
        for i,(bi,mat,back,scythe,eye) in enumerate(ROLLS):
            p=body(bi);caps={'body':G.capture(p['body'],yaw),**cache}
            G.P['eye']=default_eye if eye=='eye' else G.P[eye]
            extra=[(G.capture(accessory(p,'idle',0,back),yaw),mat,1.)]
            for sign in (-1,1):extra.append((G.capture(S.accessory(p,'idle',0,scythe,side_sign=sign),yaw),mat,1.))
            out.append(G.compose(caps,extra,mat));print(i,yaw,flush=True)
        return out
if __name__=='__main__':
    dest=Path('../review');print(ROLLS,flush=True)
    with ProcessPoolExecutor(max_workers=4) as ex:rows=np.asarray(list(ex.map(render,YAW))).transpose(1,0,2,3,4)
    labels=[f'{i+1} / {LABELS[b].split(" / ")[1]} | {m.title()} | {a} | {s}' for i,(b,m,a,s,e) in enumerate(ROLLS)]
    for j in (0,2):board(rows[j:j+2],labels[j:j+2],['Front','Right','Left','Rear'],f'MANTIS / RANDOM COMBINATIONS {j//2+1}','Seed 42 - actual SDF geometry - 3x native pixels',dest/f'random_mantis_{j//2+1}.png')
    np.savez_compressed(dest/'random_mantis_native.npz',rows=rows)
    (dest/'random_mantis_rolls.json').write_text(json.dumps(ROLLS,indent=2))
