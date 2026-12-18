"""Review 30 geometry, owner/frame attachment, and optional regression render."""
import numpy as np
from generate import build,A,P
from tortoise.face_accessories import FACE_ACCESSORIES
from concurrent.futures import ProcessPoolExecutor
import hashlib
OWNERS={'face_accessory':'head','jaw_accessory':'jaw'}
def check(j):
    k,h=j
    m=build(head=h,neck='beta_sage',eyes='black_bead',legs='balanced',face_accessory=k,clearance=False)
    a=A.build(m['anatomy_spec'],A.Pose(head_yaw=23,head_pitch=8,jaw_open=30))
    for owner,f in OWNERS.items():
        p=[v for v,o in zip(m['prims'],m['owner']) if o==owner]
        q=[v for v,o in zip(a['prims'],a['owner']) if o==owner]
        assert len(p)==len(q)
        for x,y in zip(p,q):
            # Head-attached accessories follow skull rigidly; jaw-attached accessories open with jaw.
            f1,f2=m['frames'][f],a['frames'][f]
            assert np.allclose(f1.R.T@(x['a']-f1.c),f2.R.T@(y['a']-f2.c),atol=.0005),(k,h,owner)
            if x['kind']==1:assert np.allclose(f1.R.T@(x['b']-f1.c),f2.R.T@(y['b']-f2.c),atol=.0005)
            assert x['face_finish']==y['face_finish']
    return k,h
if __name__=='__main__':
    jobs=[(k,h) for k in FACE_ACCESSORIES for h in (*A.NATURAL_HEADS,*A.FANTASY_HEADS)]
    with ProcessPoolExecutor(max_workers=4) as pool:r=list(pool.map(check,jobs))
    print(len(r),'head/accessory combinations built and posed correctly',flush=True)
    # SHA-256 of raw RGBA from actual approved Review 29 volcano render.
    m=build(head='loggerhead',neck='beta_sage',legs='balanced',eyes='black_bead',tail='blunt',wrinkles='ancient',shell_center_accessory='volcano')
    now=P.render(m,-25,size=(286,242),pivot=(143,197))['rgba']
    assert hashlib.sha256(now.tobytes()).hexdigest()=='e916ec64b1bfe5ee8a84555ceb45260d46036743df83018dae9744ea513eb8f6'
    print('Approved volcano without facial accessory remains pixel-identical',flush=True)
