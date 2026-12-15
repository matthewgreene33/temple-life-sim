"""Tiny signed-distance-field renderer that turns 3D primitive models into
layered, grey-index pixel art with normal maps.

Why 3D: every part (robe, hair, sword...) is modelled once as a few 3D shapes
on a shared skeleton. Rendering it from 4 camera yaws gives the 4 facings, and
posing the skeleton gives every animation frame, so parts always line up on
every frame of every body (the "draw parts that line up perfectly" rule from
the Dwarf Fortress talk) and the normal maps come for free from the SDF.

Output per layer and frame:
  index  : uint8 HxW, 0 = empty, 1 = outline, 2..6 = shade ramp (dark->light),
           7 = special (spec/highlight), >=8 are "fixed" organics slots
  normal : float HxWx3 camera-space normals (x right, y up, z toward viewer)
  depth  : float HxW
"""
import numpy as np

# ----------------------------------------------------------------- SDF helpers

def _len(v):
    return np.sqrt(np.sum(v * v, axis=-1))


def sd_ellipsoid(p, c, r):
    q = (p - c) / r
    k0 = _len(q)
    k1 = _len(q / r)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def sd_sphere(p, c, r):
    return _len(p - c) - r


def sd_round_cone(p, a, b, r1, r2):
    """Capsule whose radius goes from r1 at a to r2 at b (iq's round cone)."""
    a = np.asarray(a, float); b = np.asarray(b, float)
    ba = b - a
    l2 = float(ba @ ba)
    if l2 < 1e-9:
        return sd_sphere(p, a, max(r1, r2))
    rr = r1 - r2
    a2 = l2 - rr * rr
    il2 = 1.0 / l2
    pa = p - a
    y = pa @ ba
    z = y - l2
    xv = pa * l2 - np.outer(y, ba)
    x2 = np.sum(xv * xv, axis=-1)
    y2 = y * y * l2
    z2 = z * z * l2
    k = np.sign(rr) * rr * rr * x2
    d1 = np.sqrt(x2 + z2) * il2 - r2
    d2 = np.sqrt(x2 + y2) * il2 - r1
    d3 = (np.sqrt(x2 * a2 * il2) + y * rr) * il2 - r1
    c1 = np.sign(z) * a2 * z2 > k
    c2 = np.sign(y) * a2 * y2 < k
    out = np.where(c1, d1, np.where(c2, d2, d3))
    return out


def sd_capped_cone(p, a, b, ra, rb, rr=0.0):
    """Flat-ended cone frustum from a (radius ra) to b (radius rb), edges
    rounded by rr."""
    a = np.asarray(a, float); b = np.asarray(b, float)
    ra = max(ra - rr, 0.05); rb = max(rb - rr, 0.05)
    ba = b - a
    baba = float(ba @ ba)
    if rr > 0 and baba > 4 * rr * rr:
        u = ba / np.sqrt(baba)
        a = a + u * rr; b = b - u * rr
        ba = b - a; baba = float(ba @ ba)
    rba = rb - ra
    pa = p - a
    papa = np.sum(pa * pa, -1)
    paba = (pa @ ba) / baba
    x = np.sqrt(np.maximum(papa - paba * paba * baba, 0))
    cax = np.maximum(0.0, x - np.where(paba < 0.5, ra, rb))
    cay = np.abs(paba - 0.5) - 0.5
    k = rba * rba + baba
    f = np.clip((rba * (x - ra) + paba * baba) / k, 0, 1)
    cbx = x - ra - f * rba
    cby = paba - f
    s = np.where((cbx < 0) & (cay < 0), -1.0, 1.0)
    return s * np.sqrt(np.minimum(cax * cax + cay * cay * baba, cbx * cbx + cby * cby * baba)) - rr


def sd_box(p, c, half, r=0.0):
    q = np.abs(p - c) - (np.asarray(half) - r)
    return _len(np.maximum(q, 0)) + np.minimum(np.max(q, axis=-1), 0) - r


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def rot_x(deg):
    t = np.radians(deg); c, s = np.cos(t), np.sin(t)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(deg):
    t = np.radians(deg); c, s = np.cos(t), np.sin(t)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(deg):
    t = np.radians(deg); c, s = np.cos(t), np.sin(t)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


# ------------------------------------------------------------------ primitives

