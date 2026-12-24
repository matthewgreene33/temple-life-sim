"""Chimera mode: any Great Beast's body wearing any other's head, plus a few borrowed limbs.

Every engine renders in the same orthographic camera angle and reports a depth for each pixel, so a
chimera is made from three renders per frame: the body without its head, the body's own head alone
(only to find where it was and how big), and the donor's head alone, drawn by its own engine at the
size of the head it replaces. The donor head is set where the old one sat and merged pixel by pixel,
nearest surface winning, so necks, manes and shoulders still pass in front of it correctly.
"""
import json, math, os, sys
import numpy as np
import animals as AN

PREVIEW_PAD = 48          # room round the body's own cell for a bigger head in the preview
EXTRAS = {
    'ape': [{'key': 'graft_arms', 'label': 'Arms', 'options': [{'id': '', 'label': 'Its own'}, {'id': 'scythe', 'label': 'Mantis scythes'}]},
            {'key': 'graft_legs', 'label': 'Legs', 'options': [{'id': '', 'label': 'Its own'}] + [
                {'id': k, 'label': 'Tortoise, %s' % k} for k in ('elephantine', 'balanced', 'crocodile', 'clawed', 'stilt')]}],
    'serpent': [{'key': 'arms', 'label': 'Arms', 'options': [{'id': '', 'label': 'None'}, {'id': 'mantis_scythes', 'label': 'Mantis scythes'}]}],
}
_CACHE = {}               # one rendered layer each, so turning a preview knob redraws only what changed
_BATTLE = {}              # the last sheet's battle-view frames, for add_battle_depth


def kinds():
    return [k for k, a in AN.animals().items() if a.status == 'current']


def options():
    names = [{'id': k, 'label': AN.animals()[k].name} for k in kinds()]
    return {'bodies': names, 'heads': names, 'extras': EXTRAS,
            'note': 'Any head on any body. Head size 1 matches the head it replaces. Body and head each keep their own parts and materials.'}


def _cfg(m):
    c = m.get('chimera') or {}
    ok = kinds()
    body = c.get('body') if c.get('body') in ok else 'tortoise'
    head = c.get('head') if c.get('head') in ok else 'mantis'
    return body, head, float(c.get('head_size') or 1.0)


def _spec(m, animal):
    spec = (m.get('specs') or {}).get(animal) or {}
    if not spec:
        o = AN.animals()[animal].options()
        spec = dict(o.get('defaults') or {})
    return spec


def game_base(m):
    return AN.animals()[_cfg(m)[0]].game_base


# ---------------------------------------------------------------- one layer: (rgba, depth px, pivot)

def _job(cut, anim='idle', i=0, facing='left', pitch=None, zoom=1.0, pivot=None):
    return {'cut': cut, 'anim': anim, 'i': i, 'facing': facing, 'pitch': pitch, 'zoom': round(zoom, 4),
            'pivot': None if pivot is None else [int(pivot[0]), int(pivot[1])]}


def _key(kind, spec, job):
    return json.dumps([kind, spec, job], sort_keys=True)


def _render_one(kind, spec, job):
    a = AN.animals()[kind]
    cut, facing, anim, i, pitch, zoom = (job[k] for k in ('cut', 'facing', 'anim', 'i', 'pitch', 'zoom'))
    pivot = tuple(job['pivot']) if job['pivot'] else None
    if kind == 'tortoise':
        model = a.model(spec)
        if anim == 'move':
            model = a.W.model_at(model, i / 8, a.W.fit_gait(model['spec']))
        if cut != 'whole':
            model = _tortoise_cut(model, cut == 'head')
        piv = pivot or a.pivot
        kw = {} if pitch is None else {'pitch': pitch}
        r = a.P.render(model, a.yaw[facing], pivot=piv, scale=1.4 * zoom, shell=cut != 'head', **kw)
        cap = r['cap']
        d = np.where(np.isfinite(cap['depth']) & (r['alpha'] > 0), (cap['depth'] - 400.0) * cap['cam'].scale, np.inf)
        return r['rgba'], d, piv
    if kind == 'mantis':
        import mantis.engine as ME
        import mantis_material_gallery as MG
        head = ('head', 'eyes', 'mandibles', 'antennae')
        s = dict(spec, remove=list(head if cut == 'body' else ('body', 'arm') if cut == 'head' else ()))
        saved = ME.SCALE, MG.SCALE, ME.PITCH
        ME.SCALE = MG.SCALE = saved[0] * zoom
        if pitch is not None:
            ME.PITCH = pitch
        try:
            f = a.frame(s, facing, anim, i, pivot=pivot)
            d = np.where((f.alpha > 0) & np.isfinite(f.depth), (f.depth - 400.0) * ME.SCALE, np.inf)
            return a.G.rgba(f), d, pivot or a.pivot
        finally:
            ME.SCALE, MG.SCALE, ME.PITCH = saved
    return a.layer(spec, cut, facing, anim, i, pitch, zoom, pivot)


HEAD_OWNERS = {'head', 'eyes', 'eyelid', 'jaw', 'beak', 'face_accessory'}


