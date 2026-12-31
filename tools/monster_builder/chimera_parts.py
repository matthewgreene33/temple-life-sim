"""Splitting each beast into parts, for chimeras.

Every primitive an engine sculpts is filed under a slot (head, arms, legs, tail, wings, shell or torso)
and, for paired limbs, a side. A render can then keep any set of them, and reports where each one is in
the engine's own world, which is what chimera.py needs to move a part onto another body.
Only numpy here: the Serpent's worker process imports this too."""
import copy
import numpy as np

SLOTS = ('head', 'arms', 'legs', 'tail', 'wings', 'shell')


def side(slot, x):
    return slot + (':L' if x > 0 else ':R') if slot in ('arms', 'legs', 'wings') else slot + ':'


def add(info, key, pts, radii):
    part = info.setdefault(key, {'pts': [], 'r': []})
    for p, r in zip(pts, radii):
        part['pts'].append([float(v) for v in p])
        part['r'].append(float(r))


def wanted(key, keep, drop):
    slot = key.split(':')[0]
    if keep is not None:
        return key in keep or slot + ':*' in keep
    return not (drop and (key in drop or slot + ':*' in drop))


def marcher_prim(p):
    """(points, radii) of a primitive in the Tortoise marcher's form: a ball at a, or a cone a to b."""
    a = np.asarray(p['a'], float)
    if p.get('kind', 0) == 0:
        return [a], [float(np.max(np.abs(np.asarray(p['b'], float))))]
    return [a, np.asarray(p['b'], float)], [float(p.get('r1', 1)), float(p.get('r2', 1))]


def file_prims(prims, slot_of):
    """[key per primitive], info."""
    keys, info = [], {}
    for i, p in enumerate(prims):
        pts, radii = marcher_prim(p)
        key = side(slot_of(i, p), np.mean([q[0] for q in pts]))
        keys.append(key)
        add(info, key, pts, radii)
    return keys, info


# ---------------------------------------------------------------- Great Tortoise

TORTOISE_HEAD = {'head', 'eyes', 'eyelid', 'jaw', 'beak', 'face_accessory'}


def tortoise_slot(owner):
    if owner in TORTOISE_HEAD:
        return 'head'
    if owner.startswith(('fl_leg', 'fr_leg')):
        return 'arms'
    if owner.startswith(('hl_leg', 'hr_leg')):
        return 'legs'
    if owner.startswith('tail'):
        return 'tail'
    if owner.startswith(('minor_shell', 'plant_', 'shell')):
        return 'shell'
    return 'torso'


# ---------------------------------------------------------------- Mantis (prims with .kind and .args)

def mantis_prim(p):
    if p.kind == 'ellipsoid':
        return [p.args[0]], [float(np.max(p.args[1]))]
    a, b, ra, rb = p.args[:4]
    return [a, b], [float(ra), float(rb)]


def mantis_slot(name, p):
    if name in ('head', 'eyes', 'mandibles', 'antennae'):
        return 'head'
    if name.startswith('arm'):
        return 'arms'
    pts, _ = mantis_prim(p)
    if max(abs(q[0]) for q in pts) > 3:
        return 'legs'
    return 'tail' if np.mean([q[2] for q in pts]) < -4 else 'torso'      # the abdomen counts as the tail


def mantis_filter(parts, keep, drop, info):
    """The Mantis's {layer: [prims]} with only the wanted prims, and every part filed into info."""
    out = {}
    for name, prims in parts.items():
        kept = []
        for p in prims:
            pts, radii = mantis_prim(p)
            slot = mantis_slot(name, p)
            x = (1 if name.startswith('arm_left') else -1) if slot == 'arms' else np.mean([q[0] for q in pts])
            key = side(slot, x)
            if name != 'antennae':                      # feelers would swamp the head's size
                add(info, key, pts, radii)
            if wanted(key, keep, drop):
                kept.append(p)
        if kept:
            out[name] = kept
    return out


# ---------------------------------------------------------------- Great Serpent

def serpent_filter(owners, prims, keep, drop, shift=(0.0, -5000.0, 0.0)):
    """Unwanted prims are moved far below the canvas (other code holds them by index). Returns
    (prims, info). The first third of the body is the tail; the quarter by the head is the torso
    that other parts hang from."""
    body = [i for i, o in enumerate(owners) if o == 'body']
    order = {i: n / max(1, len(body) - 1) for n, i in enumerate(body)}
    out, info = [], {}
    for i, (p, owner) in enumerate(zip(prims, owners)):
        if owner in ('head', 'jaw', 'eye', 'horn', 'horns', 'fang', 'tongue', 'mouth_inside'):
            slot = 'head'
        elif owner.startswith('tail') or (i in order and order[i] < .33):
            slot = 'tail'
        else:
            slot = 'torso' if order.get(i, 1.0) > .72 else 'coil'
        a = np.asarray(p['a'], float)
        if p.get('kind') == 0:
            pts, radii = [a], [float(np.max(np.abs(np.asarray(p['b'], float))))]
        else:
            pts, radii = [a, np.asarray(p.get('b', a), float)], [float(p.get('r1', 1)), float(p.get('r2', 1))]
        key = side(slot, a[0])
        add(info, key, pts, radii)
        if not wanted('torso:' if slot == 'coil' else key, keep, drop):
            p = dict(p)
            for k in ('a',) + (('c',) if p.get('kind') == 0 else ('b',)):
                if k in p:
                    p[k] = np.asarray(p[k], float) + shift
        out.append(p)
    return out, info


