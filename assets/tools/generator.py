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
import disciple_extras as X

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


def pick_hair_colour(rng, old):
    """Natural browns/blacks mostly, the odd red or blond, and rarely a dye."""
    if old:
        return P.HAIR_OLD[int(rng.integers(len(P.HAIR_OLD)))]
    r = rng.random()
    pool = P.HAIR_DYED if r < 0.04 else P.HAIR_RARE if r < 0.16 else P.HAIR_COMMON
    return pool[int(rng.integers(len(pool)))]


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
    beard = None
    if build == 'm' and old and rng.random() < 0.8:
        beard = pick(D.BEARDS)
    elif build == 'm' and shape not in ('child',) and rng.random() < 0.12:
        beard = pick(['moustache', 'goatee'])
    skin = pick(list(P.SKIN))
    eye = pick(list(P.EYES))
    hair_col = pick_hair_colour(np.random.default_rng(seed + 9001), old)
    beard_col = hair_col
    if old and rng.random() < 0.5:
        beard_col = pick(P.HAIR_OLD)      # beards go grey before the head does
    c = dict(seed=seed, rank=rank, body=f'{shape}_{build}', shape=shape, build=build,
             head=pick(list(D.HEAD_SHAPES)), robe=robe, cloth=cloth, trim=pick([None, None, 'dark_cloth']),
             sash=pick(HALLS), legwear=pick(['trousers', 'wrapped']), shoes=pick(['cloth', 'sandals']),
             shoe_col=pick(['black_cloth', 'straw', 'brown_leather']), hair=hair, hair_col=hair_col,
             tie=pick(list(P.TIES)), pin=pick(list(P.PINS)), beard=beard, skin=skin, eye_col=eye,
             face=pick(list(D.FACES)), eyes=pick(list(PR.EYES)), brows=pick(list(PR.BROWS)),
             nose=pick(list(PR.NOSES)),
             extra=pick([None] * 5 + ['blush', 'freckles', 'mole', 'scar'] + (['wrinkles'] * 3 if old else [])))
    c.update(beard_col=beard_col, **random_extras(np.random.default_rng(seed + 31337), c, old))
    return c


def random_extras(rng, c, old):
    """Cheap variety layers: weapon (blade/hilt/tassel), headwear, hair
    ornament, earrings, neckwear, gear, robe trim, face mark. Every colour is
    its own palette choice."""
    pick = lambda xs: xs[int(rng.integers(len(xs)))]
    chance = lambda p: rng.random() < p
    f = c['build'] == 'f'
    ordained = c['hair'] == 'shaved'
    child = c['shape'] == 'child'
    e = {}
    # weapon: more likely higher up the ranks
    wp = dict(outer=0.05, inner=0.18, core=0.35, elder=0.12, abbot=0.06)[c['rank']]
    if chance(wp) and not child:
        e.update(blade=pick(X.BLADES), hilt=pick(X.HILTS), tassel=pick([None] + X.TASSELS),
                 blade_mat=pick(list(P.BLADE_MATS) + ['steel'] * 3), metal=pick(list(P.HILT_METALS)),
                 wrap=pick(list(P.WRAPS)), gem=pick(list(P.GEMS)), silk=pick(list(P.SILKS)), tassel_bead=pick(list(P.GEMS)))
    else:
        e.update(blade=None, hilt=None, tassel=None, blade_mat='steel', metal='brass', wrap='red_cord', gem='jade',
                 silk='red', tassel_bead='jade')
    # headwear
    if chance(0.3):
        pool = ['headband', 'scholar_cap', 'douli'] + ([] if ordained else ['guan'])
        e['headwear'] = pick(pool)
    else:
        e['headwear'] = None
    e['cap_col'] = pick(list(P.CAPS)); e['cap_trim'] = pick(list(P.HILT_METALS))
    e['band_col'] = pick(list(P.SILKS))
    # ornaments only where there is hair to hold them
    if not ordained and chance(0.3 if f else 0.07):
        e['ornament'] = pick(['flower', 'dangle', 'bow', 'hairpin'] if f else ['hairpin'])
    else:
        e['ornament'] = None
    e['jewel_metal'] = pick(list(P.HILT_METALS)); e['jewel_gem'] = pick(list(P.GEMS))
    e['flower_col'] = pick(list(P.SILKS) + list(P.HAIR_DYED))
    e['earring'] = pick(X.EARRINGS) if chance(0.28 if f else 0.06) else None
    # neckwear: ordained monks often carry prayer beads
    if chance(0.45 if ordained else 0.1):
        e['neck'] = pick(['mala', 'mala', 'mala_long'])
    elif chance(0.08):
        e['neck'] = 'scarf'
    else:
        e['neck'] = None
    e['bead_col'] = pick(list(P.BEADS)); e['bead_accent'] = pick(list(P.GEMS))
    e['scarf_col'] = pick(list(P.SILKS))
    e['gear'] = pick(X.GEAR) if chance(0.2) else None
    e['gear_col'] = pick(list(P.LEATHERS)); e['gear_strap'] = pick(list(P.LEATHERS))
    e['trim_robe'] = c['robe'] if c['rank'] != 'outer' and chance(0.45) else None
    e['robe_trim_col'] = pick(['abbot_gold', 'elder_red', 'dark_cloth', 'undyed', 'hall_indigo'])
    e['mark'] = pick(X.MARKS) if chance(0.16) else None
    e['mark_col'] = pick(list(P.MARK_COLS))
    return e


