import numpy as np
from generate import build
from tortoise import engine as E,shell as SH,walk
from tortoise.minor_shell import MINOR_SHELL
from minor_review31 import SPEC, ALT
import hashlib
from concurrent.futures import ProcessPoolExecutor
def check(job):
    k,s,sc,major=job
    m=build(shell=s,scutes=sc,shell_center_accessory=major,minor_shell_accessory=k,**SPEC)
    f=m['frames']['body'];roots=np.array(m.get('minor_shell_anchors',[]))
    if len(roots):
        d,_=SH.sample(E.lib(),m['shell'],roots@f.R.T+f.c)
        assert np.max(np.abs(d))<.07,(job,d)
    if k not in ('silver_lichen','golden_veins'):assert len(roots)>0,job
    w=walk.model_at(m,.25,1.);g=w['frames']['body']
    a=[p for p,o in zip(m['prims'],m['owner']) if o=='minor_shell'];b=[p for p,o in zip(w['prims'],w['owner']) if o=='minor_shell']
    assert len(a)==len(b)
    for p,q in zip(a,b):
        assert np.allclose(f.R.T@(p['a']-f.c),g.R.T@(q['a']-g.c)) and p['minor_finish']==q['minor_finish']
        if p['kind']==1:assert np.allclose(f.R.T@(p['b']-f.c),g.R.T@(q['b']-g.c))
    assert w['minor_shell_accessory']==k
    return job,len(roots)
if __name__=='__main__':
    pairs=[('A','1'),('B','0'),('C','4'),('D','3'),('E','9'),('F','10'),('G','8'),('H','6'),('I','8'),('J','7')]
    jobs=[(k,s,sc,None) for k in MINOR_SHELL for s,sc in pairs]+[(k,s,sc,major) for k,(s,sc,_,major) in ALT.items()]
    with ProcessPoolExecutor(max_workers=5) as pool:res=list(pool.map(check,jobs))
    print('Validated',len(res),'sampled shell/chute/accessory combinations and transported one walk pose',flush=True)
    from tortoise import paint as P
    m=build(shell_center_accessory='volcano',**SPEC)
    now=P.render(m,-25,size=(286,242),pivot=(143,197))['rgba']
    assert hashlib.sha256(now.tobytes()).hexdigest()=='e916ec64b1bfe5ee8a84555ceb45260d46036743df83018dae9744ea513eb8f6'
    print('Previous approved volcano rendering unchanged',flush=True)
