"""Spec -> sprite. Plumage colours, markings drawn from each feather's own quill and length, and any
universal material on any slot with the markings kept on top."""
import numpy as np

from . import anatomy as A, effects
from .anatomy import LAYERS, SUPERNATURAL, FRAMES_OF, V
from .motion import STANCES, ANIMS, pose, stance as moving
from ape import engine
from ape import paint as AP
from tortoise.paint import ramp, tones, flatten
from tiger import eyes, paint as TP

SIZE, PIVOT, SCALE = (820, 720), (410, 590), 2.25          # a Great Beast: a third bigger at the same pixel size
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': -28}
FRAMES = 6

COLOURS = {   # outline, five tones dark to light, sheen
    'snow': ramp('23262f 7a8296 a6afc2 cdd4df e8ecf0 fdfdf8 fdfdf8'),
    'pearl_grey': ramp('1c1f28 4a5266 6a7488 8c96a8 adb6c4 ccd3dc ccd3dc'),
    'slate': ramp('10141c 27303e 394556 4e5c70 66768a 8494a6 8494a6'),
    'blue_grey': ramp('121824 33445c 48607c 62809c 81a0ba a6c0d4 a6c0d4'),
    'ink': ramp('06060a 101018 1b1b26 292a38 3a3c4e 51546a 51546a'),
    'vermilion': ramp('270604 5c100a 93200f c43516 e65a26 fa8b4a fa8b4a'),
    'crimson': ramp('1c0306 4a0a10 741016 a0181c c82c28 e85440 e85440'),
    'gold': ramp('2b1a06 6d470c a87614 d8a624 f2cb45 ffe884 ffe884'),
    'russet': ramp('1f0d08 46180d 6c2a14 92421f b4622f d28a4a d28a4a'),
    'jade': ramp('06211a 0f4636 186b4e 289468 4cbc85 8ce0ac 8ce0ac'),
    'azure': ramp('081230 122a62 1c4894 2e6cbc 4c96d8 86c4ee 86c4ee'),
    'violet': ramp('15092a 301456 4c2080 6c32a6 9150c6 bc80e2 bc80e2'),
    'rose': ramp('26101a 6a2844 964062 c26082 e48ca4 f8bcca f8bcca'),
    'slate_leg': ramp('0e1014 22262e 343a44 4a525c 646e78 848e96 848e96'),
    'bone_leg': ramp('2a1f18 5a4636 8a7154 b89c76 dcc49a f4e6c4 f4e6c4'),
    'olive_beak': ramp('1a1808 3c3a18 5e5a26 827c38 a89e50 cec272 cec272'),
}
PLAIN = dict(TP.PLAIN)
EYE_COLOURS = dict(TP.EYE_COLOURS, crimson=((110, 8, 10), (232, 40, 30)), dark=((30, 18, 14), (90, 50, 26)))
PATTERNS = ('classic', 'tipped', 'banded', 'edged', 'eyed', 'clouds', 'plain')
# species: plumage by area, plus the parts it starts with. neck_dark: where the neck turns dark (front, all, top or none)
NATURE = {
    'red_crowned': dict(body_colour='snow', flight_colour='ink', covert_colour='snow', tail_colour='ink', neck_colour='ink', nape_colour='snow',
                        head_colour='ink', crown_colour='crimson', leg_colour='slate_leg', beak_colour='olive_beak', eyes='amber',
                        crest='none', beak='spear', tail='bustle', wings='broad', neck_mark='front'),
    'sarus': dict(body_colour='pearl_grey', flight_colour='slate', covert_colour='pearl_grey', tail_colour='pearl_grey', neck_colour='crimson', nape_colour='crimson',
                  head_colour='crimson', crown_colour='pearl_grey', leg_colour='bone_leg', beak_colour='bone_leg', eyes='copper',
                  crest='none', beak='heavy', tail='bustle', wings='long', neck_mark='top'),
    'grey_crowned': dict(body_colour='slate', flight_colour='russet', covert_colour='snow', tail_colour='ink', neck_colour='blue_grey', nape_colour='blue_grey',
                         head_colour='snow', crown_colour='ink', leg_colour='slate_leg', beak_colour='slate_leg', eyes='ice',
                         crest='golden_crown', beak='short', tail='stub', wings='broad', neck_mark='none'),
    'demoiselle': dict(body_colour='blue_grey', flight_colour='slate', covert_colour='blue_grey', tail_colour='slate', neck_colour='ink', nape_colour='blue_grey',
                       head_colour='ink', crown_colour='pearl_grey', leg_colour='slate_leg', beak_colour='olive_beak', eyes='crimson',
                       crest='ear_plumes', beak='short', tail='bustle', wings='long', neck_mark='front'),
    'black_necked': dict(body_colour='pearl_grey', flight_colour='ink', covert_colour='pearl_grey', tail_colour='ink', neck_colour='ink', nape_colour='ink',
                         head_colour='ink', crown_colour='crimson', leg_colour='slate_leg', beak_colour='olive_beak', eyes='gold',
                         crest='none', beak='spear', tail='bustle', wings='broad', neck_mark='top'),
}
# area colours and which material slot each belongs to
AREAS = ('body', 'flight', 'covert', 'tail', 'neck', 'nape', 'head', 'crown', 'leg', 'beak')
SLOTS = (*AREAS, 'marks', 'brow', 'crest', 'claw', 'horn', 'eyes', 'trim', 'cloth', 'jewel', 'crystal', 'flame', 'wood', 'blade', 'cloud', 'orb', 'iron')
DEFAULTS = {'trim': 'gold', 'jewel': 'ruby', 'crystal': 'diamond'}


