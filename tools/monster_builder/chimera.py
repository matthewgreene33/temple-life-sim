"""Chimera mode: any part of any Great Beast on any body.

Every engine renders in the same orthographic camera angle and reports a depth for each pixel, so a
chimera is made from separate renders per frame: the body without the parts being replaced, and each
borrowed part drawn by its own engine. chimera_parts.py says where every part is in 3D, so a borrowed
part is scaled and set where the body's own was (or where one would sit, on a body that never had one),
then merged pixel by pixel with the nearest surface winning.
"""
import copy, json, os, sys
import numpy as np
import animals as AN
import chimera_parts as CP
import fastpool as FP

PREVIEW_PAD = 48          # room round the body's own cell for bigger parts in the preview
LABELS = {'head': 'Head', 'arms': 'Arms / front legs', 'legs': 'Legs / hind legs', 'tail': 'Tail', 'wings': 'Wings', 'shell': 'Shell'}
# Which beasts have each part to lend (the Mantis's tail is its abdomen).
DONORS = {'head': ('tortoise', 'mantis', 'serpent', 'cat', 'ape', 'crane'), 'arms': ('tortoise', 'mantis', 'cat', 'ape'),
          'legs': ('tortoise', 'mantis', 'cat', 'ape', 'crane'), 'tail': ('tortoise', 'mantis', 'serpent', 'cat', 'ape', 'crane'),
          'wings': ('crane',), 'shell': ('tortoise',)}
EXTRA = {'extra_arms': 'arms', 'extra_legs': 'legs'}      # a pair more, on top of whatever the body has
EXTRA_LABELS = {'extra_arms': 'Extra pair of arms', 'extra_legs': 'Extra pair of legs'}
FEATURED = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'featured_chimeras.json')
_CACHE = {}               # one rendered layer each, so turning a preview knob redraws only what changed
_BATTLE = {}              # the last sheet's battle-view frames, for add_battle_depth


def kinds():
    return [k for k, a in AN.animals().items() if a.status == 'current']


def options():
    have = kinds()
    named = lambda ks: [{'id': k, 'label': AN.animals()[k].name} for k in ks if k in have]
    swaps = [{'key': slot, 'label': LABELS[slot], 'options': [{'id': '', 'label': 'Its own'}, {'id': 'none', 'label': 'None'}] + named(DONORS[slot])}
             for slot in CP.SLOTS if slot != 'head']
    swaps += [{'key': key, 'label': EXTRA_LABELS[key], 'options': [{'id': '', 'label': 'No extras'}] + named(DONORS[slot])}
              for key, slot in EXTRA.items()]
    with open(FEATURED, encoding='utf-8') as f:
        featured = [m for m in json.load(f)
                    if all(a in have for a in [m['chimera']['body'], m['chimera']['head'], *m['chimera']['parts'].values()] if a != 'none')]
    return {'featured': featured, 'bodies': named(have), 'heads': named(have) + [{'id': 'none', 'label': 'None'}], 'parts': swaps,
            'note': 'Any part on any body. Head size 1 matches the head it replaces. Each beast lending a part keeps its own look and materials.'}


def _cfg(m):
    c = m.get('chimera') or {}
    ok = kinds()
    body = c.get('body') if c.get('body') in ok else 'tortoise'
    head = c.get('head') if c.get('head') in ok or c.get('head') == 'none' else 'mantis'
    return body, head, float(c.get('head_size') or 1.0)


def _swaps(m):
    """{slot: donor kind or 'none'} for every part that is not the body's own."""
    body, head, _ = _cfg(m)
    parts = (m.get('chimera') or {}).get('parts') or {}
    out = {s: parts[s] for s in CP.SLOTS[1:] if parts.get(s) == 'none' or (parts.get(s) in DONORS[s] and parts.get(s) in kinds() and parts.get(s) != body)}
    if head != body:
        out['head'] = head
    return out


def _extras(m):
    """{extra slot: donor kind} for the pairs added on top of the body's own."""
    parts = (m.get('chimera') or {}).get('parts') or {}
    return {k: parts[k] for k, slot in EXTRA.items() if parts.get(k) in DONORS[slot] and parts.get(k) in kinds()}


