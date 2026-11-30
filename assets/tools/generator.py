"""Reference random-disciple generator: picks one option per layer (sprite
AND portrait use the same picks), so a few hundred parts give a practically
endless cast. The game can port this logic; it only needs the option lists
in assets/generated/parts.json."""
import json, os
import numpy as np
import palettes as P
import disciple as D
import portrait as PR
import compose as Cm

RANKS = {   # robe cut, cloth, ordained (shaved)?
    'outer': ('work_tunic', 'outer_grey', False),
    'inner': ('standard', 'inner_ochre', False),
    'core':  ('standard', 'core_saffron', True),
    'elder': ('formal', 'elder_red', True),
    'abbot': ('formal', 'abbot_gold', True),
}
HALLS = ['hall_indigo', 'hall_jade', 'hall_crimson', 'hall_plum', 'hall_sky', 'hall_umber']
LAY_HAIR_M = ['topknot', 'ponytail', 'cropped', 'long']
LAY_HAIR_F = ['twin_buns', 'braid', 'long', 'ponytail', 'topknot']


def random_disciple(seed, rank=None):
    rng = np.random.default_rng(seed)
    pick = lambda xs: xs[int(rng.integers(len(xs)))]
    rank = rank or pick(['outer'] * 5 + ['inner'] * 3 + ['core'] * 2 + ['elder', 'abbot'][:1 + (rng.random() < 0.2)])
    build = pick(['m', 'f'])
    if rank in ('elder', 'abbot'):
        shape = pick(['elder', 'elder', 'average', 'heavy', 'slim'])
    elif rank == 'outer':
        shape = pick(['child', 'slim', 'average', 'average', 'broad', 'heavy'])
    else:
        shape = pick(['slim', 'average', 'average', 'broad', 'heavy'])
    old = shape == 'elder' or rank in ('elder', 'abbot')
    robe, cloth, ordained = RANKS[rank]
    hair = 'shaved' if ordained else pick(LAY_HAIR_M if build == 'm' else LAY_HAIR_F)
    hair_col = pick(['grey', 'white', 'salt_pepper']) if old else pick(['black'] * 4 + ['blue_black', 'dark_brown', 'brown'])
    beard = None
    if build == 'm' and old and rng.random() < 0.8:
        beard = pick(D.BEARDS)
    elif build == 'm' and shape not in ('child',) and rng.random() < 0.12:
        beard = pick(['moustache', 'goatee'])
    skin = pick(list(P.SKIN))
    eye = pick(list(P.EYES))
    c = dict(seed=seed, rank=rank, body=f'{shape}_{build}', shape=shape, build=build,
             head=pick(list(D.HEAD_SHAPES)), robe=robe, cloth=cloth, trim=pick([None, None, 'dark_cloth']),
             sash=pick(HALLS), legwear=pick(['trousers', 'wrapped']), shoes=pick(['cloth', 'sandals']),
             shoe_col=pick(['black_cloth', 'straw', 'brown_leather']), hair=hair, hair_col=hair_col,
             tie=pick(list(P.TIES)), pin=pick(list(P.PINS)), beard=beard, skin=skin, eye_col=eye,
             face=pick(list(D.FACES)), eyes=pick(list(PR.EYES)), brows=pick(list(PR.BROWS)),
             nose=pick(list(PR.NOSES)),
             extra=pick([None] * 5 + ['blush', 'freckles', 'mole', 'scar'] + (['wrinkles'] * 3 if old else [])))
    return c


def rows_for(c):
    hrow = P.stubble_row(c['skin'], c['hair_col']) if c['hair'] == 'shaved' else P.hair_row(c['hair_col'], c['tie'], c['pin'])
    return dict(skin=P.skin_row(c['skin'], c['eye_col'], c['hair_col']), hair=hrow,
                beard=P.hair_row(c['hair_col']), robe=P.cloth_row(c['cloth'], c['trim']),
                sash=P.cloth_row(c['sash']), legwear=P.cloth_row('undyed'), shoes=P.shoe_row(c['shoe_col']))


def sprite(c, row_i=0, col=0):
    r = rows_for(c)
    stack = [('body', r['skin']), (f"legwear_{c['legwear']}", r['legwear']), (f"shoes_{c['shoes']}", r['shoes']),
             (f"robe_{c['robe']}", r['robe']), ('sash_knot', r['sash']), (f"face_{c['face']}", r['skin'])]
    if c['beard']:
        stack.append((f"beard_{c['beard']}", r['beard']))
    stack.append((f"hair_{c['hair']}", r['hair']))
    return Cm.sprite_frame(c['body'], stack, row_i, col)


def portrait(c, emotion='neutral'):
    r = rows_for(c)
    stack = [('body', r['skin']), (f"robe_{c['robe']}", r['robe']), ('nose_' + c['nose'], r['skin'])]
    if c['extra']:
        stack.append(('extra_' + c['extra'], r['skin']))
    stack += [('mouth_' + emotion, r['skin']), (f"eyes_{c['eyes']}_{emotion}", r['skin']),
              (f"brows_{c['brows']}_{emotion}", r['skin'])]
    if c['beard']:
        stack.append((f"beard_{c['beard']}", r['beard']))
    stack.append((f"hair_{c['hair']}", r['hair']))
    return Cm.portrait(c['body'], c['head'], stack)


def write_catalog(path):
    cat = dict(
        sprite_layers_draw_order=['body', 'legwear', 'shoes', 'robe', 'sash', 'face', 'beard', 'hair'],
        bodies=[f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf'],
        robes=list(D.ROBES), hairstyles=D.HAIRSTYLES, beards=D.BEARDS, sprite_faces=list(D.FACES),
        legwear=['trousers', 'wrapped'], shoes=['cloth', 'sandals'], sashes=['knot'],
        portrait=dict(head_shapes=list(D.HEAD_SHAPES), eyes=list(PR.EYES), brows=list(PR.BROWS),
                      noses=list(PR.NOSES), extras=list(PR.EXTRAS), emotions=PR.EMOTIONS,
                      draw_order=['body', 'robe', 'nose', 'extra', 'mouth', 'eyes', 'brows', 'beard', 'hair']),
        palette_families=dict(skin=list(P.SKIN), hair=list(P.HAIR), cloth=list(P.CLOTH), shoes=list(P.SHOES),
                              ties=list(P.TIES), pins=list(P.PINS), eyes=list(P.EYES)),
        ranks={k: dict(robe=v[0], cloth=v[1], ordained=v[2]) for k, v in RANKS.items()}, halls=HALLS)
    json.dump(cat, open(path, 'w'), indent=1)
