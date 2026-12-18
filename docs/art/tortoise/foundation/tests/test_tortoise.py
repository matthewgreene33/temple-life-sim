"""python tests/test_tortoise.py  -> technical checks only; they do not judge the art."""
import ctypes as ct, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import numpy as np
from scipy import ndimage as ndi
from tortoise import anatomy as A, engine as N, paint as P, shell as SH
L = N.lib(); POSES = {'rest':A.Pose(),'breathe':A.Pose(body=(0,.8,0)),'look':A.Pose(neck=(5,2,-1),head_yaw=22),'low':A.Pose(neck=(0,-4,2),head_pitch=8,body=(0,-1.5,0)),'lean':A.Pose(body=(1.5,0,1.5),body_pitch=3)}
def dist(m, pts, only=None, shell=1):
    pr = [p for p in m['prims'] if only is None or p['grp'] == only]; B = N.pack(pr); pts = np.ascontiguousarray(pts, float); d = np.zeros(len(pts))
    L.scene_sample(B.ctypes.data, len(pr), 4, ct.byref(m['shell']), shell, pts.ctypes.data, len(pts), d.ctypes.data); return d
bad = []; say = lambda ok, s: (print(('ok   ' if ok else 'FAIL ')+s), bad.append(s) if not ok else None)
for k, f in A.CANDIDATES.items():
    T = f(); M = {n: A.build(T, p) for n, p in POSES.items()}; r = M['rest']
    R = {v: P.render(r, y) for v, y in N.FACINGS.items()}
    again = P.render(A.build(f()), -90)['rgba']; say(np.array_equal(again, R['left']['rgba']), f'{k} same spec gives identical pixels')
    say(not np.array_equal(R['left']['rgba'], R['right']['rgba'][:, ::-1]), f"{k} left is not a mirrored right")
    for v, q in R.items():
        c = q['cap']['cov']; yy, xx = np.nonzero(c); n = ndi.label(c, np.ones((3,3)))[1]; e = min(yy.min(), xx.min(), N.H-1-yy.max(), N.W-1-xx.max())
        if n != 1 or e < 2: say(False, f'{k} {v}: {n} pieces, margin {e}px')
    say(True, f'{k} views checked: single connected sprite, inside the canvas') if not any(b.startswith(f'{k} ') and 'pieces' in b for b in bad) else None
    ids = {}; W0 = SH.surface_points(T.shell, L, r['shell'], 60, 24); B0 = r['frames']['body']; local = (W0-B0.c)@B0.R
    for n, m in M.items():
        F = m['frames']['body']; d, o = SH.sample(L, m['shell'], local@F.R.T+F.c); ids[n] = o[:, 0].astype(int); ids[n][o[:, 1] < 1e-6] = -1      # points exactly on a seam belong to both plates
        seg = [np.linalg.norm(m['frames'][g+'_lo'].c-m['frames'][g+'_up'].c) for g in ('fl_leg','fr_leg','hl_leg','hr_leg')]; low = [np.linalg.norm(m['frames'][g+'_foot'].c-m['frames'][g+'_lo'].c) for g in ('fl_leg','fr_leg','hl_leg','hr_leg')]
        s0 = [np.linalg.norm(r['frames'][g+'_lo'].c-r['frames'][g+'_up'].c) for g in ('fl_leg','fr_leg','hl_leg','hr_leg')]; l0 = [np.linalg.norm(r['frames'][g+'_foot'].c-r['frames'][g+'_lo'].c) for g in ('fl_leg','fr_leg','hl_leg','hr_leg')]
        if not (np.allclose(seg, s0, atol=.05) and np.allclose(low, l0, atol=.05)): say(False, f'{k}/{n} limb lengths drift {np.round(np.array(seg)-s0,2)} {np.round(np.array(low)-l0,2)}')
        eye = np.array([p['a'] for p in m['prims'] if p['grp'] == A.EYE]); claw = np.array([p['a'] for p in m['prims'] if p['grp'] == A.CLAW])
        de, dc = dist(m, eye, A.SKIN, 0), dist(m, claw, A.SKIN, 0)
        if de.max() > .6 or dc.max() > .4: say(False, f'{k}/{n} loose part: eye {de.max():.2f} claw {dc.max():.2f}')
        an = SH.anchors(T.shell, L, m['shell']); da = [abs(float(SH.sample(L, m['shell'], a['pos'][None])[0][0])) for a in an.values()]
        if max(da) > .1: say(False, f'{k}/{n} anchor off surface {max(da):.2f}')
        rimpts = np.array([SH.outline(T.shell, t)*1.03+[0, L.rim_lift(ct.byref(m['shell']), float(SH.outline(T.shell, t)[2]))+3.5, 0] for t in np.linspace(0, 2*np.pi, 96, endpoint=False)]); dr = dist(m, rimpts@F.R.T+F.c, A.SKIN, 0)
        if n == 'rest' and (dr < -.3).any(): say(False, f'{k}/{n} limb bulges {-dr.min():.1f} units over the rim')
        # skin must not push out through the plates
        pts = np.array([a['pos']+a['normal']*.5 for a in an.values()]); ds = dist(m, pts, A.SKIN, 0)
        if ds.min() < 0: say(False, f'{k}/{n} flesh through plate {[x for x, y in zip(an, ds) if y < 0]}')
    say(all(np.array_equal(ids['rest'][(ids['rest']>=0)&(v>=0)], v[(ids['rest']>=0)&(v>=0)]) for v in ids.values()), f'{k} scute identities stable over {len(M)} poses ({len(set(ids["rest"])-{-1})} plates)')
print('\n%d problem(s)' % len(bad)); sys.exit(bool(bad))