def _tortoise_cut(model, keep_head):
    """Only the head, or everything but it: the unwanted primitives are moved far below the canvas."""
    out = dict(model)
    prims = []
    for p, owner in zip(model['prims'], model['owner']):
        if (owner in HEAD_OWNERS) != keep_head:
            p = dict(p)
            for key in ('a',) + (() if p.get('kind') == 0 else ('b',)):
                p[key] = np.asarray(p[key], float) + (0.0, -5000.0, 0.0)
        prims.append(p)
    out['prims'] = prims
    return out


def _pool_job(args):
    return _render_one(*args)


def _render_all(wanted, progress=None):
    """wanted: [(kind, spec, job)]. Fills the cache, across all cores when there is a lot to do."""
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
    if len(rest) > 12 and AN.workers() > 1:
        from concurrent.futures import ProcessPoolExecutor, as_completed
        import multiprocessing as mp
        with ProcessPoolExecutor(max_workers=AN.workers(), mp_context=mp.get_context('spawn'), initializer=_init_worker) as pool:
            futs = {pool.submit(_pool_job, v): k for k, v in rest}
            for f in as_completed(futs):
                put(futs[f], f.result())
    else:
        for k, v in rest:
            put(k, _render_one(*v))


def _init_worker():
    AN._quiet_worker()
    AN.animals()


def _layer(kind, spec, job):
    _render_all([(kind, spec, job)])
    return _CACHE[_key(kind, spec, job)]


def _centre(layer):
    """(x, y) of the drawn pixels from the pivot, their mean depth and how many there are."""
    rgba, d, piv = layer
    ys, xs = np.nonzero(rgba[..., 3] > 0)
    if not len(xs):
        return np.zeros(2), 0.0, 0
    z = d[ys, xs]
    z = z[np.isfinite(z)]
    return np.array((xs.mean() - piv[0], ys.mean() - piv[1])), float(z.mean()) if len(z) else 0.0, len(xs)


# ---------------------------------------------------------------- the graft

def _zoom(m):
    """How much to scale the donor head so it covers about as much as the body's own, times head size."""
    body, head, mult = _cfg(m)
    wanted = [(body, _spec(m, body), _job('head')), (head, _spec(m, head), _job('head'))]
    _render_all(wanted)
    own, donor = (_centre(_CACHE[_key(*w)])[2] for w in wanted)
    fit = math.sqrt(own / donor) if own and donor else 1.0
    return max(0.3, min(4.0, fit * mult))


def _donor_job(m, zoom, facing, pitch):
    """The donor head, scaled, with its pivot moved so the head stays in the middle of its canvas."""
    _, head, _ = _cfg(m)
    spec = _spec(m, head)
    plain = _layer(head, spec, _job('head', facing=facing, pitch=pitch))
    centre = _centre(plain)[0]
    h, w = plain[0].shape[:2]
    pivot = np.round(np.array((w / 2, h / 2)) - zoom * centre)
    return (head, spec, _job('head', facing=facing, pitch=pitch, zoom=zoom, pivot=pivot))


def _rel(layer, shift=(0, 0)):
    """A layer as (rgba, depth, top-left corner from the pivot), cut to what is drawn."""
    rgba, d, piv = layer
    ys, xs = np.nonzero(rgba[..., 3] > 0)
    if not len(xs):
        return None
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    return rgba[y0:y1, x0:x1], d[y0:y1, x0:x1], (int(x0 - piv[0] + shift[0]), int(y0 - piv[1] + shift[1]))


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


def _graft(body_layer, own_head, donor):
    at, depth, n = _centre(own_head)
    at2, depth2, n2 = _centre(donor)
    head = _rel(donor, np.round(at - at2)) if n and n2 else None
    if head is not None:
        head = (head[0], head[1] - depth2 + depth - 1.0, head[2])      # -1: the new face sits just proud of the neck
    return _merge([_rel(body_layer), head])


def _frames(m, views, progress=None):
    """views: [(anim, i, facing, pitch)] -> the grafted frame for each, as (rgba, depth, top-left)."""
    body, head, _ = _cfg(m)
    zoom = _zoom(m)
    bspec = _spec(m, body)
    plain = sorted({(f, p) for _, _, f, p in views}, key=str)
    _render_all([(head, _spec(m, head), _job('head', facing=f, pitch=p)) for f, p in plain])
    donors = {(f, p): _donor_job(m, zoom, f, p) for f, p in plain}
    wanted = list(donors.values())
    for anim, i, f, p in views:
        wanted += [(body, bspec, _job(cut, anim, i, f, p)) for cut in ('body', 'head')]
    _render_all(wanted, progress)
    out = [_graft(_CACHE[_key(body, bspec, _job('body', a, i, f, p))], _CACHE[_key(body, bspec, _job('head', a, i, f, p))],
                  _CACHE[_key(*donors[(f, p)])]) for a, i, f, p in views]
    if len(_CACHE) > 600:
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
    body = AN.animals()[_cfg(m)[0]]
    size = (body.cell[0] + 2 * PREVIEW_PAD, body.cell[1] + PREVIEW_PAD)
    pivot = (body.pivot[0] + PREVIEW_PAD, body.pivot[1] + PREVIEW_PAD)
    return _place(_frames(m, [('idle', 0, facing, None)])[0], size, pivot)[0]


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
