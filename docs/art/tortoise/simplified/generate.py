"""Render the simplified Great Tortoise study.   python generate.py [--candidate A] [--out renders]
Writes, per candidate and view: native 240x192 transparent PNG and an .npz (colour, depth, normal, owner, scute id)."""
import argparse, hashlib, json, os
import numpy as np
from PIL import Image
from dataclasses import asdict
from tortoise import anatomy as A, engine as N, paint as P, shell as SH
def main():
    ap = argparse.ArgumentParser(); ap.add_argument('--candidate', choices=list(A.CANDIDATES)); ap.add_argument('--out', default='renders'); a = ap.parse_args(); man = {}
    for k in ([a.candidate] if a.candidate else A.CANDIDATES):
        T = A.CANDIDATES[k](); m = A.build(T); d = os.path.join(a.out, f"{k}_{T.title.replace(' ','_')}"); os.makedirs(d, exist_ok=True); h = {}
        for v, y in N.FACINGS.items():
            r = P.render(m, y); c = r['cap']; Image.fromarray(r['rgba']).save(os.path.join(d, v+'.png')); h[v] = hashlib.sha256(r['rgba'].tobytes()).hexdigest()
            names = sorted(set(r['owner'].ravel())); np.savez_compressed(os.path.join(d, v+'.npz'), rgba=r['rgba'], depth=c['depth'].astype('f4'), normal=c['normal'].astype('f4'), owner=np.searchsorted(names, r['owner'].astype(str)).astype('u1'), owner_names=np.array(names), scute=c['scute'].astype('i1'))
        S = m['shell']; an = {n: dict(pos=[round(float(x),3) for x in q['pos']], normal=[round(float(x),3) for x in q['normal']], id=q['id']) for n, q in SH.anchors(T.shell, N.lib(), S).items()}
        fr = {n: dict(origin=[round(float(x),3) for x in f.c], axes=[[round(float(x),4) for x in r_] for r_ in f.R.T]) for n, f in m['frames'].items()}
        json.dump(dict(spec=asdict(T), shell_anchors=an, frames=fr), open(os.path.join(d, 'anatomy.json'), 'w'), indent=1); man[k] = h; print(k, T.title)
    json.dump(man, open(os.path.join(a.out, 'sha256.json'), 'w'), indent=1)
if __name__ == '__main__': main()
