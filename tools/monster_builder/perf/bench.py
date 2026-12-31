"""How long the Builder takes, on this computer. Prints a table and writes benchmark.json.

    python perf/bench.py            # the views, camera, animations (a few minutes)
    python perf/bench.py --send     # also a whole Send to game for every beast (slow)

Run with the Builder closed. "cold" is the first time since starting; "warm" draws the same thing
again without the kept pictures, "kept" is what a repeat costs in the Builder itself.
"Card" is time spent waiting on the graphics card: the rest of the time is Python.
"""
import json, os, platform, statistics, sys, tempfile, time

import cases as C
B = C.B

card = [0.0, 0]            # seconds waiting for the graphics card, bytes read back


def watch_card():
    """Time the two marchers' round trips. (Only this process: views drawn side by side don't count.)"""
    for name in ('serpent_gpu', 'tortoise_gpu', 'tortoise_gpu_for_ape'):
        mod = sys.modules.get(name)
        if mod is None or not hasattr(mod, 'run'):
            continue

        if getattr(mod.run, 'watched', False):
            continue

        def timed(*a, _run=mod.run, **k):
            t = time.perf_counter()
            out = _run(*a, **k)
            card[0] += time.perf_counter() - t
            card[1] += sum(x.nbytes for x in (out if isinstance(out, tuple) else (out,)))
            return out
        timed.watched = True
        mod.run = timed


def forget():
    """Drop every kept picture, so the next one is really drawn."""
    if hasattr(B, '_kept'):             # (not there in older copies, which this can also time)
        B._kept.clear()
        B._kept_size[0] = 0
    B.CH._CACHE.clear()


def clock(work, again=2):
    """[cold, warm median, kept] in seconds, the card's share of warm, and MB read back."""
    forget()
    t = time.perf_counter()
    work()
    cold = time.perf_counter() - t
    watch_card()                        # the cats' and apes' copy of the marcher loads on first use
    warm = []
    for _ in range(again):
        forget()
        card[0], card[1] = 0.0, 0
        t = time.perf_counter()
        work()
        warm.append(time.perf_counter() - t)
    share, read = card[0], card[1]
    t = time.perf_counter()
    work()
    return {'cold': cold, 'warm': statistics.median(warm), 'kept': time.perf_counter() - t,
            'card': share, 'read_mb': read / 1e6}


def five(m):
    if hasattr(B, 'views'):
        return B.views(m)
    return [B.preview({'monster': m, 'facing': f}) for f in C.FACINGS]


def view(m, **camera):
    return lambda: B.preview({'monster': m, 'camera': camera} if camera else {'monster': m, 'facing': 'left'})


def main():
    start = time.perf_counter()
    B.AN.animals()
    gpu = B.AN.gpu_name()
    pool = getattr(B, 'POOL', None)
    if pool:
        pool.warm()
    out = {'computer': '%s, %s cores' % (platform.platform(), os.cpu_count()), 'card': gpu or 'none (processor)',
           'side_by_side': pool.size() if pool and pool.helps() else 1, 'start_s': round(time.perf_counter() - start, 2), 'rows': {}}
    print('%(computer)s\ncard: %(card)s, %(side_by_side)s at a time, start %(start_s)s s' % out, flush=True)
    m = C.plain('tortoise')
    B.AN.animals()['tortoise'].render(m['spec'], 'left')      # so the card is set up before it is asked
    marcher = sys.modules.get('tortoise_gpu')
    out['merge_on_card'] = bool(marcher and marcher._state.get('merge'))
    print('pixel merging on the card: %s' % ('yes' if out['merge_on_card'] else 'no'), flush=True)
    watch_card()
    rows = []
    for kind in C.BEASTS:
        m = C.plain(kind)
        walk = next(a for a in B.CH._anims(kind) if a != 'idle')
        rows += [(kind + ' five views', lambda m=m: five(m)),
                 (kind + ' main view', view(m, yaw=-30, pitch=20)),
                 (kind + ' camera turn', view(m, yaw=40, pitch=30)),
                 (kind + ' animation', view(m, yaw=-30, pitch=20, anim=walk))]
    for name, m in C.chimeras().items():
        rows += [('chimera %s five views' % name, lambda m=m: five(m)),
                 ('chimera %s main view' % name, view(m, yaw=-30, pitch=20))]
    print('%-44s %8s %8s %8s %8s %8s' % ('', 'cold s', 'warm s', 'kept s', 'card s', 'read MB'))
    for name, work in rows:
        r = out['rows'][name] = clock(work)
        print('%-44s %8.2f %8.2f %8.3f %8.2f %8.0f' % (name, r['cold'], r['warm'], r['kept'], r['card'], r['read_mb']), flush=True)
    if '--send' in sys.argv:
        with tempfile.TemporaryDirectory() as tmp:
            os.environ['TEMPLE_USER_DIR'] = tmp
            for kind in C.BEASTS:
                forget()
                t = time.perf_counter()
                B.write_game_monster(dict(C.plain(kind), id='bench_' + kind, name=kind), {})
                out['rows'][kind + ' send to game'] = {'cold': time.perf_counter() - t}
                print('%-44s %8.1f' % (kind + ' send to game', time.perf_counter() - t), flush=True)
    failed = [n for n in ('serpent_gpu', 'tortoise_gpu', 'tortoise_gpu_for_ape')
              if n in sys.modules and getattr(sys.modules[n], '_state', {}).get('dev', True) is None]
    if gpu and failed:
        out['card_failed'] = failed
        print('WARNING: the graphics card failed during the run (%s); some rows were drawn on the processor.' % ', '.join(failed))
    with open('benchmark.json', 'w') as f:
        json.dump(out, f, indent=1)
    print('written to', os.path.abspath('benchmark.json'))


if __name__ == '__main__':
    main()
