"""Materials you can see, shared by every layered beast body.

These are the serpent's surfaces (what a hide is built from), cracks, painted overlays and
eye cells, lifted out of beast_snake.py so other bodies (the cat first) use the very same
look. A body only has to supply body coordinates: uv(p) -> (X, theta), where X is a point in
world units that rides along with the body (along it, around it, 0 for a 'flat' body sheet,
or the point relative to the skull for a head).

beast_snake.py still carries its own copy of these functions; moving it over to this module
is a later clean-up, checked by rebuilding the serpent and comparing sheets.
"""
import numpy as np

V = lambda *a: np.array(a, float)

def h3(c):
    return np.modf(np.abs(np.sin(c @ V(12.9898, 78.233, 37.719)) * 43758.5453))[0]

def vor(X, cell, flat=False):
    """Cell noise: distance to the nearest and second-nearest seed, and the nearest
    seed's own random value (one per slab, facet or plate)."""
    g = np.floor(X / cell)
    f1 = np.full(len(X), 1e9); f2 = np.full(len(X), 1e9); hid = np.zeros(len(X))
    offs = [(a, b, c) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in ((0,) if flat else (-1, 0, 1))]
    for o in offs:
        cc = g + V(*o)
        seed = (cc + np.stack([h3(cc), h3(cc + 17.3), h3(cc + 41.7) * (0 if flat else 1)], 1)) * cell
        d = np.linalg.norm(X - seed, axis=1)
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        hid = np.where(closer, h3(cc + 3.1), hid)
        f1 = np.where(closer, d, f1)
    return f1, f2, hid

def fine(X, k=1.0):
    return h3(np.floor(X * k))

# Each surface returns (light or forced slot, crack strength 0..1). Light keeps the
# hide's own shading; a value >= 10 forces palette slot (value - 10).
def s_stone(X, flat, n, li):
    f1, f2, hid = vor(X, 4.8, flat)
    e = f2 - f1
    v = li * (0.8 + 0.32 * hid) * np.where(e < 1.4, 0.8 + 0.2 * e / 1.4, 1.0)
    v = np.where(fine(X, 1.1) > 0.95, v * 0.78, v)
    return v, np.clip(1.0 - e / 0.5, 0, 1)

def s_bark(X, flat, n, li):
    u, w = X[:, 0], X[:, 1] + X[:, 2]
    w2 = w + 0.8 * np.sin(u * 0.31) + 0.5 * np.sin(u * 0.83 + w)
    g = np.abs(np.modf(np.abs(w2) / 1.7)[0] - 0.5)
    f1, f2, hid = vor(X, 7.0, flat)
    knot = (f1 < 1.1) & (hid > 0.55)
    v = li * (0.9 + 0.12 * np.sin(w2 * 3.7)) * np.where(knot, 0.8, 1.0)
    return v, np.clip(1.0 - g / 0.13, 0, 1) * np.where(knot, 0.0, 1.0)

def s_metal(X, flat, n, li):
    u = X[:, 0] + X[:, 2] * 0.5
    seam = np.abs(np.modf(np.abs(u) / 5.2)[0] - 0.5)
    v = np.clip((li - 0.5) * 1.45 + 0.52, 0, 0.999)
    v = np.where((li > 0.8) & (fine(X, 0.7) > 0.25), 17.0, v)
    rivet = (seam > 0.4) & (np.abs(np.modf(np.abs(X[:, 1]) / 2.6)[0] - 0.5) < 0.13)
    v = np.where(rivet, 17.0, v)
    return v, np.clip((seam - 0.44) / 0.06, 0, 1)

def s_ice(X, flat, n, li):
    f1, f2, hid = vor(X, 4.4, flat)
    e = f2 - f1
    v = np.clip(li * 0.45 + 0.25 + 0.42 * hid, 0, 0.999)
    v = np.where(e < 0.28, 17.0, v)
    g1, g2, _ = vor(X + 11.0, 8.5, flat)
    return v, np.clip(1.0 - (g2 - g1) / 0.22, 0, 1)