def _head_offset(m):
    """(sideways, up, forward) nudge of the head, in the body's world units."""
    off = (m.get('chimera') or {}).get('head_offset') or (0, 0, 0)
    return np.clip(np.array(off, float), -50, 50)


def _size(m, name):
    """How big a part is against the one it replaces: 1 matches it."""
    c = m.get('chimera') or {}
    size = c.get('head_size') if name == 'head' else (c.get('part_sizes') or {}).get(name)
    return float(np.clip(float(size or 1.0), .25, 4.0))


def _extra_place(info, key, a):
    """An extra limb sits clear of the pair already there: below it on an upright body, between the
    front and hind legs (or behind the arms) on a level one."""
    slot, s = key.split(':')
    sign = 1.0 if s == 'L' else -1.0
    centre, lo, hi = _torso(info)
    b = _bulk(info)
    upright = hi[1] - lo[1] > hi[2] - lo[2]
    a = np.array(a, float) + (sign * b * (.2 if slot == 'arms' else .3), 0, 0)
    if slot == 'legs':
        a[2] = a[2] - b * .45 if upright else (a[2] + centre[2]) / 2 + b * .15
    elif upright:
        a[1] -= b * .4
    else:
        a[2] -= b * .5
    return a


def _spec(m, animal):
    spec = (m.get('specs') or {}).get(animal) or {}
    if not spec:
        o = AN.animals()[animal].options()
        spec = dict(o.get('defaults') or {})
    return spec


def game_base(m):
    return AN.animals()[_cfg(m)[0]].game_base


# ---------------------------------------------------------------- one layer: (rgba, depth px, pivot, parts)

def _job(anim='idle', i=0, facing='left', pitch=None, keep=None, drop=None, zoom=1.0, pivot=None):
    return {'anim': anim, 'i': i, 'facing': facing, 'pitch': pitch, 'keep': None if keep is None else sorted(keep),
            'drop': None if drop is None else sorted(drop), 'zoom': round(float(zoom), 4),
            'pivot': None if pivot is None else [int(pivot[0]), int(pivot[1])]}


def _key(kind, spec, job):
    return json.dumps([kind, spec, job], sort_keys=True)


def _render_one(kind, spec, job):
    a = AN.animals()[kind]
    facing, anim, i, pitch, keep, drop, zoom = (job[k] for k in ('facing', 'anim', 'i', 'pitch', 'keep', 'drop', 'zoom'))
    pivot = tuple(job['pivot']) if job['pivot'] else None
    if kind == 'tortoise':
        return _tortoise(a, spec, facing, anim, i, pitch, keep, drop, zoom, pivot)
    if kind == 'mantis':
        return _mantis(a, spec, facing, anim, i, pitch, keep, drop, zoom, pivot)
    return a.layer(spec, keep, drop, facing, anim, i, pitch, zoom, pivot)


def _tortoise(a, spec, facing, anim, i, pitch, keep, drop, zoom, pivot):
    model = a.model(spec)
    if anim == 'move':
        model = a.W.model_at(model, i / 8, a.W.fit_gait(model['spec']))
    info, prims = {}, []
    for p, owner in zip(model['prims'], model['owner']):
        slot = CP.tortoise_slot(owner)
        pts, radii = CP.marcher_prim(p)
        key = CP.side(slot, np.mean([q[0] for q in pts]))
        CP.add(info, key, pts, radii)
        if not CP.wanted(key, keep, drop):          # out of sight far below, so indices still match
            p = dict(p)
            for k in ('a',) + (() if p.get('kind') == 0 else ('b',)):
                p[k] = np.asarray(p[k], float) + (0.0, -5000.0, 0.0)
        prims.append(p)
    shell = [p for k, v in info.items() if k == 'torso:' for p in v['pts']]
    if shell:                                       # the dome is not a primitive: stand it over the trunk
        c = np.mean(shell, 0)
        CP.add(info, 'shell:', [c + (0, 12, 0), c + (26, 4, 0), c - (26, -4, 0), c + (0, 4, 30), c - (0, -4, 30)], [6] * 5)
    m = AN.room(facing)
    piv = tuple(v + m for v in (pivot or a.pivot))
    kw = {} if pitch is None else {'pitch': pitch}
    if m:
        kw['size'] = (a.cell[0] + 2 * m, a.cell[1] + 2 * m)
    r = a.P.render(dict(model, prims=prims), AN.view_yaw(a.yaw, facing), pivot=piv, scale=1.4 * zoom, shell=CP.wanted('shell:', keep, drop), **kw)
    cap = r['cap']
    d = np.where(np.isfinite(cap['depth']) & (r['alpha'] > 0), (cap['depth'] - 400.0) * cap['cam'].scale, np.inf)
    info['_cam'] = (AN.view_yaw(a.yaw, facing), 24 if pitch is None else pitch, 1.4)
    return r['rgba'], d, piv, info


