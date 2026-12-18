"""Prove that the revised skull did not modify any previous cobra spine/hood."""
from pathlib import Path
import types,sys
import numpy as np
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
import serpent_catalog as S
import foundations as F
old=types.ModuleType('previous_catalog');old.__file__=S.__file__;sys.modules[old.__name__]=old
exec(compile((ROOT/'cobra_face_review/previous_catalog.py').read_text(),old.__file__,'exec'),old.__dict__)
select=lambda m:[p for p,t in zip(m['pr'],m['owners']) if t in ('body','hood')]
count=0
for anim,(n,fps) in S.ANIMS.items():
    for frame in range(n):
        m=S.build(S.Spec(head='cobra',anim=anim,frame=frame));o=old.build(old.Spec(head='cobra',anim=anim,frame=frame))
        assert np.array_equal(m['q'],o['q']) and np.array_equal(m['r'],o['r'])
        assert np.array_equal(F.pack(select(m)),F.pack(select(o)))
        assert len(m['eyes'])==2
        count+=1
print(f'PASS: {count} exact prior cobra body/hood poses and two eyes across all animations.')