def s_bone(X, flat, n, li):
    u = X[:, 0] + X[:, 2]
    seg = np.abs(np.modf(np.abs(u) / 3.4)[0] - 0.5)
    v = li * (0.93 + 0.1 * np.cos(seg * 6.28)) * np.where(fine(X, 1.6) > 0.9, 0.82, 1.0)
    f1, f2, _ = vor(X + 5.0, 6.0, flat)
    fis = np.clip(1.0 - (f2 - f1) / 0.2, 0, 1) * (h3(np.floor(X / 6.0)) > 0.6)
    return v, np.maximum(np.clip((seg - 0.43) / 0.07, 0, 1), fis)

def s_jade(X, flat, n, li):
    v = np.clip(np.clip(li, 0, 1) ** 0.8, 0, 0.999)
    v = np.where((li > 0.86) & (fine(X, 0.6) > 0.3), 17.0, v)
    a = np.sin(X[:, 0] * 0.27 + 2.2 * np.sin(X[:, 1] * 0.45 + X[:, 2] * 0.3)) + 0.6 * np.sin(X[:, 1] * 0.9 + X[:, 0] * 0.11)
    return v, np.clip(1.0 - np.abs(a) / 0.12, 0, 1)

def s_rot(X, flat, n, li):
    f1, f2, hid = vor(X, 5.0, flat)
    v = li * (0.74 + 0.32 * hid)
    g1, g2, gh = vor(X + 3.3, 4.0, flat)
    sore = (g1 < 1.05) & (gh > 0.62)
    return v, np.where(sore, np.clip(1.0 - g1 / 1.05, 0.5, 1), 0.0)

SURF_FN = dict(stone=s_stone, bark=s_bark, metal=s_metal, ice=s_ice, bone=s_bone, jade=s_jade, rot=s_rot)

def surf_layer(fn, uv, flat):
    def run(p, n, li):
        X, _ = uv(p)
        v, c = fn(X, flat, n, li)
        return np.where(c > 0.5, li * 0.55, v)
    return run

def crack_layer(fn, uv, flat):
    # cracks drawn in the filler's 'fill' row: slot 4 in the core, 3 at the rim
    def run(p, n, li):
        X, _ = uv(p)
        v, c = fn(X, flat, n, li)
        return np.where(c > 0.75, 14.0, np.where(c > 0.5, 13.0, -1.0))
    return run

# painted overlays: frost crust on top, moss, gold veins, jade inlay, red veins
def o_frost(X, flat, n, li):
    f1, f2, hid = vor(X + 2.0, 3.0, flat)
    top = n[:, 1] + 0.35 * (hid - 0.5) + 0.12 * np.sin(X[:, 0] * 0.4)
    v = np.clip(li * 0.6 + 0.42, 0, 0.999)
    v = np.where((top > 0.66) & (top < 0.72), 17.0, v)
    return np.where(top > 0.66, v, -1.0)

def o_moss(X, flat, n, li):
    f1, f2, hid = vor(X, 3.2, flat)
    patch = (n[:, 1] > 0.15 - 0.5 * hid) & (hid > 0.35) & (fine(X, 1.4) > 0.18)
    return np.where(patch, li * 0.95, -1.0)

def o_gilt(X, flat, n, li):
    f1, f2, hid = vor(X + 7.7, 5.5, flat)
    line = ((f2 - f1) < 0.32) & (h3(np.floor((X + 7.7) / 5.5)) > 0.35)
    return np.where(line, np.where(li > 0.62, 17.0, 16.0), -1.0)

def o_inlay(X, flat, n, li):
    u = X[:, 0]
    d = np.abs(np.modf(np.abs(u) / 7.0)[0] - 0.5) * 2 + np.abs(X[:, 1]) / 2.4
    return np.where((d < 0.55) & (np.abs(X[:, 1]) < 2.6), 15.0, np.where((d < 0.72) & (np.abs(X[:, 1]) < 3.4), 13.0, -1.0))

