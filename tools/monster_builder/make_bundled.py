"""Render the Great Beasts that ship inside the game (assets/generated/monsters), using the
Monster Builder's own generators, so a Season's random beasts include real Tortoise and Mantis art.

    python tools/monster_builder/make_bundled.py [--seed N]
"""
import argparse, os, random, shutil, sys
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'generated', 'monsters')
sys.path.insert(0, HERE)


def random_spec(r, opts):
    s = {}
    for p in opts.get('parts', []):
        ids = [o['id'] for o in p['options'] if o['id'] != '']
        s[p['key']] = r.choice(ids)
    for sl in opts.get('sliders', []):
        s[sl['key']] = round(sl['min'] + r.random() * (sl['max'] - sl['min']), 2)
    for mu in opts.get('multi', []):
        s[mu['key']] = [r.choice(mu['options'])['id']] if r.random() < .5 else []
    if opts.get('whole'):
        s['material'] = r.choice(opts['whole'])['id']
    return s


BEASTS = [  # (name, animal or (body, head))
    ('Crimson Mountain Shell', 'tortoise'),
    ('Moss-Back Elder', 'tortoise'),
    ('Sand Reaper', 'mantis'),
    ('Blue Prayer Blade', 'mantis'),
    ('Shell of Many Blades', ('tortoise', 'mantis')),
    ('Snapping Mantis', ('mantis', 'tortoise')),
    ('Ruby River Drake', 'serpent'),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--seed', type=int, default=7)
    a = ap.parse_args()
    os.environ['TEMPLE_USER_DIR'] = os.path.join(HERE, '_bundle_tmp')
    import animals as AN
    import monster_builder as MB
    r = random.Random(a.seed)
    shutil.rmtree(os.environ['TEMPLE_USER_DIR'], ignore_errors=True)
    for i, (name, kind) in enumerate(BEASTS):
        mid = MB.slug(name)
        m = {'id': mid, 'name': name, 'come': True, 'game': {'seed': 900000 + i * 7919}}
        if isinstance(kind, tuple):
            body, head = kind
            m.update(animal=body, chimera={'body': body, 'head': head, 'head_size': None},
                     specs={k: random_spec(r, AN.animals()[k].options()) for k in kind})
            m['game']['head_base'] = head
        else:
            animal = AN.animals()[kind]
            if kind == 'serpent':
                # A known approved-layer combination, selectable immediately in
                # New Game even before the background Season renderer finishes.
                spec = dict(head='river_drake', neck='plain', material='ruby', body_accessory='sail',
                            body_accessory_material='sapphire', tail_tip='crescent', tail_material='jade',
                            eye_style='eclipse', belly='belly_plates', stripes='stripes_dorsal',
                            mat_stripes='inherit', per_part=True)
            else:
                spec = random_spec(r, animal.options())
            m.update(animal=kind, chimera=False, spec=spec)
        print('rendering', name, flush=True)
        MB.write_game_monster(m, {})
    dst = os.path.abspath(OUT)
    shutil.rmtree(dst, ignore_errors=True)
    shutil.copytree(os.path.join(os.environ['TEMPLE_USER_DIR'], 'monsters'), dst)
    shutil.rmtree(os.environ['TEMPLE_USER_DIR'], ignore_errors=True)
    print('wrote', dst)


if __name__ == '__main__':
    main()

