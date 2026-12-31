"""Picture-for-picture test: has a change to the renderer altered a single pixel?

    python perf/regress.py save ref.pkl       # with the code you trust
    python perf/regress.py check ref.pkl      # after changing it

Draws every beast (default and rolled looks, five angles, the free camera, animation frames), the
chimeras, and battle depth frames. TEMPLE_GPU=0 tests the processor path, TEMPLE_GPU=any a software
graphics adapter (lavapipe), which is how the shaders are checked on a machine without a card.
--quick draws one look per beast.
"""
import os, pickle, sys, time
os.environ.setdefault('MB_WORKERS', '1')        # one at a time: the same pictures, no contention
import numpy as np

import cases as C
B, CH = C.B, C.CH


def pictures(quick):
    AN = B.AN
    for kind in C.BEASTS:
        for seed in (None,) if quick else (None, 11, 12, 13):
            m = C.plain(kind, seed)
            name = '%s/%s' % (kind, seed)
            for f in C.FACINGS:
                a = AN.animals()[kind]
                yield '%s/%s' % (name, f), a.render(m['spec'], f)
            for yaw, pitch in ((-30, 20), (140, 60)):
                frames = B.camera_frames(m, yaw, pitch, still=True)[0]
                yield '%s/camera%d' % (name, yaw), frames[0]
            if seed in (None, 11):
                for anim in [a for a in CH._anims(kind) if a != 'idle'][:1 if quick else 3]:
                    for i, frame in enumerate(B.camera_frames(m, 25, 24, anim)[0]):
                        yield '%s/%s%d' % (name, anim, i), frame
    for name, m in C.chimeras().items():
        for f in C.FACINGS:
            yield 'chimera/%s/%s' % (name, f), CH.render(m, f)
        for i, frame in enumerate(B.camera_frames(m, -30, 20, 'move')[0]):
            yield 'chimera/%s/move%d' % (name, i), frame
    # the depth the battle view uses
    for kind in ('mantis', 'tortoise'):
        m = C.chimeras()['tortoise_mantis_arms' if kind == 'tortoise' else 'cat_ape_wings_tail']
        for i, (rgba, depth, at) in enumerate(CH._frames(m, [('idle', 0, 'battle', 18)])):
            yield 'depth/%s%d' % (kind, i), rgba
            yield 'depth/%s%d_z' % (kind, i), np.nan_to_num(depth, posinf=1e9)


def main():
    mode, path = sys.argv[1], sys.argv[2]
    quick = '--quick' in sys.argv
    print('drawing on', B.AN.gpu_name() or 'the processor', flush=True)
    ref = pickle.load(open(path, 'rb')) if mode == 'check' else {}
    got, bad, t = {}, [], time.time()
    for name, img in pictures(quick):
        got[name] = np.array(img)
        if len(got) % 20 == 0:
            print('  %d pictures, %.0f s' % (len(got), time.time() - t), flush=True)
        if mode == 'check':
            want = ref.get(name)
            if want is None:
                bad.append((name, 'not in the reference'))
            elif want.shape != got[name].shape:
                bad.append((name, 'size %s, was %s' % (got[name].shape, want.shape)))
            elif not np.array_equal(want, got[name]):
                d = want != got[name]
                px = d.any(-1) if d.ndim == 3 else d
                bad.append((name, '%d pixels differ, worst %s' % (px.sum(), np.abs(want.astype(float) - got[name]).max())))
    if mode == 'save':
        pickle.dump(got, open(path, 'wb'))
        print('saved %d pictures in %.0f s' % (len(got), time.time() - t))
        return
    for name, why in bad[:30]:
        print('DIFFERS', name, why)
    print('%d pictures, %d differ, %.0f s' % (len(got), len(bad), time.time() - t))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