def rows_for(c):
    hrow = P.stubble_row(c['skin'], c['hair_col']) if c['hair'] == 'shaved' else P.hair_row(c['hair_col'], c['tie'], c['pin'])
    return dict(skin=P.skin_row(c['skin'], c['eye_col'], c['hair_col']), hair=hrow,
                beard=P.hair_row(c.get('beard_col', c['hair_col'])), robe=P.cloth_row(c['cloth'], c['trim']),
                sash=P.cloth_row(c['sash']), legwear=P.cloth_row('undyed'), shoes=P.shoe_row(c['shoe_col']),
                **extra_rows(c))


def extra_rows(c):
    r = {}
    if c.get('blade'):
        r['blade'] = P.blade_row(c['blade_mat'])
        r['hilt'] = P.hilt_row(c['metal'], c['wrap'], c['gem'])
        r['tassel'] = P.tassel_row(c['silk'], c['tassel_bead'])
    hw = c.get('headwear')
    if hw:
        r['headwear'] = P.flower_row(c['band_col']) if hw == 'headband' else P.jewel_row(c['jewel_metal'], c['jewel_gem']) if hw == 'guan' else P.cap_row('straw_hat' if hw == 'douli' else c['cap_col'], c['cap_trim'])
    orn = c.get('ornament')
    if orn:
        r['ornament'] = P.flower_row(c['flower_col']) if orn in ('flower', 'bow') else P.jewel_row(c['jewel_metal'], c['jewel_gem'])
    if c.get('earring'):
        r['earring'] = P.jewel_row(c['jewel_metal'], c['jewel_gem'])
    if c.get('neck'):
        r['neck'] = P.flower_row(c['scarf_col']) if c['neck'] == 'scarf' else P.bead_row(c['bead_col'], c['bead_accent'])
    if c.get('gear'):
        r['gear'] = P.gear_row(c['gear_col'], c['gear_strap'], c['jewel_metal'])
    if c.get('trim_robe'):
        r['trim'] = P.cloth_row(c['robe_trim_col'])
    if c.get('mark'):
        r['mark'] = P.mark_row(c['mark_col'])
    return r