def _mantis(a, spec, facing, anim, i, pitch, keep, drop, zoom, pivot):
    """The Mantis's effects hang off its whole skeleton, so every part is still built: layers that are
    not wanted are removed the engine's own way, and single unwanted primitives are moved out of sight."""
    import mantis.engine as ME
    import mantis.anatomy as MA
    import mantis.effects as MF
    import mantis_material_gallery as MG
    info, hidden, built = {}, {}, []

    def note(*args, **kw):
        parts = build(*args, **kw)
        found = {}
        kept = CP.mantis_filter(parts, keep, drop, found)
        if not info:
            info.update(found)
        built.append(parts)                             # keeps the ids below alive
        for name, prims in parts.items():
            want = {id(p) for p in kept.get(name, ())}
            hidden.update({id(p): p for p in prims if id(p) not in want})
        return parts

    def capture_wanted(prims, yaw, rest, *args, **kw):
        def away(ps):
            if ps is None:
                return None
            out = []
            for p, q in zip(ps, prims):
                if id(q) in hidden:
                    args_ = list(p.args)
                    for n in range(1 if p.kind == 'ellipsoid' else 2):
                        args_[n] = np.asarray(args_[n], float) + (0.0, -5000.0, 0.0)
                    p = copy.copy(p)
                    p.args = tuple(args_)
                out.append(p)
            return out
        return capture(away(prims), yaw, away(rest), *args, **kw)

    gone = [name for name, key in (('arm_left', 'arms:L'), ('arm_right', 'arms:R'), ('head', 'head:'), ('eyes', 'head:'),
                                   ('mandibles', 'head:'), ('antennae', 'head:')) if not CP.wanted(key, keep, drop)]
    s = dict(spec, remove=gone)
    if keep is not None:                                # a lent part goes without the donor's trimmings
        s.update(overlays=[], body_accessory='')
        if not any(k.startswith('arms') for k in keep):
            s['scythe_accessory'] = ''
    build, capture, solids = MA.build, ME.capture, MF.solids
    saved = ME.SCALE, MG.SCALE, ME.PITCH
    m = AN.room(facing)
    sized = [(o, o.W, o.H) for o in (ME, MG, a.G)]
    for o, w, h in sized:
        o.W, o.H = w + 2 * m, h + 2 * m
    pivot = tuple(v + m for v in (pivot or a.pivot))
    ME.SCALE = MG.SCALE = saved[0] * zoom
    if pitch is not None:
        ME.PITCH = pitch
    MA.build, ME.capture = note, capture_wanted
    if keep is not None:
        MF.solids = lambda *args, **kw: []
    try:
        f = a.frame(s, facing, anim, i, pivot=pivot)
        d = np.where((f.alpha > 0) & np.isfinite(f.depth), (f.depth - 400.0) * ME.SCALE, np.inf)
        info['_cam'] = (AN.view_yaw(a.yaw, facing), 24 if pitch is None else pitch, saved[0])
        return a.G.rgba(f), d, pivot, info
    finally:
        MA.build, ME.capture, MF.solids = build, capture, solids
        ME.SCALE, MG.SCALE, ME.PITCH = saved
        for o, w, h in sized:
            o.W, o.H = w, h


def _pool_job(args):
    return _render_one(*args)


