"""Development checks; run independently of the immutable golden suite."""
import sys, pathlib, hashlib, json
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[1]))
from dataclasses import replace
import numpy as np
from mantis import generator as G, anatomy as A
from mantis.presets import PRESETS

def same_layer(a,b,k):
    return len(a.layers[k])==len(b.layers[k]) and all(np.array_equal(x,y) for l,r in zip(a.layers[k],b.layers[k]) for x,y in zip(l,r))

def hash_frame(f):
    return hashlib.sha256(f.rgb.tobytes()+np.round(f.alpha*255).astype(np.uint8).tobytes()).hexdigest()[:20]

def main():
    golden=json.loads(pathlib.Path(__file__).with_name('golden.json').read_text())
    for a in A.BODY_ACCESSORIES+A.SCYTHE_ACCESSORIES:
        s=G.Spec(accessories=(a,),yaw=90)
        assert hash_frame(G.render(s))==golden['accessory/'+a],a
        s=replace(s,material='ruby',scythe='scimitar')
        old=G.render(s,keep_layers=True); new=G.render(replace(s,inherit_accessory_materials=True),keep_layers=True)
        assert np.array_equal(old.depth,new.depth) and np.array_equal(old.owner,new.owner) and np.array_equal(old.alpha,new.alpha),a
        assert not same_layer(old,new,a),a
        for k in old.layers:
            if k!=a: assert same_layer(old,new,k),(a,k)
    print('PASS all 12 accessories: legacy hashes, inherited shading, unchanged depth/ownership/other layers',flush=True)
    s=G.Spec(material='silver',overlays=('ink',),pattern='bands',accessories=('Dorsal spines','Wrist crown'),inherit_accessory_materials=True,anim='move',frame=3,yaw=90)
    f=G.render(s,keep_layers=True); plain=G.render(replace(s,overlays=(),pattern=''),keep_layers=True)
    for a in s.accessories: assert not same_layer(f,plain,a),a
    print('PASS surface overlay/pattern on posed accessories',flush=True)
    for p in ('body','arm_left','arm_right'):
        f=G.render(replace(s,remove=(p,)))
        assert not any(f.names[i]==p or f.names[i].startswith(p+'_') for i in np.unique(f.owner) if i>=0),p
    print('PASS inherited accessories retain removal ownership',flush=True)
    for name in ('ruby_duelist','sapphire_regent'):
        for yaw in G.FACINGS.values():
            spec=replace(PRESETS[name],yaw=yaw,inherit_accessory_materials=True)
            assert hash_frame(G.render(spec))==golden[f'preset/{name}/{yaw}']
    print('PASS 8 named-preset golden renders (no accessories)',flush=True)
if __name__=='__main__':main()