# ---------------------------------------------------------------- Great Cat, Great Ape, Sacred Crane

class Cut:
    """What the next build() keeps, and what it saw."""
    keep = drop = None
    info = None


def _tagger(prims_of, f, tag):
    def inner(*a, **k):
        prims = prims_of(a)
        n = len(prims)
        f(*a, **k)
        for p in prims[n:]:
            p[tag] = True
    return inner


def hook_creature(kind, anatomy):
    """Wrap the engine's build() once, so that Cut decides which parts come out of it."""
    if hasattr(anatomy, 'CUT'):
        return anatomy.CUT
    cut = anatomy.CUT = Cut()
    build = anatomy.build
    if kind == 'crane':
        sculpt = lambda a: a[0].S.prims
        head = anatomy.head

        def tagged_head(C, *a, **k):
            n = len(C.S.prims)
            out = head(C, *a, **k)
            for p in C.S.prims[n:]:
                p['_head'] = True
            return out
        anatomy.head = tagged_head
        for key, f in list(anatomy.CRESTS.items()):
            if f:
                anatomy.CRESTS[key] = _tagger(sculpt, f, '_head')
        anatomy.leg_gear = _tagger(sculpt, anatomy.leg_gear, '_legs')

        def slot_of(owner):
            def of(i, p):
                own, grp = owner[i], p['grp']
                if p.get('_head'):
                    return 'head'
                if p.get('_legs') or own in ('leg', 'claw'):
                    return 'legs'
                if own == 'tail':
                    return 'tail'
                return 'wings' if own in ('flight', 'covert') and 20 <= grp < 50 else 'torso'
            return of
    else:
        for name in ('ball', 'cone'):
            setattr(anatomy.Head, name, _tagger(lambda a: a[1].prims, getattr(anatomy.Head, name), '_head'))
        if kind == 'ape':
            for key, f in list(anatomy.BODY_LAYERS['tail'].items()):
                if f:
                    anatomy.BODY_LAYERS['tail'][key] = _tagger(lambda a: a[0].prims, f, '_tail')

        def slot_of(owner):
            def of(i, p):
                grp = p['grp']
                if p.get('_tail'):
                    return 'tail'
                if kind == 'cat':
                    if p.get('_head') or grp in (anatomy.HEAD, anatomy.FACE, anatomy.EYES, anatomy.JAW, anatomy.EAR, anatomy.EAR_IN):
                        return 'head'
                    base = grp - 20 if grp - 20 in anatomy.FPAW + anatomy.HPAW else grp
                    if base in anatomy.FORE + anatomy.FPAW:
                        return 'arms'
                    if base in anatomy.HIND + anatomy.HPAW:
                        return 'legs'
                    return 'tail' if grp in (anatomy.TAIL, anatomy.TAIL2, anatomy.TUFT) else 'torso'
                if p.get('_head') or grp in (anatomy.HEAD, anatomy.FACE, anatomy.EYES, anatomy.HEAD + 50):
                    return 'head'
                if grp in (anatomy.ARM_L, anatomy.ARM_R, anatomy.HAND_L, anatomy.HAND_R) or anatomy.TORSO + 14 <= grp < anatomy.TORSO + 18:
                    return 'arms'
                if grp in (anatomy.LEG_L, anatomy.LEG_R, anatomy.FOOT_L, anatomy.FOOT_R):
                    return 'legs'
                return 'torso'
            return of

    def cut_build(*a, **k):
        m = build(*a, **k)
        C = m['C'] if kind == 'crane' else None
        prims, owner = (C.S.prims, C.S.owner) if C else (m['prims'], m['owner'])
        keys, cut.info = file_prims(prims, slot_of(owner))
        if cut.keep is None and not cut.drop:
            return m
        kept = [i for i, key in enumerate(keys) if wanted(key, cut.keep, cut.drop)]
        if C:
            if 'torso' not in {keys[i].split(':')[0] for i in kept}:
                m['st'] = dict(m['st'], gust=0)          # lent wings bring no wind of their own
            C.info = {n: C.info[i] for n, i in enumerate(kept) if i in C.info}
            C.S.prims = [prims[i] for i in kept]
            C.S.owner = [owner[i] for i in kept]
            return m
        m['prims'] = [prims[i] for i in kept]
        m['owner'] = [owner[i] for i in kept]
        has = {keys[i].split(':')[0] for i in kept}
        if 'torso' not in has:
            m['veils'] = []
        if 'arms' not in has:
            m['stance'] = dict(m['stance'], slash=0)
        if 'head' not in has:   # whiskers, face markings and roars are painted round the head frame: move it out of sight
            m['stance'] = dict(m['stance'], roar=0)
            m['head'] = copy.copy(m['head'])
            m['head'].c = m['head'].c + np.array((0.0, -5000.0, 0.0))
        return m
    anatomy.build = cut_build
    return cut
