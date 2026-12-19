"""Chimera mode: one animal's body wearing another animal's head.

Both 3D generators (Great Tortoise and Mantis) march the same orthographic camera
(sdf3d.Camera: 24 degree pitch, 1.4 pixels per unit, the same 240x192 cell and pivot) and keep a
per-pixel depth in world units. So each part is rendered by its own generator, moved in world space
so the donor head's centre sits where the body's own head was, scaled about that point, and the
two are merged by depth, pixel by pixel. That is the same nearest-surface test a single march of
both models would make; it is not a 2D paste.

The new Serpent engine uses a separate SDF rig and canvas. Grafting it in this
builder is not enabled until its cross-engine attachment adapter is approved.
"""
import copy, contextlib
import numpy as np
import animals as AN

GRAFTABLE = ('tortoise', 'mantis')
HEAD_OWNERS = {'tortoise': ('head', 'eyes', 'jaw', 'beak'), 'mantis': ('head', 'eyes', 'mandibles', 'antennae')}
FAR = np.array([0., -5000., 0.])


def options():
    names = {k: AN.animals()[k].name for k in GRAFTABLE if k in AN.animals()}
    return {'bodies': [{'id': k, 'label': v} for k, v in names.items()],
            'heads': [{'id': k, 'label': v} for k, v in names.items()],
            'note': 'Body and head each keep their own parts and materials. Serpent grafts are not enabled yet (independent rig integration pending).'}


def _cfg(m):
    c = m.get('chimera') or {}
    body = c.get('body') if c.get('body') in GRAFTABLE else 'tortoise'
    head = c.get('head') if c.get('head') in GRAFTABLE else 'mantis'
    return body, head, float(c.get('head_size') or (2.2 if head == 'mantis' and body == 'tortoise' else 0.6 if head == 'tortoise' and body == 'mantis' else 1.0))


def _spec(m, animal):
    return (m.get('specs') or {}).get(animal, {})


def game_base(m):
    return _cfg(m)[0]


def cell(m):
    return AN.animals()[_cfg(m)[0]].cell


def pivot(m):
    return AN.animals()[_cfg(m)[0]].pivot


# ---------------------------------------------------------------- camera maths (sdf3d.Camera)

def _basis(yaw):
    import sdf3d as S
    cam = S.Camera(240, 192, (120, 138), yaw=yaw, pitch=24, scale=1.4, ss=1)
    return cam.right, cam.up, cam.fwd


def _place(yaw, anchor, donor_point, k, scale=1.4, piv=(120, 138)):
    """Pivot for the donor render, and the depth map transform, so donor_point lands on anchor at size k."""
    r, u, f = _basis(yaw)
    a, q = np.asarray(anchor, float), np.asarray(donor_point, float)
    px = piv[0] + scale * (a @ r) - k * scale * (q @ r)
    py = piv[1] - scale * (a @ u) + k * scale * (q @ u)
    da, dq = a @ f, q @ f
    return (px, py), (lambda d: 400 + da + k * (d - 400 - dq))


@contextlib.contextmanager
def _mantis_scale(scale):
    import mantis.engine as ME
    import mantis_material_gallery as MG
    old = (ME.SCALE, MG.SCALE)
    ME.SCALE = MG.SCALE = scale
    try:
        yield
    finally:
        ME.SCALE, MG.SCALE = old


# ---------------------------------------------------------------- the parts

def _tortoise_part(model, keep_head):
    """The tortoise with its head moved far out of frame (body), or everything but its head (head)."""
    T = AN.animals()['tortoise']
    out = dict(model)
    out['prims'] = copy.deepcopy(model['prims'])
    heads = HEAD_OWNERS['tortoise']
    for p, o in zip(out['prims'], model['owner']):
        if (o in heads) != keep_head:
            for key in ('a', 'b', 'o'):
                if key in p:
                    p[key] = np.asarray(p[key], float) + FAR
    return out