class Prim:
    """One 3D shape. kind in ellipsoid/sphere/cone/box. `zscale` squashes depth
    (robes are wider than deep). `blend` smooth-unions it into its layer.
    `cut` is an optional list of prims subtracted from this one.
    `shade` is an optional fn(p_model, n_model, light) -> light used to paint
    folds, strands and trims; `fixed` forces a palette slot instead of shading."""

    def __init__(self, kind, layer, *args, blend=0.0, zscale=1.0, cut=None,
                 shade=None, fixed=None, xform=None, center=None):
        self.kind, self.layer, self.args = kind, layer, args
        self.blend, self.zscale, self.cut = blend, zscale, cut or []
        self.shade, self.fixed = shade, fixed
        self.xform = xform      # 3x3 rotation applied around `center`
        self.center = np.zeros(3) if center is None else np.asarray(center, float)

    def sdf(self, p):
        p0 = p
        if self.xform is not None:
            p = (p - self.center) @ self.xform + self.center
        if self.zscale != 1.0:
            p = p * np.array([1.0, 1.0, self.zscale])
        k, a = self.kind, self.args
        if k == 'ellipsoid':
            d = sd_ellipsoid(p, np.asarray(a[0], float), np.asarray(a[1], float))
        elif k == 'sphere':
            d = sd_sphere(p, np.asarray(a[0], float), a[1])
        elif k == 'cone':
            d = sd_round_cone(p, a[0], a[1], a[2], a[3])
        elif k == 'ccone':
            d = sd_capped_cone(p, a[0], a[1], a[2], a[3], a[4])
        elif k == 'box':
            d = sd_box(p, np.asarray(a[0], float), a[1], a[2] if len(a) > 2 else 0.0)
        else:
            raise ValueError(k)
        if self.zscale != 1.0:
            d = d / max(self.zscale, 1.0)
        for c in self.cut:
            d = np.maximum(d, -c.sdf(p0))
        return d


def E(layer, c, r, **kw):
    return Prim('ellipsoid', layer, c, r, **kw)


def S(layer, c, r, **kw):
    return Prim('sphere', layer, c, r, **kw)


def C(layer, a, b, r1, r2=None, **kw):
    return Prim('cone', layer, a, b, r1, r1 if r2 is None else r2, **kw)


def K(layer, a, b, r1, r2=None, rr=0.6, **kw):
    """Flat-ended (capped) cone: hems, cuffs, belts."""
    return Prim('ccone', layer, a, b, r1, r1 if r2 is None else r2, rr, **kw)


def B(layer, c, half, r=0.0, **kw):
    return Prim('box', layer, c, half, r, **kw)


def layer_sdf(prims, p, want_ids=False):
    d = None
    ids = None
    for i, pr in enumerate(prims):
        di = pr.sdf(p)
        if d is None:
            d = di
            ids = np.zeros(len(p), int)
        else:
            nd = smin(d, di, pr.blend) if pr.blend > 0 else np.minimum(d, di)
            if want_ids:
                ids = np.where(di < d, i, ids)
            d = nd
    return (d, ids) if want_ids else d


# ------------------------------------------------------------------- camera

class Camera:
    """Orthographic camera tilted down by `pitch` degrees, looking at a model
    that has been turned by `yaw` (0 = facing viewer, 90 = facing screen right,
    180 = back to viewer, -90 = facing screen left). `scale` = pixels per unit.
    `pivot` = canvas pixel where model origin (0,0,0) lands."""

    def __init__(self, w, h, pivot, yaw=0, pitch=20, scale=1.0, ss=3):
        self.w, self.h, self.pivot, self.scale, self.ss = w, h, pivot, scale, ss
        # camera basis in camera space then rotated into model space
        tp = np.radians(pitch)
        right = np.array([1.0, 0, 0])
        up = np.array([0, np.cos(tp), -np.sin(tp)])
        fwd = np.array([0, -np.sin(tp), -np.cos(tp)])   # view direction
        R = rot_y(-yaw)   # model turned by yaw == camera turned by -yaw
        self.right, self.up, self.fwd = R @ right, R @ up, R @ fwd
        self.cam_basis = np.stack([self.right, self.up, -self.fwd])  # rows

    def rays(self):
        s = self.ss
        offs = (np.arange(s) + 0.5) / s
        ys, xs = np.mgrid[0:self.h, 0:self.w]
        oy, ox = np.meshgrid(offs, offs, indexing='ij')
        px = (xs[..., None, None] + ox).reshape(-1)
        py = (ys[..., None, None] + oy).reshape(-1)
        cx = (px - self.pivot[0]) / self.scale
        cy = (self.pivot[1] - py) / self.scale
        org = (cx[:, None] * self.right + cy[:, None] * self.up
               - self.fwd * 400.0)
        return org, np.broadcast_to(self.fwd, org.shape)

    def to_cam(self, v):
        return v @ self.cam_basis.T