def universal():
    return AP.universal()


def spec(**kw):
    """A full layer selection; anything not named takes the species' own, then the layer's first choice."""
    species = kw.get('species', 'red_crowned')
    s = {k: v[0] for k, v in LAYERS.items()}
    s.update(species=species, body=species, legs=species, skull=species)
    s.update(NATURE[species])
    s.update(pattern='classic', marks_colour='auto', cloth='red_cloth', eye_style='fierce', materials={}, stance='stand', anim=None, frame=0)
    for k, v in kw.items():
        assert k in s, k
        if k in LAYERS:
            assert v in LAYERS[k], (k, v)
        s[k] = v
    assert s['pattern'] in PATTERNS and s['stance'] in STANCES and s['eye_style'] in eyes.STYLES, s
    for a in AREAS:
        assert s[a + '_colour'] in COLOURS, a
    for k, v in s['materials'].items():
        assert k in SLOTS and (v in universal() or v in PLAIN), (k, v)
    return s


MARK_COLOURS = ('auto', 'auto', 'ink', 'gold', 'snow', 'crimson', 'azure', 'jade')
SHAPES = ('build', 'torso', 'neck_shape', 'head', 'beak', 'leg_shape', 'feet', 'wings', 'tail')
EXTRAS = ('mane', 'brows', 'crest', 'neck', 'back', 'guards', 'aura')


def roll(rng):
    """A random crane. Every shape, colour and material is rolled on its own, with no natural or spirit
    groups; each extra turns up about half the time so the bird is not buried in gear."""
    pick = lambda seq: seq[int(rng.integers(len(seq)))]
    sp = pick(list(NATURE))
    kw = dict(species=sp, stance=pick(list(STANCES)), pattern=pick(PATTERNS), marks_colour=pick(MARK_COLOURS),
              eyes=pick([*EYE_COLOURS, 'ruby', 'sapphire', 'topaz', 'amethyst']), eye_style=pick(eyes.STYLES),
              cloth=pick(['red_cloth', 'blue_cloth', 'gold_cloth', 'green_cloth', 'saffron', 'black_cloth']))
    for layer in SHAPES:
        kw[layer] = pick(LAYERS[layer])
    for layer in EXTRAS:
        kw[layer] = pick([c for c in LAYERS[layer] if c != 'none']) if rng.random() < .5 else 'none'
    for area in AREAS:
        kw[area + '_colour'] = pick(list(COLOURS))
    kw['materials'] = {slot: pick(universal()) for slot in ('body', 'covert', 'flight', 'tail', 'neck') if rng.random() < .15}
    return spec(**kw)