def _tortoise_render(model, yaw, piv=(120, 138), scale=1.4, shell=True):
    T = AN.animals()['tortoise']
    p = T.P.render(model, yaw, pivot=piv, scale=scale, shell=shell)
    return p['rgba'], np.where(p['alpha'] > 0, p['cap']['depth'], np.inf)


def _mantis_render(spec, facing, anim, frame, remove, piv=None, scale=1.4):
    M = AN.animals()['mantis']
    s = dict(spec)
    s['remove'] = list(remove)
    with _mantis_scale(scale):
        f = M.frame(s, facing, anim, frame, pivot=piv)
    return M.G.rgba(f), np.where(f.alpha > 0, f.depth, np.inf)


def _merge(base, donor):
    (ra, da), (rb, db) = base, donor
    take = (db < da) & (rb[..., 3] > 0)
    out = ra.copy()
    out[take] = rb[take]
    return out


# ---------------------------------------------------------------- one frame

def frame(m, facing='left', anim='idle', i=0, tortoise_model=None):
    import animals as A
    body, head, k = _cfg(m)
    yaw = A.Tortoise.yaw[facing]
    T = A.animals()['tortoise']
    M = A.animals()['mantis']
    if body == head:
        return T.render(_spec(m, 'tortoise'), facing, tortoise_model) if body == 'tortoise' else M.G.rgba(M.frame(_spec(m, 'mantis'), facing, anim, i))
    if body == 'tortoise':
        model = tortoise_model or T.model(_spec(m, 'tortoise'))
        base = _tortoise_render(_tortoise_part(model, False), yaw)
        anchor = np.asarray(model['frames']['head'].c, float)
        q = np.asarray(M.A._frames('idle', 0)[0], float)
        piv, depth_of = _place(yaw, anchor, q, k)
        rgba, d = _mantis_render(_spec(m, 'mantis'), facing, 'idle', 0, ('body', 'arm'), piv=piv, scale=1.4 * k)
        return _merge(base, (rgba, depth_of(d)))
    # Mantis body, tortoise head.
    mspec = _spec(m, 'mantis')
    base = _mantis_render(mspec, facing, anim, i, HEAD_OWNERS['mantis'][1:] + ('head',))
    anchor = np.asarray(M.A._frames(anim, i)[0], float)
    model = tortoise_model or T.model(_spec(m, 'tortoise'))
    q = np.asarray(model['frames']['head'].c, float)
    piv, depth_of = _place(yaw, anchor, q, k)
    rgba, d = _tortoise_render(_tortoise_part(model, True), yaw, piv=piv, scale=1.4 * k, shell=False)
    return _merge(base, (rgba, depth_of(d)))


def render(m, facing='left'):
    return frame(m, facing)


def sheet(m, progress=None):
    import animals as A
    body, head, k = _cfg(m)
    out = {}
    if body == 'tortoise':
        T = A.animals()['tortoise']
        rest = T.model(_spec(m, 'tortoise'))
        factor = T.W.fit_gait(rest['spec'])
        out = {'idle': {}, 'move': {}}
        total, done = 36, 0
        for fc in A.FACINGS:
            out['idle'][fc] = [frame(m, fc, tortoise_model=rest)]
            out['move'][fc] = []
            for i in range(8):
                out['move'][fc].append(frame(m, fc, tortoise_model=T.W.model_at(rest, i / 8, factor)))
                done += 1
                if progress:
                    progress(done / total)
        return {'anims': out, 'fps': {'idle': 1, 'move': 8 / 2.24}}
    T = A.animals()['tortoise']
    model = T.model(_spec(m, 'tortoise'))
    anims = ('idle', 'move', 'scythe', 'praying')
    total, done = 96, 0
    for an in anims:
        out[an] = {}
        for fc in A.FACINGS:
            out[an][fc] = []
            for i in range(6):
                out[an][fc].append(frame(m, fc, an, i, tortoise_model=model))
                done += 1
                if progress:
                    progress(done / total)
    return {'anims': out, 'fps': {'idle': 5, 'move': 10, 'scythe': 10, 'praying': 10}}