def _render_all(wanted, progress=None, together=False):
    """wanted: [(kind, spec, job)]. Fills the cache, across all cores when there is a lot to do.
    together: these are a few views being waited for, so they go to the processes already running."""
    todo = {}
    for kind, spec, job in wanted:
        k = _key(kind, spec, job)
        if k not in _CACHE:
            todo[k] = (kind, spec, job)
    done = [len(wanted) - len(todo)]

    def put(k, result):
        _CACHE[k] = result
        done[0] += 1
        if progress:
            progress(min(1.0, done[0] / max(1, len(wanted))))

    # The serpent lives in its own process: hand it all its frames at once.
    serpent = [(k, v) for k, v in todo.items() if v[0] == 'serpent']
    if serpent:
        for spec_key in sorted({json.dumps(v[1], sort_keys=True) for _, v in serpent}):
            group = [(k, v) for k, v in serpent if json.dumps(v[1], sort_keys=True) == spec_key]
            results = AN.animals()['serpent'].layers(group[0][1][1], [v[2] for _, v in group])
            for (k, _), r in zip(group, results):
                put(k, r)
    rest = [(k, v) for k, v in todo.items() if v[0] != 'serpent']
    if len(rest) > 12 and AN.workers() > 1 and not together:        # a whole sprite sheet: every core, then let them go
        from concurrent.futures import ProcessPoolExecutor, as_completed
        import multiprocessing as mp
        with ProcessPoolExecutor(max_workers=AN.workers(), mp_context=mp.get_context('spawn'), initializer=_init_worker) as pool:
            futs = {pool.submit(_pool_job, v): k for k, v in rest}
            for f in as_completed(futs):
                put(futs[f], f.result())
    else:                                          # a view or two: the processes already running, if a card helps
        for n, result in FP.run(_pool_job, [v for _, v in rest], FP.helps()):
            put(rest[n][0], result)


def _init_worker():
    AN._quiet_worker()
    AN.animals()


def _layer(kind, spec, job):
    _render_all([(kind, spec, job)])
    return _CACHE[_key(kind, spec, job)]


# ---------------------------------------------------------------- where a part sits

def _cloud(info, key):
    part = info.get(key)
    if not part or not part['pts']:
        return None
    return np.array(part['pts']), np.array(part['r'])


def _torso(info):
    pts, r = _cloud(info, 'torso:') or (np.zeros((1, 3)), np.ones(1) * 10)
    lo, hi = (pts - r[:, None]).min(0), (pts + r[:, None]).max(0)
    return (pts * r[:, None]).sum(0) / r.sum(), lo, hi


def _spread(pts, r, c):
    return float(np.sqrt(np.median(((pts - c) ** 2).sum(1)) + np.mean(r ** 2)))


def _anchor(info, key):
    """(joint, size, height of the joint if the part stands on the ground) of a part, or None."""
    part = _cloud(info, key)
    if part is None:
        return None
    pts, r = part
    slot = key.split(':')[0]
    centre = _torso(info)[0]
    if slot in ('head', 'shell'):
        c = (pts * r[:, None]).sum(0) / r.sum()
        return c, _spread(pts, r, c), None
    near = ((pts - centre) ** 2).sum(1)
    joint = pts[near <= np.quantile(near, .08)].mean(0)
    size = float(np.sqrt(((pts - joint) ** 2).sum(1)).max() + np.median(r))
    grounded = (pts[:, 1] - r).min() < 4.0 and joint[1] > 6.0
    return joint, size, float(joint[1]) if grounded and slot in ('arms', 'legs') else None


def _socket(info, key):
    """Where a part would join a body that has none."""
    c, lo, hi = _torso(info)
    slot, s = key.split(':')
    sign = 1.0 if s == 'L' else -1.0
    half = max(hi[0], -lo[0])
    if slot == 'arms':
        return np.array((sign * half * .8, c[1], lo[2] + (hi[2] - lo[2]) * .8))
    if slot == 'legs':
        return np.array((sign * half * .7, c[1], lo[2] + (hi[2] - lo[2]) * .2))
    if slot == 'wings':
        return np.array((sign * half * .7, c[1] + (hi[1] - c[1]) * .6, c[2]))
    if slot == 'tail':
        return np.array((0.0, c[1], lo[2] + 2))
    if slot == 'shell':
        return np.array((0.0, c[1] + (hi[1] - c[1]) * .5, c[2]))
    return np.array((0.0, hi[1], hi[2]))          # a head


def _bulk(info):
    _, lo, hi = _torso(info)
    return float(np.prod(np.maximum(hi - lo, 1.0)) ** (1 / 3))


