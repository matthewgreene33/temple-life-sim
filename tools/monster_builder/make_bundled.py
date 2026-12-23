"""Render the Great Beasts that ship inside the game (assets/generated/monsters), using the
Monster Builder's own generators, so a Season's random beasts include real Tortoise, Mantis, Great Cat and Great Ape art.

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
    ('Old Striped Master', 'cat'),
    ('Golden Temple Lion', 'cat'),
    ('Night Leopard', 'cat'),
    ('Red-Sash Ape', 'ape'),
    ('Thunder Fist Ape', 'ape'),
]

# the cats and apes that ship are chosen looks, not rolls
LOOKS = {
    'Old Striped Master': dict(pattern='tiger', coat='bengal', belly='white', marks='king'),
    'Golden Temple Lion': dict(body='lion', legs='lion', skull='lion', ruff='lion', mane='king', coat='golden', belly='cream', pattern='plain', neck='bell'),
    'Night Leopard': dict(body='jaguar', legs='jaguar', skull='jaguar', pattern='rosettes', coat='black', belly='smoke', eyes='topaz', marks='scar'),
    'Red-Sash Ape': dict(coat='russet', outfit='gi', gi='red_cloth', neck='beads', gloves='wraps'),
    'Thunder Fist Ape': dict(coat='black', per_part=True, coat_material='thunder'),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--seed', type=int, default=7)
    ap.add_argument('--only', nargs='*', help='add just these animals to what already ships, leaving the rest alone')
    a = ap.parse_args()
    os.environ['TEMPLE_USER_DIR'] = os.path.join(HERE, '_bundle_tmp')
    import animals as AN
    import monster_builder as MB
    r = random.Random(a.seed)
    shutil.rmtree(os.environ['TEMPLE_USER_DIR'], ignore_errors=True)
    for i, (name, kind) in enumerate(BEASTS):
        if a.only and kind not in a.only:
            continue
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
            elif kind in ('cat', 'ape'):
                spec = dict(animal.options()['defaults'], **LOOKS[name])
            else:
                spec = random_spec(r, animal.options())
            m.update(animal=kind, chimera=False, spec=spec)
        print('rendering', name, flush=True)
        MB.write_game_monster(m, {})
    dst = os.path.abspath(OUT)
    if not a.only:
        shutil.rmtree(dst, ignore_errors=True)
    shutil.copytree(os.path.join(os.environ['TEMPLE_USER_DIR'], 'monsters'), dst, dirs_exist_ok=True)
    shutil.rmtree(os.environ['TEMPLE_USER_DIR'], ignore_errors=True)
    print('wrote', dst)


if __name__ == '__main__':
    main()