def sprite(c, row_i=0, col=0):
    r = rows_for(c)
    stack = [('body', r['skin']), (f"legwear_{c['legwear']}", r['legwear']), (f"shoes_{c['shoes']}", r['shoes']),
             (f"robe_{c['robe']}", r['robe'])]
    if c.get('trim_robe'):
        stack.append((f"trim_{c['trim_robe']}", r['trim']))
    stack.append(('sash_knot', r['sash']))
    if c.get('gear'):
        stack.append((f"gear_{c['gear']}", r['gear']))
    if c.get('neck'):
        stack.append((f"neck_{c['neck']}", r['neck']))
    stack.append((f"face_{c['face']}", r['skin']))
    if c.get('mark'):
        stack.append((f"mark_{c['mark']}", r['mark']))
    if c['beard']:
        stack.append((f"beard_{c['beard']}", r['beard']))
    stack.append((f"hair_{c['hair']}", r['hair']))
    for L in ('headwear', 'ornament', 'earring'):
        if c.get(L):
            stack.append((f"{L}_{c[L]}", r[L]))
    if c.get('blade'):
        stack += [(f"blade_{c['blade']}", r['blade']), (f"hilt_{c['hilt']}", r['hilt'])]
        if c.get('tassel'):
            stack.append((f"tassel_{c['tassel']}", r['tassel']))
    return Cm.sprite_frame(c['body'], stack, row_i, col)


def portrait(c, emotion='neutral'):
    r = rows_for(c)
    stack = [('body', r['skin']), (f"robe_{c['robe']}", r['robe'])]
    if c.get('neck'):
        stack.append((f"neck_{c['neck']}", r['neck']))
    stack.append(('nose_' + c['nose'], r['skin']))
    if c['extra']:
        stack.append(('extra_' + c['extra'], r['skin']))
    stack += [('mouth_' + emotion, r['skin']), (f"eyes_{c['eyes']}_{emotion}", r['skin']),
              (f"brows_{c['brows']}_{emotion}", r['skin'])]
    if c.get('mark'):
        stack.append((f"mark_{c['mark']}", r['mark']))
    if c['beard']:
        stack.append((f"beard_{c['beard']}", r['beard']))
    stack.append((f"hair_{c['hair']}", r['hair']))
    for L in ('headwear', 'ornament', 'earring'):
        if c.get(L):
            stack.append((f"{L}_{c[L]}", r[L]))
    return Cm.portrait(c['body'], c['head'], stack)


def write_catalog(path):
    cat = dict(
        sprite_layers_draw_order=['body', 'legwear', 'shoes', 'robe', 'trim', 'sash', 'gear', 'neck', 'face', 'mark',
                                  'beard', 'hair', 'headwear', 'ornament', 'earring', 'blade', 'hilt', 'tassel'],
        extras=dict(blades=X.BLADES, hilts=X.HILTS, tassels=X.TASSELS, headwear=X.HEADWEAR, ornaments=X.ORNAMENTS,
                    earrings=X.EARRINGS, neckwear=X.NECKWEAR, gear=X.GEAR, marks=X.MARKS, trim=list(D.ROBES)),
        palette_extras=dict(blade=list(P.BLADE_MATS), hilt_metal=list(P.HILT_METALS), hilt_wrap=list(P.WRAPS),
                            gem=list(P.GEMS), silk=list(P.SILKS), beads=list(P.BEADS), caps=list(P.CAPS),
                            gear=list(P.LEATHERS), mark=list(P.MARK_COLS),
                            hair_common=P.HAIR_COMMON, hair_rare=P.HAIR_RARE, hair_dyed=P.HAIR_DYED, hair_old=P.HAIR_OLD),
        bodies=[f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf'],
        robes=list(D.ROBES), hairstyles=D.HAIRSTYLES, beards=D.BEARDS, sprite_faces=list(D.FACES),
        legwear=['trousers', 'wrapped'], shoes=['cloth', 'sandals'], sashes=['knot'],
        portrait=dict(marks=list(PR.MARKS), head_shapes=list(D.HEAD_SHAPES), eyes=list(PR.EYES), brows=list(PR.BROWS),
                      noses=list(PR.NOSES), extras=list(PR.EXTRAS), emotions=PR.EMOTIONS,
                      draw_order=['body', 'robe', 'nose', 'extra', 'mouth', 'eyes', 'brows', 'beard', 'hair']),
        palette_families=dict(skin=list(P.SKIN), hair=list(P.HAIR), cloth=list(P.CLOTH), shoes=list(P.SHOES),
                              ties=list(P.TIES), pins=list(P.PINS), eyes=list(P.EYES)),
        ranks={k: dict(robe=v[0], cloth=v[1], ordained=v[2]) for k, v in RANKS.items()}, halls=HALLS)
    json.dump(cat, open(path, 'w'), indent=1)