def march(prims, org, dirn, steps=110, tmax=800.0):
    t = np.zeros(len(org))
    alive = np.ones(len(org), bool)
    hit = np.zeros(len(org), bool)
    # jump close to the model: everything lives within ~radius 120 of origin
    t[:] = 400.0 - 140.0
    for _ in range(steps):
        idx = np.nonzero(alive)[0]
        if len(idx) == 0:
            break
        p = org[idx] + dirn[idx] * t[idx, None]
        d = layer_sdf(prims, p)
        h = d < 0.01
        hit[idx[h]] = True
        alive[idx[h]] = False
        t[idx] += np.maximum(d, 0.02) * 0.8
        far = t[idx] > tmax
        alive[idx[far]] = False
    return hit, t


def normals(prims, p, eps=0.25):
    ex = np.array([eps, 0, 0]); ey = np.array([0, eps, 0]); ez = np.array([0, 0, eps])
    n = np.stack([
        layer_sdf(prims, p + ex) - layer_sdf(prims, p - ex),
        layer_sdf(prims, p + ey) - layer_sdf(prims, p - ey),
        layer_sdf(prims, p + ez) - layer_sdf(prims, p - ez)], -1)
    return n / np.maximum(_len(n)[:, None], 1e-6)


LIGHT = np.array([-0.45, 0.75, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

N_SHADES = 5          # index 2..6
OUTLINE = 1
SPECIAL = 7


def render_layers(prims, cam, layer_order, decals=None, thresh=None,
                  outline=True, ramp_bias=None, cut_by=None, derive=None):
    """Render every layer in `layer_order` (back to front). Returns dict
    layer -> (index uint8 HxW, normal HxWx3 float, depth HxW).
    `cut_by` optionally names, per layer, which earlier layers may hide it
    (default: all of them). Use it for optional parts that are alternatives
    to each other (one eye, two eyes, six eyes), so they never cut each other.
    `derive` maps a pattern layer to (base layer, fn): it reuses the base layer's
    surface instead of marching again, keeping the pixels where fn(p, n, light)
    returns >= -0.5 (>= 10 forces a palette slot), so many patterns cost little."""
    org, dirn = cam.rays()
    s2 = cam.ss * cam.ss
    H, W = cam.h, cam.w
    raw = {}
    surf = {}
    for L in layer_order:
        if derive and L in derive:
            base, fn = derive[L]
            if base not in surf:
                continue
            bhit, bt, bhp, bn, bnc, bli = surf[base]
            hit = bhit.copy()
            light = np.zeros(len(org)); nrm = np.zeros((len(org), 3)); fixed = np.full(len(org), -1)
            if hit.any():
                v = fn(bhp, bn, bli.copy())
                drop = v < -0.5
                fxm = (v >= 9.5) & ~drop
                fx = np.full(len(bhp), -1)
                fx[fxm] = np.round(v[fxm] - 10).astype(int)
                li = np.where(drop | fxm, bli, v)
                fixed[hit] = fx
                light[hit] = li
                nrm[hit] = bnc
                hit[np.nonzero(hit)[0][drop]] = False
            raw[L] = (hit.reshape(H, W, s2), bt.reshape(H, W, s2),
                      light.reshape(H, W, s2), nrm.reshape(H, W, s2, 3),
                      fixed.reshape(H, W, s2))
            continue
        prs = [p for p in prims if p.layer == L]
        if not prs:
            continue
        hit, t = march(prs, org, dirn)
        light = np.zeros(len(org)); nrm = np.zeros((len(org), 3)); fixed = np.full(len(org), -1)
        if hit.any():
            hp = org[hit] + dirn[hit] * t[hit, None]
            n = normals(prs, hp)
            _, ids = layer_sdf(prs, hp, want_ids=True)
            nc = cam.to_cam(n)
            lam = nc @ LIGHT
            # wrapped lambert + a little top-down occlusion: clear light and
            # shadow sides like hand-shaded pixel art
            li = np.clip(0.52 + 0.62 * lam, 0, 1)
            li = li - 0.14 * np.maximum(0, -nc[:, 1]) + 0.06 * np.maximum(0, nc[:, 2] - 0.7)
            dropped = np.zeros(len(hp), bool)
            for i, pr in enumerate(prs):
                m = ids == i
                if not m.any():
                    continue
                if pr.shade is not None:
                    v = pr.shade(hp[m], n[m], li[m])
                    # shade fns may return < -0.5 to drop the pixel (pattern layers)
                    drop = v < -0.5
                    if drop.any():
                        dropped[np.nonzero(m)[0][drop]] = True
                        v = np.where(drop, li[m], v)
                    # shade fns may return >= 10 to force palette slot (v - 10)
                    fxm = v >= 9.5
                    if fxm.any():
                        fx = fixed[hit]
                        sub = fx[m]
                        sub[fxm] = np.round(v[fxm] - 10).astype(int)
                        fx[m] = sub
                        fixed[hit] = fx
                        v = np.where(fxm, li[m], v)
                    li[m] = v
                if pr.fixed is not None:
                    fx = fixed[hit]
                    fx[m] = pr.fixed
                    fixed[hit] = fx
            light[hit] = li
            nrm[hit] = nc
            surf[L] = (hit.copy(), t, hp, n, nc, li.copy())
            if dropped.any():
                hit[np.nonzero(hit)[0][dropped]] = False
        raw[L] = (hit.reshape(H, W, s2), t.reshape(H, W, s2),
                  light.reshape(H, W, s2), nrm.reshape(H, W, s2, 3),
                  fixed.reshape(H, W, s2))
    out = {}
    cover_depth = {}
    for L, (hit, t, light, nrm, fixed) in raw.items():
        cnt = hit.sum(-1)
        th = (s2 // 2 + 1) if thresh is None else thresh.get(L, s2 // 2 + 1)
        cov = cnt >= th
        safe = np.maximum(cnt, 1)
        depth = np.where(hit, t, 0).sum(-1) / safe
        depth = np.where(cov, depth, np.inf)
        li = np.where(hit, light, 0).sum(-1) / safe
        n = np.where(hit[..., None], nrm, 0).sum(-2)
        n = n / np.maximum(_len(n)[..., None], 1e-6)
        # fixed slot: majority among hit samples
        fx = np.where(hit, fixed, -1)
        fxv = fx.max(-1)
        nfx = (fx >= 0).sum(-1)
        fixed_px = np.where(nfx * 2 >= np.maximum(cnt, 1), fxv, -1)
        cover_depth[L] = depth
        out[L] = dict(cov=cov, depth=depth, light=li, n=n, fixed=fixed_px)

    result = {}
    order = [L for L in layer_order if L in out]
    for i, L in enumerate(order):
        o = out[L]
        cov = o['cov'].copy()
        full = cov.copy()
        # cut where a lower layer is in front of this one
        hiders = order[:i] if not cut_by or L not in cut_by else [K for K in order[:i] if K in cut_by[L]]
        for K in hiders:
            cov &= ~(out[K]['cov'] & (out[K]['depth'] < o['depth'] - 0.6))
        b = 0.0 if ramp_bias is None else ramp_bias.get(L, 0.0)
        shade = np.clip(np.floor((o['light'] + b) * N_SHADES), 0, N_SHADES - 1).astype(int) + 2
        idx = np.where(cov, shade, 0).astype(np.uint8)
        fx = o['fixed']
        idx = np.where(cov & (fx >= 0), fx, idx).astype(np.uint8)
        if outline and (L not in (decals or {})):
            pad = np.pad(full, 1)
            edge = ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
            # inner creases: big depth jump inside the same layer
            dp = np.pad(np.where(full, o['depth'], 1e9), 1, constant_values=1e9)
            dj = np.zeros_like(full)
            for sl in [(slice(0, -2), slice(1, -1)), (slice(2, None), slice(1, -1)),
                       (slice(1, -1), slice(0, -2)), (slice(1, -1), slice(2, None))]:
                dj |= (dp[sl] - o['depth']) > 3.0
            ol = cov & (edge | dj) & (fx < 0)
            idx = np.where(ol, OUTLINE, idx).astype(np.uint8)
        if derive and L in derive and derive[L][0] in result:
            # a layer painted onto another keeps that layer's outline showing
            idx = np.where(result[derive[L][0]][0] == OUTLINE, 0, idx).astype(np.uint8)
            cov = cov & (idx > 0)
        nn = np.where(cov[..., None], o['n'], 0)
        result[L] = (idx, nn, np.where(cov, o['depth'], np.inf))
    return result


# -------------------------------------------------------------- encode / io

def index_to_grey(idx):
    """Store slot k as grey k*16+8 (16 slots): survives filtering & compression.
    Shader: slot = floor(r * 16)."""
    g = np.where(idx > 0, idx.astype(int) * 16 + 8, 0).astype(np.uint8)
    a = np.where(idx > 0, 255, 0).astype(np.uint8)
    return np.dstack([g, g, g, a])


def normal_to_rgb(n, mask):
    """OpenGL convention (Godot): x right, y up, z toward viewer."""
    rgb = np.clip((n * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8)
    a = np.where(mask, 255, 0).astype(np.uint8)
    flat = np.array([128, 128, 255], np.uint8)
    rgb = np.where(mask[..., None], rgb, flat)
    return np.dstack([rgb, a])
