"""Exact legacy serpent shading equations, extracted without changing original source."""
import numpy as np
def V(*x):return np.array(x,float)

def tri(x):
    return 2 * np.abs(2 * (x - np.floor(x + 0.5))) - 1

def hash2(a, b):
    return np.modf(np.sin(a * 12.9898 + b * 78.233) * 43758.5453)[0] % 1.0

BELLY_EDGE = 2.2

PATTERNS = {
    # belly: where the pale underside reaches, and how it is cut
    'belly_plates': lambda s, th: (np.abs(th) > BELLY_EDGE, np.sin(s * 260) < -0.6),
    'belly_plain': lambda s, th: (np.abs(th) > BELLY_EDGE - 0.1, np.zeros_like(s, bool)),
    'belly_wide': lambda s, th: (np.abs(th) > 1.45, np.abs(th) < 1.75),
    'belly_checker': lambda s, th: (np.abs(th) > BELLY_EDGE,
                                    ((np.floor(s * 110) + (th > 0)) % 2) == 0),
    # stripes: markings on the back and sides
    'stripes_bands': lambda s, th: ((np.abs(th) < 1.7) & (np.sin(s * 75) > 0.35), np.zeros_like(s, bool)),
    'stripes_dorsal': lambda s, th: (np.abs(th) < 0.42, np.abs(th) < 0.14),
    'stripes_diamond': lambda s, th: ((lambda u: (u > 0.5) & (u < 0.95))(np.abs(np.modf(s * 34)[0] - 0.5) * 2 + np.abs(th) / 1.5)
                                      & (np.abs(th) < 1.6), np.zeros_like(s, bool)),
    'stripes_rings': lambda s, th: ((np.modf(s * 42)[0] < 0.2) & (np.abs(th) < BELLY_EDGE + 0.2), np.zeros_like(s, bool)),
    'stripes_zigzag': lambda s, th: (np.abs(np.abs(th) - (0.55 + 0.4 * tri(s * 46))) < 0.24, np.zeros_like(s, bool)),
    # spots: marks dotted along the flanks
    'spots_blotch': lambda s, th: ((np.abs(th) > 0.5) & (np.abs(th) < 2.1)
                                   & (np.sin(s * 55 + 1.3 * np.sin(th * 3)) * np.sin(th * 2.6 + 0.8) > 0.42),
                                   np.zeros_like(s, bool)),
    'spots_dots': lambda s, th: (((np.modf(s * 70 + 0.5 * (np.floor(th * 2.2) % 2))[0] - 0.5) ** 2
                                 + (np.modf(th * 2.2)[0] - 0.5) ** 2 < 0.075) & (np.abs(th) < 2.0),
                                 np.zeros_like(s, bool)),
    'spots_rosette': lambda s, th: ((lambda r2: (r2 > 0.05) & (r2 < 0.16))(
                                    (np.modf(s * 40 + 0.5 * (np.floor(th * 1.4) % 2))[0] - 0.5) ** 2
                                    + (np.modf(th * 1.4)[0] - 0.5) ** 2) & (np.abs(th) < 2.0),
                                    np.zeros_like(s, bool)),
    'spots_speckle': lambda s, th: ((hash2(np.floor(s * 260), np.floor(th * 9)) > 0.83) & (np.abs(th) < 2.2),
                                    np.zeros_like(s, bool)),
}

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
    # an eye in some cells of a cell pattern: pupil, pupil ring, iris (faceted where a
    # compound style shows it) and a dark lid round it, in the eye slots of the eye style
    def fn(X, flat_, n, li):
        f1, f2, hid = vor(X, cell, flat)
        r = cell * 0.34
        facet = ((np.floor(X[:, 0] * 1.6) + np.floor(X[:, 1] * 1.6) + np.floor(X[:, 2] * 1.6)) % 2) == 0
        out = np.where(f1 < r * 1.32, 13.0, -1.0)
        out = np.where(f1 < r, np.where(facet, 23.0, 18.0), out)
        out = np.where(f1 < r * 0.66, 22.0, out)
        out = np.where(f1 < r * 0.45, 19.0, out)
        return np.where(hid < keep, out, -1.0)
    return fn

def o_eyes(X, flat, n, li):
    return eye_cells(5.4 if flat else 3.9, 1.0, flat)(X, flat, n, li)

def o_eyes_few(X, flat, n, li):
    return eye_cells(6.2 if flat else 4.4, 0.3, flat)(X, flat, n, li)

OVL_FN = dict(ovl_frost=o_frost, ovl_moss=o_moss, ovl_gilt=o_gilt, ovl_inlay=o_inlay, ovl_veins=o_veins,
              ovl_eyes=o_eyes, ovl_eyes_few=o_eyes_few)