def o_veins(X, flat, n, li):
    a = np.sin(X[:, 0] * 0.5 + 2.5 * np.sin(X[:, 1] * 0.7)) * np.cos(X[:, 1] * 0.55 + X[:, 2] * 0.4 + X[:, 0] * 0.07)
    return np.where(np.abs(a) < 0.07, 13.0, -1.0)

def eye_cells(cell, keep, flat):
    # big readable eyes in some cells of a cell pattern, built like the eyes on the head:
    # a dark rim, the iris, a round pupil and a shine, in the slots of the beast's eye style.
    # Only cells whose own random value is under `keep` open an eye, so they stay spread out.
    def fn(X, flat_, n, li):
        g = np.floor(X / cell)
        f1 = np.full(len(X), 1e9); hid = np.zeros(len(X)); near = np.zeros_like(X)
        offs = [(a, b, c) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in ((0,) if flat else (-1, 0, 1))]
        for o in offs:
            cc = g + V(*o)
            # seeds kept to the middle of their cell, so neighbouring eyes never touch
            jit = np.stack([h3(cc), h3(cc + 17.3), h3(cc + 41.7) * (0 if flat else 1)], 1)
            seed = (cc + (0.25 + 0.5 * jit) * np.array([1, 1, 0 if flat else 1])) * cell
            d = np.linalg.norm(X - seed, axis=1)
            closer = d < f1
            hid = np.where(closer, h3(cc + 3.1), hid)
            near = np.where(closer[:, None], seed, near)
            f1 = np.where(closer, d, f1)
        r = cell * 0.3
        dx = X - near
        out = np.where(f1 < r, 13.0, -1.0)                       # rim
        out = np.where(f1 < r - 0.9, 18.0, out)                  # iris
        out = np.where(f1 < r * 0.3, 19.0, out)                  # pupil   # slit
        shine = np.linalg.norm(dx - V(-r * 0.38, r * 0.38, 0) * np.array([1, 1, 0 if flat else 1]), axis=1)
        out = np.where((f1 < r - 0.9) & (shine < r * 0.18), 24.0, out)
        return np.where(hid < keep, out, -1.0)
    return fn

def o_eyes(X, flat, n, li):    # the hide: about a dozen eyes over the coils
    return eye_cells(13.0 if flat else 9.0, 0.7, flat)(X, flat, n, li)

def o_eyes_few(X, flat, n, li):   # a second material: just a few
    return eye_cells(13.0 if flat else 9.0, 0.2, flat)(X, flat, n, li)

OVL_FN = dict(ovl_frost=o_frost, ovl_moss=o_moss, ovl_gilt=o_gilt, ovl_inlay=o_inlay, ovl_veins=o_veins,
              ovl_eyes=o_eyes, ovl_eyes_few=o_eyes_few)

def ovl_layer(fn, uv, flat):
    def run(p, n, li):
        X, _ = uv(p)
        return fn(X, flat, n, li)
    return run


def dither(p):
    q = np.floor(p * 0.9)
    return np.modf(np.sin(q @ V(12.9898, 78.233, 37.719)) * 43758.5453)[0] % 1.0

def flame_shade(p, n, li, base=None, up=None, h=1.0):
    u = np.clip(((p - base) @ up) / h, 0, 1)
    u = u + (dither(p) - 0.5) * 0.12
    band = np.digitize(u, (0.16, 0.36, 0.58, 0.8))
    return 12.0 + band + 0.0 * li          # slots 2 (pale core) .. 6 (deep red)

def smoke_shade(p, n, li, c0=None, rise=0.0):
    # soft and broken up, thinning as it rises, so it reads as smoke and not a rock
    h = h3(np.floor(p * 1.1))
    keep = h > 0.15 + 0.55 * rise + 0.25 * np.clip((p - c0)[:, 1] / 3.0, 0, 1)
    return np.where(keep, np.clip(li * 0.5 + 0.35 - 0.2 * rise, 0, 0.999), -1.0)