def _fit(body, donor, key, mult, size_as=None):
    """(joint on the body, joint on the donor, size factor), in each one's own world units.
    size_as: a factor already chosen at rest, so a part does not swell as its pose changes."""
    lent = _anchor(donor, key)
    if lent is None:
        return None
    q, size, height = lent
    own = _anchor(body, key)
    if own is None:
        a, k = _socket(body, key), _bulk(body) / _bulk(donor)
        if key.startswith('legs') and height and a[1] > 4:
            k = min(a[1] / height, k * 1.6)        # reach for the floor, within reason
    else:
        a, own_size, own_height = own
        k = own_size / size
        if height and own_height:
            # Feet on the floor, but never a doll's legs under a great body: a lent limb that has to
            # be longer than the one it replaces joins higher up instead of sinking into the ground.
            k = max(own_height / height, .7 * _bulk(body) / _bulk(donor))
            a = np.array((a[0], max(a[1], k * height), a[2]))
    k = float(np.clip(k * mult, .25, 4.0))
    if own is not None and own[2] and height:           # resized or not, the feet stay on the floor
        a = np.array((a[0], max(own[0][1], k * height), a[2]))
    if size_as is not None:
        if own is not None and own[2] and height:
            a = np.array((a[0], max(own[0][1], size_as * height), a[2]))
        k = size_as
    return a, q, k


def _axes(cam):
    """The engines' orthographic camera: right, up and forward for a yaw and pitch in degrees."""
    yaw, pitch = np.radians(cam[0]), np.radians(cam[1])
    import sdf3d
    c = sdf3d.Camera(8, 8, (4, 4), yaw=cam[0], pitch=cam[1], scale=1.0, ss=1)
    return np.asarray(c.right), np.asarray(c.up), np.asarray(c.fwd)


def _project(cam, scale, p):
    r, u, f = _axes(cam)
    return np.array((p @ r, -(p @ u))) * scale, float(p @ f) * scale


def _lent_job(donor_info, key, fit, body_cam, job_args):
    """The render of one borrowed part: scaled, with the pivot set so the part lands mid-canvas."""
    cam = donor_info['_cam']
    zoom = body_cam[2] * fit[2] / cam[2]
    pts, r = _cloud(donor_info, key)
    at, _ = _project(cam, cam[2] * zoom, ((pts - r[:, None]).min(0) + (pts + r[:, None]).max(0)) / 2)
    return _job(zoom=zoom, pivot=np.round(job_args.pop('middle') - at), **job_args)


