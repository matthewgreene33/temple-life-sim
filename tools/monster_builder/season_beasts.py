"""Render a Season's own Great Beasts with the Monster Builder's generators.

The game runs this in the background when a Season starts (scripts/season_beasts.gd), so every
Season gets brand-new beasts rolled from its seed instead of a fixed set:

    python season_beasts.py --seed 4242 --count 6 --out "<user://>/season_beasts/4242"

Each beast is written to OUT/<id>/ exactly like "Send to game" (monster.json, sheet.png,
sheet.json, battle depth frames). A beast's folder only appears once it is finished, so the game
can pick up beasts as they arrive. Running it again skips the ones already there, so a Season
that was closed half-way resumes where it stopped. The same seed always rolls the same beasts.
"""
import argparse, os, random, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

## Chance a beast wears one material over its whole body; the rest pick a material part by part.
WHOLE_BODY_MATERIAL = 0.7


def random_spec(r, opts, per_part):
    """The builder's Randomize button (ui.html randomSpec), with a seeded rng."""
    s = dict(opts.get('defaults') or {})
    s['per_part'] = per_part
    for p in opts.get('parts', []):
        s[p['key']] = r.choice([o['id'] for o in p['options']])
    for sl in opts.get('sliders', []):
        s[sl['key']] = round(sl['min'] + r.random() * (sl['max'] - sl['min']), 2)
    for mu in opts.get('multi', []):
        s[mu['key']] = [r.choice(mu['options'])['id']] if r.random() < .5 else []
    if opts.get('whole'):
        s['material'] = r.choice(opts['whole'])['id']
    if per_part:
        for m in opts.get('materials', []):
            s[m['key']] = r.choice([o['id'] for o in m['options']])
    return s


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--seed', type=int, required=True)
    ap.add_argument('--count', type=int, default=6)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    out = os.path.abspath(a.out)
    os.makedirs(out, exist_ok=True)
    import animals as AN
    import monster_builder as MB
    kinds = sorted(k for k, an in AN.animals().items() if an.status == 'current')
    if not kinds:
        sys.exit('no art generators could load')
    tmp_root = os.path.join(out, '_rendering')
    os.environ['TEMPLE_USER_DIR'] = tmp_root
    for i in range(a.count):
        mid = 'season_%d_%d' % (a.seed, i)
        if os.path.exists(os.path.join(out, mid, 'monster.json')):
            continue
        # Some random part combinations are ones an engine refuses (e.g. a face accessory on an old
        # head): roll that beast again. Each try has its own rng, so a resumed run rolls the same.
        for attempt in range(8):
            r = random.Random('%d/%d/%d' % (a.seed, i, attempt))
            kind = r.choice(kinds)
            per_part = r.random() >= WHOLE_BODY_MATERIAL
            animal = AN.animals()[kind]
            spec = animal.random_spec(r) if hasattr(animal, 'random_spec') else random_spec(r, animal.options(), per_part)
            m = {'id': mid, 'name': '', 'come': True, 'animal': kind, 'chimera': False, 'spec': spec,
                 'game': {'seed': r.randint(1, 2000000000), 'season_beast': True}}
            print('rendering', mid, kind, 'try', attempt + 1, flush=True)
            shutil.rmtree(tmp_root, ignore_errors=True)
            try:
                done = MB.write_game_monster(m, {})
            except Exception as e:
                print('  refused (%s: %s), rolling again' % (type(e).__name__, e), flush=True)
                continue
            # Move the finished beast into place in one step, so the game never sees half of it.
            dst = os.path.join(out, mid)
            shutil.rmtree(dst, ignore_errors=True)
            os.replace(done, dst)
            break
    shutil.rmtree(tmp_root, ignore_errors=True)
    # Every beast is playable now. Then the severed-limb layers, which take longer and can wait.
    import render_injuries
    for d in sorted(os.listdir(out)):
        folder = os.path.join(out, d)
        if os.path.exists(os.path.join(folder, 'monster.json')) and not os.path.exists(os.path.join(folder, 'injuries', 'layers.json')):
            try:
                render_injuries.generate(folder, max(1, AN.workers() - 1))
            except Exception as e:
                print('  no limb layers for %s (%s: %s)' % (d, type(e).__name__, e), flush=True)
    print('done', out, flush=True)


if __name__ == '__main__':
    main()

