from generate import build,A,P
from tortoise import walk,engine as E,shell as SH
from tortoise.accessories import ACCESSORIES,random_accessory,TREES
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
import random,numpy as np
from pathlib import Path
def check(j):
    k,s,sc=j
    m=build(head='loggerhead',neck='beta_sage',legs='balanced',eyes='black_bead',tail='blunt',shell=s,scutes=sc,shell_center_accessory=k)
    anchors=np.array(m['accessory_anchors'])
    f=m['frames']['body'];d,_=SH.sample(E.lib(),m.get('accessory_shell_before',m['shell']),anchors@f.R.T+f.c)
    assert np.max(np.abs(d))<.06,(k,s,sc,d)
    w=walk.model_at(m,.25,1.)
    a,b=m['frames']['body'],w['frames']['body']
    p=[q for q,o in zip(m['prims'],m['owner']) if o=='shell_accessory']
    q=[q for q,o in zip(w['prims'],w['owner']) if o=='shell_accessory']
    assert len(p)==len(q)
    for v,z in zip(p,q):
        assert np.allclose(a.R.T@(v['a']-a.c),b.R.T@(z['a']-b.c))
        assert v['accessory_finish']==z['accessory_finish'] and v['kind']==z['kind']
    return k,s,sc
if __name__=='__main__':
    from tortoise.accessories import OPTIONS
    for k in ('spirit_lanterns','ruined_shrine','bronze_bell','travelers_packs','thunder_rod'):
        assert k not in OPTIONS
        try:build(shell_center_accessory=k,clearance=False)
        except ValueError:pass
        else:raise AssertionError(k)
    jobs=[(k,s,sc) for k in ACCESSORIES for s,sc in [('A','1'),('B','0'),('C','4'),('D','3'),('E','9'),('F','10'),('G','8'),('H','6'),('I','8'),('J','7')]]
    with ProcessPoolExecutor(max_workers=4) as pool:r=list(pool.map(check,jobs))
    print(len(r),'shell/accessory combinations; every anchor surface valid and rigidly follows walk pose',flush=True)
    m=build(head='loggerhead',neck='beta_sage',legs='balanced',eyes='amber_round',wrinkles='ancient')
    now=P.render(m,-25,pivot=(120,146),size=(240,205))['rgba']
    old=np.array(Image.open('../Great_Tortoise_Eye_Review_22/eye_review22/loggerhead_amber_round_battle_full.png'))
    assert np.array_equal(now,old);print('Natural no-accessory rendering is pixel-identical',flush=True)
    rng=random.Random(28);rolls=[random_accessory(rng) for _ in range(10000)]
    print('Accessory roll study: none',rolls.count(None),'tree',sum(v in TREES for v in rolls),'other',sum(v in ACCESSORIES for v in rolls),flush=True)