def _donor_anim(slot, kind, anim, i, n):
    """The donor's own animation that goes with the body's, and the frame to use."""
    if slot == 'wings':     # folded wings read as lumps: a lent pair is always the gale's, beating
        count = _anims(kind)['punch'][0]
        return 'punch', 2 if anim == 'idle' else int(i * count // n) % count
    theirs = _anims(kind)
    if anim not in theirs:
        attacks = [a for a in theirs if a not in ('idle', 'move')]
        anim = attacks[0] if attacks and anim != 'idle' else 'idle'
    return anim, int(i * theirs[anim][0] // n) % theirs[anim][0]


def _rel(layer, shift=(0, 0), depth=0.0):
    """A layer as (rgba, depth, top-left corner from the pivot), cut to what is drawn."""
    rgba, d, piv = layer[:3]
    ys, xs = np.nonzero(rgba[..., 3] > 0)
    if not len(xs):
        return None
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    return rgba[y0:y1, x0:x1], d[y0:y1, x0:x1] + depth, (int(round(x0 - piv[0] + shift[0])), int(round(y0 - piv[1] + shift[1])))


def _merge(parts):
    """Nearest surface wins. parts: [(rgba, depth, top-left)] -> the same for the whole."""
    parts = [p for p in parts if p is not None]
    x0 = min(p[2][0] for p in parts)
    y0 = min(p[2][1] for p in parts)
    w = max(p[2][0] + p[0].shape[1] for p in parts) - x0
    h = max(p[2][1] + p[0].shape[0] for p in parts) - y0
    out = np.zeros((h, w, 4), np.uint8)
    dep = np.full((h, w), np.inf)
    for rgba, d, (x, y) in parts:
        win = (slice(y - y0, y - y0 + rgba.shape[0]), slice(x - x0, x - x0 + rgba.shape[1]))
        take = (rgba[..., 3] > 0) & ((d < dep[win]) | (out[win][..., 3] == 0))
        out[win][take] = rgba[take]
        dep[win][take] = d[take]
    return out, dep, (x0, y0)


def _frames(m, views, progress=None, together=False):
    """views: [(anim, i, facing, pitch)] -> the grafted frame for each, as (rgba, depth, top-left)."""
    body = _cfg(m)[0]
    swaps = _swaps(m)
    bspec = _spec(m, body)
    anims = _anims(body)
    drop = [slot + ':*' for slot in swaps]
    body_jobs = {v: (body, bspec, _job(v[0], v[1], v[2], v[3], drop=drop)) for v in views}
    extras = _extras(m)
    nudge = _head_offset(m)
    lenders = {(slot, kind): _spec(m, kind) for slot, kind in [*swaps.items(), *extras.items()] if kind != 'none'}
    for slot, kind in list(lenders):
        if slot == 'tail' and kind == 'ape' and lenders[(slot, kind)].get('tail') in (None, '', 'none'):
            lenders[(slot, kind)] = dict(lenders[(slot, kind)], tail='curled')      # it can only lend what it has
    # First the body and each lender whole-part, to learn where everything is.
    probes = {}
    for v in views:
        anim, i, facing, pitch = v
        for (name, kind), spec in lenders.items():
            slot = EXTRA.get(name, name)
            danim, di = ('idle', 0) if slot == 'head' else _donor_anim(slot, kind, anim, i, anims[anim][0])
            probes[(v, name)] = (kind, spec, _job(danim, di, facing, pitch, keep=[slot + ':*']))
    # Sizes are chosen once per facing, from both beasts at rest.
    rest = {}
    for _, _, facing, pitch in views:
        if lenders:                             # only borrowed parts are sized against the body at rest
            rest[('body', facing, pitch)] = (body, bspec, _job('idle', 0, facing, pitch, drop=drop))
        for (name, kind), spec in lenders.items():
            slot = EXTRA.get(name, name)
            anim, i = _donor_anim(slot, kind, 'idle', 0, 1)
            rest[(name, facing, pitch)] = (kind, spec, _job(anim, i, facing, pitch, keep=[slot + ':*']))
    _render_all(list(body_jobs.values()) + list(probes.values()) + list(rest.values()), together=together)
    at_rest = lambda slot, v: _CACHE[_key(*rest[(slot, v[2], v[3])])][3]
    body_info = lambda v: _CACHE[_key(*body_jobs[v])][3]
    # Then each borrowed part, one side at a time, at its size on this body.
    lent = {}
    for v in views:
        info = body_info(v)
        for (name, kind), spec in lenders.items():
            slot = EXTRA.get(name, name)
            probe = probes[(v, name)]
            rgba, _, _, donor = _CACHE[_key(*probe)]
            for s in (('L', 'R') if slot in ('arms', 'legs', 'wings') else ('',)):
                key = slot + ':' + s
                mult = _size(m, name)
                still = _fit(at_rest('body', v), at_rest(name, v), key, mult)
                fit = _fit(info, donor, key, mult, still[2] if still else None)
                if fit is None:
                    continue
                if name in EXTRA:
                    fit = (_extra_place(at_rest('body', v), key, fit[0]), fit[1], fit[2])
                elif slot == 'head':
                    fit = (fit[0] + nudge, fit[1], fit[2])
                h, w = rgba.shape[:2]
                args = {'anim': probe[2]['anim'], 'i': probe[2]['i'], 'facing': v[2], 'pitch': v[3], 'keep': [key],
                        'middle': np.array((w / 2, h / 2))}
                lent[(v, name, s)] = ((kind, spec, _lent_job(donor, key, fit, info['_cam'], args)), fit)
    _render_all([w for w, _ in lent.values()], progress, together)
    out = []
    for v in views:
        info = body_info(v)
        layers = [_rel(_CACHE[_key(*body_jobs[v])])]
        for (view, _, _), (wanted, (a, q, k)) in lent.items():
            if view != v:
                continue
            layer = _CACHE[_key(*wanted)]
            cam, bcam = layer[3]['_cam'], info['_cam']
            to, to_d = _project(bcam, bcam[2], a)
            at, at_d = _project(cam, cam[2] * wanted[2]['zoom'], q)
            piece = _rel(layer, to - at, to_d - at_d - 1.0)      # -1: a new part sits just proud of the old socket
            layers.append(piece)
        layers = [p for p in layers if p is not None]
        out.append(_merge(layers) if layers else (np.zeros((1, 1, 4), np.uint8), np.full((1, 1), np.inf), (0, 0)))
    if len(_CACHE) > 900:
        _CACHE.clear()
    return out


def _place(frame, size, pivot):
    """A grafted frame set on a cell of its own, feet on the pivot."""
    rgba, d, (x, y) = frame
    w, h = size
    out, dep = np.zeros((h, w, 4), np.uint8), np.full((h, w), np.inf)
    x, y = x + pivot[0], y + pivot[1]
    sx, sy = max(0, -x), max(0, -y)
    cw, ch = min(rgba.shape[1] - sx, w - x - sx), min(rgba.shape[0] - sy, h - y - sy)
    if cw > 0 and ch > 0:
        out[y + sy:y + sy + ch, x + sx:x + sx + cw] = rgba[sy:sy + ch, sx:sx + cw]
        dep[y + sy:y + sy + ch, x + sx:x + sx + cw] = d[sy:sy + ch, sx:sx + cw]
    return out, dep


def render(m, facing='left'):
    return _standing(m, _frames(m, [('idle', 0, facing, None)])[0])


def render_views(m, facings):
    """render() for several facings, with all their parts drawn side by side rather than one view's
    after another's. Same pictures."""
    frames = _frames(m, [('idle', 0, f, None) for f in facings], together=True)
    return [_standing(m, frame) for frame in frames]


def _standing(m, frame):
    body = AN.animals()[_cfg(m)[0]]
    rgba, _, (x, y) = frame
    # the body's own cell, grown to hold whatever sticks out (lent wings, long legs)
    half = max(body.cell[0] // 2 + PREVIEW_PAD, -x + 2, x + rgba.shape[1] + 2)
    up = max(body.pivot[1] + PREVIEW_PAD, -y + 2)
    down = max(body.cell[1] - body.pivot[1], y + rgba.shape[0] + 2)
    return _place(frame, (2 * half, up + down), (half, up))[0]


def _anims(kind):
    """The body's own animations: {name: (frame count, fps)}."""
    if kind == 'tortoise':
        return {'idle': (1, 1), 'move': (8, 8 / 2.24)}
    if kind == 'mantis':
        return {'idle': (6, 5), 'move': (6, 10), 'scythe': (6, 10), 'praying': (6, 10)}
    a = AN.animals()[kind]
    if kind == 'serpent':
        return dict(a.anims)
    return {name: (len(v[1]), v[2]) for name, v in a.anims.items()}


def sheet(m, progress=None):
    """({'anims', 'fps'}, cell, pivot), and the battle-view frames kept for add_battle_depth."""
    from add_battle_depth import PITCH
    anims = _anims(_cfg(m)[0])
    views = [(a, i, fc, None) for a, (n, _) in anims.items() for fc in AN.FACINGS for i in range(n)]
    views += [(a, i, 'battle', PITCH) for a, (n, _) in anims.items() for i in range(n)]
    frames = _frames(m, views, progress)
    x0 = min(f[2][0] for f in frames) - 2
    y0 = min(f[2][1] for f in frames) - 2
    size = (max(f[2][0] + f[0].shape[1] for f in frames) + 2 - x0, max(f[2][1] + f[0].shape[0] for f in frames) + 2 - y0)
    pivot = (-x0, -y0)
    done = {v: _place(f, size, pivot) for v, f in zip(views, frames)}
    out = {a: {fc: [done[(a, i, fc, None)][0] for i in range(n)] for fc in AN.FACINGS} for a, (n, _) in anims.items()}
    _BATTLE.clear()
    _BATTLE[json.dumps([m.get('chimera'), m.get('specs')], sort_keys=True)] = (
        {a: ([done[(a, i, 'battle', PITCH)] for i in range(n)], fps) for a, (n, fps) in anims.items()}, size, pivot)
    return {'anims': out, 'fps': {a: fps for a, (_, fps) in anims.items()}}, size, pivot


def battle_frames(m):
    key = json.dumps([m.get('chimera'), m.get('specs')], sort_keys=True)
    if key not in _BATTLE:
        sheet(m)
    return _BATTLE[key]
