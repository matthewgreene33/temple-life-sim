"""python tests/test_foundation.py : switches, heads and preservation of the simplified version."""
import glob, os, sys
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(H, '..'))
import numpy as np
from PIL import Image
from tortoise import anatomy as A, engine as N, paint as P, shell as SH
from generate import spec
from test_tortoise_helpers import dist, POSES
L = N.lib(); bad = 0
def say(ok, s):
    global bad; print(('ok   ' if ok else 'FAIL ')+s); bad += not ok
old = os.path.join(H, '..', '..', 'simplified', 'renders'); n = 0; same = True
for d in sorted(glob.glob(os.path.join(old, '[A-D]_*'))):
    m = A.build(spec(os.path.basename(d)[0]))
    for v, y in N.FACINGS.items(): same &= np.array_equal(P.render(m, y)['rgba'], np.array(Image.open(os.path.join(d, v+'.png')))); n += 1
say(same and n == 20, f'both switches on + current head = simplified version, {n} renders pixel for pixel')
pose0 = A.build(spec()); key = lambda m: [np.concatenate([np.ravel(p[k]) for k in sorted(p)]) for p in m['prims']]
for s, r, want in ((1,1,37),(1,0,13),(0,1,24),(0,0,0)):
    m = A.build(spec(scutes=bool(s), rim=bool(r))); say(all(np.array_equal(a, b) for a, b in zip(key(m), key(pose0))) and len(m['prims']) == len(pose0['prims']), f'scutes {s} rim {r}: every body part identical')
    ids = set(SH.sample(L, m['shell'], SH.surface_points(m['spec'].shell, L, m['shell'], 90, 30))[1][:, 0].astype(int))-{90}; say(len(ids) == want, f'scutes {s} rim {r}: {len(ids)} plates')
    for pn, po in POSES.items():
        q = A.build(spec(scutes=bool(s), rim=bool(r)), po); an = SH.anchors(q['spec'].shell, L, q['shell']); off = max(abs(float(SH.sample(L, q['shell'], a['pos'][None])[0][0])) for a in an.values())
        if off > .1: say(False, f'scutes {s} rim {r} {pn}: anchor {off:.2f} off the surface')
        pts = np.array([a['pos']+a['normal']*.5 for a in an.values()])
        if dist(q, pts, A.SKIN, 0).min() < 0: say(False, f'scutes {s} rim {r} {pn}: flesh through shell')
for h in A.HEADS:
    T = spec(head=h); m = A.build(T); f = lambda m: [k for k, o in zip(key(m), m['owner']) if o not in ('head','jaw','beak','eyes')]
    say(all(np.array_equal(a, b) for a, b in zip(f(m), f(pose0))), f'head {h}: body, neck, legs, tail identical')
    for pn, po in POSES.items():
        q = A.build(T, po); eye = np.array([p['a'] for p in q['prims'] if p['grp'] == A.EYE])
        if dist(q, eye, A.SKIN, 0).max() > .6: say(False, f'head {h} {pn}: loose eye')
        c = q['prims'][[i for i, o in enumerate(q['owner']) if o == 'head'][0]]['a']
        if dist(q, np.array([c]), A.SKIN, 0)[0] > -2: say(False, f'head {h} {pn}: head off neck')
    for v, y in N.FACINGS.items():
        r = P.render(m, y); k = len(np.unique(r['rgb'][r['alpha'] > 0], axis=0))
        if k > 15: say(False, f'head {h} {v}: {k} colours')
print(f'\n{bad} problem(s)'); sys.exit(bool(bad))