def model_of(s):
    st = moving(s['anim'], s.get('frame', 0)) if s['anim'] else pose(**STANCES[s['stance']])
    if not s['anim']:
        st['wag'] = 2 * np.pi * s['frame'] / FRAMES
    st['_frames'] = ANIMS[s['anim']][0] if s['anim'] else FRAMES
    phase = 2 * np.pi * s['frame'] / st['_frames']
    m = A.build(dict(s, eye_size=eyes.size(s['eye_style'])), st)
    m['B']['phase'] = phase
    m['veils'] = effects.living(m['C'], m['st'], m['B'], s['materials'])
    return m


def render(s=None, facing='battle', pitch=None, with_depth=False):
    s = s or spec()
    model = model_of(s)
    st, C = model['st'], model['C']
    prims, owner = C.S.prims, C.S.owner
    mats = s['materials']
    # the marcher walks every group id up to the largest, so pack them together and map back after
    groups = np.unique([p['grp'] for p in prims])
    packed = [dict(p, grp=int(np.searchsorted(groups, p['grp']))) for p in prims]
    c = engine.capture(packed, FACINGS[facing], SIZE, PIVOT, SCALE, pitch)
    c['grp'] = np.where(c['grp'] >= 0, groups[np.clip(c['grp'], 0, len(groups) - 1)], -1)
    c['frame'] = s['frame']
    cov, cam = c['cov'], c['cam']
    names = np.array(owner + [''])
    pid = np.clip(c['pid'], -1, len(names) - 1)
    own = np.where(cov, names[pid], '')
    grp = c['grp']

    ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]]
    hp = (((xs + .5 - cam.pivot[0]) / SCALE)[..., None] * cam.right + ((cam.pivot[1] - ys - .5) / SCALE)[..., None] * cam.up
          + (np.where(cov, c['depth'], 0) - 400.0)[..., None] * cam.fwd)

    soft = flatten(c['light'], grp, cov)
    light = (soft - .5) * 1.45 + .43 - .22 * c['ao']
    tt = np.clip(tones(light), 1, 5)
    depth = np.where(cov, c['depth'], 1e9)
    near_edge = np.zeros(cov.shape, bool)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        g, d = np.roll(grp, (dy, dx), (0, 1)), np.roll(depth, (dy, dx), (0, 1))
        near_edge |= cov & (d < depth - .8) & (g != grp) & (grp != A.EYES) & (g != A.EYES)
    tt[near_edge] = np.maximum(tt[near_edge] - 2, 1)

    # ---- each feather pixel knows how far out along its quill it is (u, 0..1) and how far across (v, -1..1)
    n = len(prims) + 1
    root, way, side = np.zeros((n, 3)), np.zeros((n, 3)), np.zeros((n, 3))
    length, width = np.ones(n), np.ones(n)
    is_leaf = np.zeros(n, bool)
    for i, (r, z, ln, wd, x) in C.info.items():
        root[i], way[i], length[i], width[i], side[i], is_leaf[i] = r, z, ln, wd, x, True
    leaf = cov & is_leaf[pid]
    q = hp - root[pid]
    u = np.clip((q * way[pid]).sum(-1) / length[pid], 0, 1)
    v = np.clip((q * side[pid]).sum(-1) / (width[pid] / 2), -1.2, 1.2)

    # ---- which surface is which
    area = own.copy().astype('<U12')
    body_leaf = (own == 'body') & leaf
    head_px = np.isin(own, ('head', 'crown'))
    neck_px = own == 'neck'
    mark = s['neck_mark']
    for line, gid in zip(model['necks'], (A.NECK, A.NECK2)):
        m = neck_px & (grp == gid)
        if not m.any():
            continue
        P = hp[m]
        near = np.argmin(((P[:, None, :] - line[None]) ** 2).sum(-1), axis=1)
        tang = np.gradient(line, axis=0)
        tang /= np.linalg.norm(tang, axis=1, keepdims=True)
        front = np.cross(tang, V(1, 0, 0))
        front = np.where((front[:, 2] + front[:, 1] * -.2 < 0)[:, None], -front, front)
        ahead = ((P - line[near]) * front[near]).sum(1)
        along = near / (len(line) - 1)
        if mark == 'front':
            pale = (ahead < .4) | (along < .22 + .05 * np.sin(P[:, 0]))
        elif mark == 'top':
            pale = along < .55
        else:
            pale = np.zeros(len(P), bool)
        col = np.where(pale, 'body' if mark == 'top' else 'nape', 'neck')
        area[m] = col
    if mark == 'front':                                        # the white stripe runs back from the eye
        for (hc, R, k, _), gid in zip(model['heads'], (A.HEAD, A.HEAD2)):
            m = head_px & (grp == gid)
            q3 = (hp - hc) @ R / k
            area[m & (own == 'head') & (q3[..., 2] < .5) & (q3[..., 1] > -2.6) & (q3[..., 1] < 3.4)] = 'nape'
    if s['species'] == 'grey_crowned':                         # white cheek patch under a black cap, red throat wattle
        for hc, R, k, _ in model['heads']:
            q3 = (hp - hc) @ R / k
            area[(own == 'head') & (q3[..., 1] > 2.6)] = 'crown'
            area[(own == 'head') & (q3[..., 1] < -4.0) & (q3[..., 2] > 0)] = 'wattle'

    for (hc, R, k, rig), gid in zip(model['heads'], (A.HEAD, A.HEAD2)):
        q3 = (hp - hc) @ R / k
        skin = (own == 'head') & (grp == gid)
        for mat, at, radii in rig['paint']:
            area[skin & ((((q3 - at) / (radii + .5)) ** 2).sum(-1) <= 1)] = 'nape' if mat == 'disc' else 'crown'

    ink = c['border'] | (c['crease'] & (grp != A.EYES))
    rgb = np.zeros((*cov.shape, 3), np.uint8)

    def put(mask, r):
        rgb[mask] = r[tt[mask]]
        rgb[mask & ink] = r[0]

    def surface(mask, slot, plain):
        if not mask.any():
            return
        name = mats.get(slot) or DEFAULTS.get(slot)
        if name is None:
            put(mask, plain)
        elif name in PLAIN:
            put(mask, PLAIN[name])
        else:
            where = c['loc']
            if name in ('living_flame', 'fire', 'living_magma'):
                beat = 2 * np.pi * s['frame'] / (ANIMS[s['anim']][0] if s['anim'] else FRAMES)
                where = hp + np.array((0.0, 2.6 * np.cos(beat), 2.6 * np.sin(beat)))
            rgb[mask] = AP.shared(name, c, mask, tt, where, c['normal'])
            rgb[mask & ink] = np.asarray(AP.eye_ramp(name)[1], np.uint8)

    colour = {a: COLOURS[s[a + '_colour']] for a in AREAS}
    for a in AREAS:
        m = cov & (area == a)
        slot = a
        if a in ('nape', 'head', 'neck') and not mats.get(a) and mats.get('body'):
            slot = 'body'
        if a == 'tail' and not mats.get('tail') and mats.get('flight'):
            slot = 'flight'
        surface(m, slot, colour[a])
        # over a material the species' dark areas stay dark: the same material cut deep
        if slot == 'body' and mats.get('body') not in (None, *PLAIN) and s[a + '_colour'] in ('ink', 'slate'):
            rgb[m] = (rgb[m] * .4).astype(np.uint8)
    put(cov & (area == 'wattle'), COLOURS['crimson'])
    surface(own == 'hackle', 'flight' if s['flight_colour'] == 'ink' else 'nape', COLOURS['ink'])
    put(own == 'gums', COLOURS['crimson'])
    surface(own == 'collar', 'body', colour['body'])
    surface(own == 'brow', 'brow', COLOURS['ink'])
    surface(own == 'brow_pale', 'brow', COLOURS['snow'])
    surface(own == 'casque', 'beak', COLOURS['gold'])
    put(own == 'sac', COLOURS['crimson'] if not mats.get('neck') and not mats.get('body') else PLAIN['cloud'])

    # ---- markings on the feathers
    feathers = leaf & np.isin(own, ('flight', 'covert', 'tail', 'body'))
    pattern = s['pattern']
    dark = np.zeros(cov.shape, bool)
    bright = np.zeros(cov.shape, bool)
    if pattern == 'classic':
        bright |= feathers & (np.abs(v) < .16) & (u > .12) & (u < .8) & (own != 'body')       # the quill line
    elif pattern == 'tipped':
        dark |= feathers & (u > .7 - .1 * np.abs(v))
    elif pattern == 'banded':
        dark |= feathers & (np.mod(u * length[pid] - 2.6 * np.abs(v), 9.0) < 3.6) & (u > .1)
    elif pattern == 'edged':
        dark |= feathers & ((np.abs(v) > .62) | (u > .88))
    elif pattern == 'eyed':
        r = np.hypot((u - .74) * length[pid] / 1.25, v * width[pid] / 2)
        big = feathers & (own != 'body')
        dark |= big & (r < 3.6) & (r > 1.7)
        bright |= big & (r <= 1.7)
    elif pattern == 'clouds':                  # a cloud scroll on every other feather, so it rides the feather shut or open
        x, y = (u - .6) * length[pid] / 1.2, v * width[pid] / 2
        r = np.hypot(x, y)
        dark |= feathers & (own != 'body') & (pid % 2 == 0) & (r < 5.2) & (np.mod(r - np.arctan2(y, x) * .45, 2.8) < 1.2)
        trunk = cov & ~leaf & (own == 'body')  # the trunk never changes shape, so its scrolls sit on the trunk
        if trunk.any():
            P = hp[trunk] - st['belly']
            d, val = TP.hashed(P, 15.0, 9)
            ang = np.arctan2(P[:, 1] + P[:, 0] * .4, P[:, 2])
            dark[trunk] = (d < 6.2) & (np.mod(d - ang * .85 + val * 6, 3.6) < 1.25)
    for a in ('body', 'covert', 'flight', 'tail'):
        for mask, up in ((dark & (own == a), False), (bright & (own == a), True)):
            if not mask.any():
                continue
            if s['marks_colour'] != 'auto' or mats.get('marks'):
                surface(mask, 'marks', COLOURS[s['marks_colour'] if s['marks_colour'] != 'auto' else 'gold'])
                continue
            # 'auto': the surface's own colour or material, pushed lighter on dark feathers and darker on pale ones
            slot_mat = mats.get(a) or (mats.get('flight') if a == 'tail' else None)
            base = rgb[mask].astype(float)
            pale_base = slot_mat is None and s[a + '_colour'] in ('ink', 'slate', 'russet')
            if up or pale_base:
                rgb[mask] = (base * .7 + 255 * .3 * (1.0 if up else .8)).astype(np.uint8)
            else:
                rgb[mask] = (base * .36).astype(np.uint8)

    crest_r = COLOURS['gold'] if s['crest'] == 'golden_crown' else COLOURS['snow'] if s['crest'] == 'ear_plumes' else colour['crown']
    surface(own == 'crest', 'crest', crest_r)
    surface(own == 'crest_tip', 'crest', COLOURS['ink'])
    surface(own == 'claw', 'claw', PLAIN['claw'])
    surface(own == 'ivory', 'claw', PLAIN['ivory'])
    surface(own == 'horn', 'horn', PLAIN['horn'])
    surface(own == 'trim', 'trim', PLAIN['gold_cloth'])
    surface(own == 'jewel', 'jewel', PLAIN['red_cloth'])
    surface(own == 'crystal', 'crystal', PLAIN['cloud'])
    surface(own == 'wood', 'wood', PLAIN['wood'])
    surface(own == 'blade', 'blade', PLAIN['blade'])
    surface(own == 'cloud', 'cloud', PLAIN['cloud'])
    surface(own == 'orb', 'orb', PLAIN['spirit'])
    surface(np.isin(own, ('iron', 'crust')), 'iron', PLAIN['iron'])
    surface(own == 'cloth', 'cloth', PLAIN[s['cloth']])
    for name in ('wrap', 'paper', 'tassel', 'dark'):
        put(own == name, PLAIN['white_cloth' if name == 'wrap' else name])
    rgb[(own == 'paper') & (np.mod(hp[..., 1], 4.0) < 1.5) & (np.abs(hp[..., 0] - st['head_at'][0]) < 1.2) & ~ink] = (172, 24, 20)
    flame = own == 'flame'
    if flame.any():
        if mats.get('flame'):
            surface(flame, 'flame', None)
        else:
            wob = np.sin(hp[..., 1] * .5 + hp[..., 0] * .3 - 2 * np.pi * s['frame'] / FRAMES)
            rgb[flame] = (232, 90, 20)
            rgb[flame & (wob > -.2)] = (246, 140, 28)
            rgb[flame & (wob > .5)] = (255, 204, 60)
            rgb[flame & ink] = (120, 26, 10)
    for name, cols in AP.FX.items():
        m = own == name
        if not m.any():
            continue
        if name in AP.GLOWING:
            rgb[m] = cols[np.clip(tt + 1, 2, 5)[m]]
            rgb[m & ink] = cols[1]
        else:
            put(m, cols)

    # ---- hide: scaled rings round the legs, a dark tip on the beak
    ring_ = (own == 'leg') & (np.mod(hp[..., 1] + .35 * hp[..., 2], 4.6) < 1.25) & ~ink
    rgb[ring_] = (rgb[ring_] * .62).astype(np.uint8)
    for (hc, R, k, rig), gid in zip(model['heads'], (A.BEAK, A.BEAK2)):
        push = rig['beak'][1]
        tip = (own == 'beak') & (grp == gid) & (((hp - hc) @ R[:, 2]) / k > 19 + push) & ~ink
        rgb[tip] = (rgb[tip] * .45).astype(np.uint8)

    # ---- eyes
    gem = mats.get('eyes') or (s['eyes'] if s['eyes'] in TP.A.EYES_SPIRIT else None)
    cut = AP.eye_ramp(gem) if gem else None
    deep, iris = (tuple(int(x) for x in cut[i]) for i in (2, 4)) if gem else EYE_COLOURS[s['eyes']]
    big = eyes.size(s['eye_style'])
    for (hc, R, k, rig), gid in zip(model['heads'], (A.HEAD, A.HEAD2)):
        ex, ey, ez = rig['eye']
        er = rig['eye_r'] * big
        q3 = (hp - hc) @ R / k
        hx, hy, hz = q3[..., 0], q3[..., 1], q3[..., 2]
        mine = (grp == gid) & (np.linalg.norm(hp - hc, axis=-1) < 20 * k)
        sg = np.sign(hx)
        # u runs back to front across the face of the eyeball (turned forward on some heads), v up
        t = np.radians(rig['turn'])
        eu = ((hz - ez) * np.cos(t) - (hx - sg * ex) * sg * np.sin(t)) / er
        ev = (hy - ey) / er
        # an almond set into the skull, the front corner lower than the back: no eyeball stands proud of the head
        deep_ = (hx - sg * ex) * sg * np.cos(t) + (hz - ez) * np.sin(t)
        along = np.clip(1 - (eu / 1.35) ** 2, 0, None)
        lid = ev + .26 * eu
        e = cov & np.isin(own, ('head', 'crown')) & mine & (np.abs(deep_) < er * 1.3) & (along > 0) & (lid < .68 * along ** .6) & (lid > -.6 * along ** .8)
        if not e.any():
            continue
        ev = ev * rig['squint']                            # below 1 opens the lids wider
        shut = st['blink'] > .5
        lit = eyes.shade(rgb, e, s['eye_style'], eu, ev, deep, iris, cut, c['light'], shut)
        rim = cov & ~e & mine & (np.roll(e, 1, 0) | np.roll(e, -1, 0) | np.roll(e, 1, 1) | np.roll(e, -1, 1))
        lid_line = cov & ~e & mine & np.roll(e, -2, 0)     # a heavier upper lid gives the look
        rgb[rim | lid_line] = (8, 4, 6)
        if not shut:
            for half in (hx < 0, hx > 0):
                yy, xx = np.nonzero(lit & half)
                if len(yy):
                    j = np.lexsort((xx, yy))[0]
                    rgb[yy[j], xx[j]] = (255, 250, 222)

    alpha = np.where(cov, 255, 0)
    zbuf = np.where(cov, c['depth'], 1e9)

    def screen(p):
        at = cam.to_cam(p)
        return np.array((PIVOT[0] + at[0] * SCALE, PIVOT[1] - at[1] * SCALE)), (p @ cam.fwd) + 400.0

    def stroke(pts, col, width_=1, bias=2.5, a=255):
        for p0, p1 in zip(pts, pts[1:]):
            s0, d0 = screen(p0)
            s1, d1 = screen(p1)
            steps = int(np.abs(s1 - s0).max() * 1.5) + 1
            for t in np.linspace(0, 1, steps):
                x, y = (s0 + (s1 - s0) * t).astype(int)
                for w in range(width_):
                    if 0 <= x < SIZE[0] and 0 <= y + w < SIZE[1] and d0 + (d1 - d0) * t < zbuf[y + w, x] + bias:
                        rgb[y + w, x] = col
                        alpha[y + w, x] = max(alpha[y + w, x], a)

    if st['gust'] > .25:                                       # wind thrown forward off the wings
        for k, (x, y, z) in enumerate(((-46, 66, 30), (-22, 44, 46), (0, 78, 52), (24, 50, 46), (46, 70, 30), (-10, 24, 40), (14, 30, 42))):
            pts = [V(x * (1 + .25 * t) + 5 * np.sin(t * 5 + k), y + 4 * np.sin(t * 4 + k), z + 26 * t + 8 * (s['frame'] % 2)) for t in np.linspace(0, 1, 9)]
            stroke(pts, (214, 240, 244) if k % 2 else (170, 212, 224), width_=2 if k % 3 == 0 else 1, bias=60, a=int(255 * st['gust']))

    for name in ('fx_mist', 'fx_shadow'):
        blobs = [v_ for v_ in model['veils'] if v_[0] == name]
        if not blobs:
            continue
        ys2, xs2 = ys + .5, xs + .5
        thick = np.zeros(cov.shape)
        behind_of = np.where(cov, c['depth'], 1e9)
        for k, (_, p, wide, tall) in enumerate(blobs):
            (sx, sy), z = screen(p)
            dx, dy = (xs2 - sx) / (wide * SCALE), (ys2 - sy) / (tall * SCALE)
            dy = dy + .35 * np.sin(dx * 2.4 + k - model['B']['phase'])
            thick += np.where(behind_of > z - 4, np.exp(-(dx * dx + dy * dy) * 1.4), 0)
        a = np.round(np.minimum(1 - np.exp(-thick * 1.1), .9 if name == 'fx_shadow' else .75) * 6) / 6
        m = a > .1
        col = AP.FX[name][np.clip(np.round(2 + a * 3).astype(int), 1, 5)]
        over = m & cov
        rgb[over] = (rgb[over] * (1 - a[over][:, None]) + col[over] * a[over][:, None]).astype(np.uint8)
        rgb[m & ~cov] = col[m & ~cov]
        alpha = np.where(m & ~cov, np.maximum(alpha, (a * 255).astype(int)), alpha)
    out = np.dstack([rgb, alpha]).astype(np.uint8)
    if with_depth:    # sprite pixels behind the pivot plane, for the battle view; infinite off the body
        return out, np.where(cov, (c['depth'] - 400.0) * cam.scale, np.inf)
    return out
