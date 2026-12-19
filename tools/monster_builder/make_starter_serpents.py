"""Render the Great Serpents that ship with the game as ready-made art for a Season's first beasts.

A Season's own beasts (season_beasts.py) take minutes each to render on the player's PC, and the
first beast of every Season is a serpent that arrives early on Day 1. Until a Season beast is ready
the game uses one of these instead of the old layered sprite (scripts/season_beasts.gd starter()).
They are not on the New Game list.

    python tools/monster_builder/make_starter_serpents.py [--count 4] [--seed 2026]

Each is the Serpent engine's own seeded Randomize, exactly as the Season renderer rolls it.
"""
import argparse, os, random, shutil, sys
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'generated', 'starter_beasts')
sys.path.insert(0, HERE)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--count', type=int, default=4)
    ap.add_argument('--seed', type=int, default=2026)
    ap.add_argument('--only', type=int, default=-1, help='render just this index (to run several in parallel)')
    a = ap.parse_args()
    out = os.path.abspath(OUT)
    os.makedirs(out, exist_ok=True)
    import animals as AN
    import monster_builder as MB
    serpent = AN.animals()['serpent']
    for i in range(a.count):
        if a.only >= 0 and i != a.only:
            continue
        mid = 'starter_serpent_%d' % i
        tmp = os.path.join(HERE, '_starter_tmp_%d' % i)
        os.environ['TEMPLE_USER_DIR'] = tmp
        for attempt in range(8):
            r = random.Random('%d/%d/%d' % (a.seed, i, attempt))
            spec = serpent.random_spec(r)
            m = {'id': mid, 'name': '', 'come': True, 'animal': 'serpent', 'chimera': False, 'spec': spec,
                 'game': {'seed': 700000 + i * 7919, 'starter': True}}
            print('rendering', mid, 'try', attempt + 1, flush=True)
            shutil.rmtree(tmp, ignore_errors=True)
            try:
                done = MB.write_game_monster(m, {})
            except Exception as e:
                print('  refused (%s: %s), rolling again' % (type(e).__name__, e), flush=True)
                continue
            dst = os.path.join(out, mid)
            shutil.rmtree(dst, ignore_errors=True)
            shutil.move(done, dst)
            break
        shutil.rmtree(tmp, ignore_errors=True)
    print('wrote', out)


if __name__ == '__main__':
    main()
