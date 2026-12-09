"""Temple ground and building tiles (32x32, seamless) with normal maps.

Each tile starts as a height field built from periodic noise / periodic cell
layouts, so tiles wrap seamlessly. The colour is baked from the height-field
normals with a fixed top-left light and quantised to a short hue-shifted ramp
(pixel-art look); the normal map lets the game relight them (lanterns, fire).
"""
import json, os
import numpy as np
from PIL import Image
from palettes import ramp

T = 32
OUT = os.path.join(os.path.dirname(__file__), '..', 'generated', 'tiles')
LIGHT = np.array([-0.5, 0.6, 0.62]); LIGHT /= np.linalg.norm(LIGHT)


def pnoise(rng, cells, size=T):
    """Periodic value noise: smooth, wraps at `size`."""
    g = rng.random((cells, cells))
    xs = np.arange(size) * cells / size
    i0 = np.floor(xs).astype(int); f = xs - i0; i1 = (i0 + 1) % cells
    f = f * f * (3 - 2 * f)
    a = g[i0][:, i0]; b = g[i0][:, i1]; c = g[i1][:, i0]; d = g[i1][:, i1]
    fy = f[:, None]; fx = f[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(rng, base=2, octaves=4):
    out = np.zeros((T, T)); amp = 1; tot = 0
    for o in range(octaves):
        c = base * 2 ** o
        if c > T: break
        out += pnoise(rng, c) * amp; tot += amp; amp *= 0.5
    return out / tot


def edge_dist(labels, maxd=4):
    """Distance (px, wraps) from each pixel to a pixel of a different label."""
    d = np.full(labels.shape, maxd, float)
    diff = np.zeros(labels.shape, bool)
    for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        diff |= labels != np.roll(labels, (dy, dx), (0, 1))
    cur = diff.copy(); d[cur] = 0
    for k in range(1, maxd):
        nb = np.zeros_like(cur)
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            nb |= np.roll(cur, (dy, dx), (0, 1))
        new = nb & (d == maxd)
        d[new] = k; cur = cur | nb
    return d


def normals_from_height(h, k=2.0):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    n = np.dstack([-dx * k, dy * k, np.ones_like(h)])
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def bake(h, n, base_cols, tint_idx=None, k_light=1.0, bands=5, bias=0.0):
    """Colour from lighting, quantised into `bands` ramp steps.
    base_cols: list of ramps (each from palettes.ramp); tint_idx picks a ramp
    per pixel (per stone / plank variation)."""
    lam = np.clip(n @ LIGHT, -1, 1)
    li = np.clip(0.5 + 0.55 * (lam - 0.62) * 2.2 * k_light + bias, 0, 0.999)
    li = li * 0.75 + 0.25 * np.clip(h, 0, 1)        # cavities darker
    q = np.clip((li * bands).astype(int), 0, bands - 1)
    out = np.zeros((T, T, 3), np.uint8)
    if tint_idx is None:
        tint_idx = np.zeros((T, T), int)
    for t, r in enumerate(base_cols):
        cols = np.array([c[:3] for c in r[1:1 + bands]], np.uint8)
        m = tint_idx == t
        out[m] = cols[q[m]]
    return out


def save_tile(name, rgb, n, h=None):
    os.makedirs(OUT, exist_ok=True)
    a = np.full((T, T, 1), 255, np.uint8)
    Image.fromarray(np.dstack([rgb, a])).save(os.path.join(OUT, name + '.png'))
    nn = np.clip((n * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(np.dstack([nn, a])).save(os.path.join(OUT, name + '_n.png'))
    return rgb, nn


# ------------------------------------------------------------------ tiles

def flagstones(seed):
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:T, 0:T]
    # running-bond stones: rows of height 10/11/11, widths vary per row
    rows = [0, 11, 21, 32]
    lab = np.zeros((T, T), int); sid = 0
    for r in range(3):
        y0, y1 = rows[r], rows[r + 1]
        off = rng.integers(0, T)
        cuts = sorted(rng.choice(np.arange(6, 26), 1, replace=False).tolist())
        bounds = [0] + cuts + [T]
        xx = (xs + off) % T
        for i in range(len(bounds) - 1):
            m = (ys >= y0) & (ys < y1) & (xx >= bounds[i]) & (xx < bounds[i + 1])
            lab[m] = sid; sid += 1
    # wobble the joints a little
    wob = (fbm(rng, 4, 2) - 0.5) * 2.2
    lab = lab[(ys + np.round(wob).astype(int)) % T, (xs + np.round(wob.T).astype(int)) % T]
    d = edge_dist(lab, 4)
    h = np.clip(d / 2.5, 0, 1) * 0.8 + fbm(rng, 4, 3) * 0.35
    h[d == 0] = 0.05
    tints = rng.integers(0, 3, sid + 1)
    tint = tints[lab]
    cols = [ramp('#9c9688', spread=0.55), ramp('#a39f93', spread=0.55), ramp('#938a7c', spread=0.55)]
    n = normals_from_height(h, 2.2)
    rgb = bake(h, n, cols, tint)
    # mortar & cracks darker
    rgb[d == 0] = np.array(ramp('#6f6a61')[2][:3])
    return rgb, n, h


def wood_floor(seed):
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:T, 0:T]
    lab = np.zeros((T, T), int)
    for r in range(4):
        off = rng.integers(0, T)
        m = (ys >= r * 8) & (ys < r * 8 + 8)
        lab[m] = r * 2 + ((((xs[m] + off) % T) >= 16) if r % 2 == 0 else 0)
    d = edge_dist(lab, 3)
    grain = np.sin((ys + fbm(rng, 2, 3) * 5) * 1.9 + lab * 1.7) * 0.5 + 0.5
    h = np.clip(d / 1.5, 0, 1) * 0.7 + grain * 0.22
    tints = rng.integers(0, 3, 9)[lab]
    cols = [ramp('#8a5a3a', spread=0.5), ramp('#7e5236', spread=0.5), ramp('#93613f', spread=0.5)]
    n = normals_from_height(h, 1.6)
    rgb = bake(h, n, cols, tints, bias=-0.05 + 0.0)
    knot = (grain > 0.93) & (fbm(rng, 4, 2) > 0.62)
    rgb[knot] = np.array(ramp('#8a5a3a')[2][:3])
    return rgb, n, h


def grass(seed):
    rng = np.random.default_rng(seed)
    h = fbm(rng, 2, 4) * 0.4
    blades = rng.random((T, T)) > 0.86
    for k in range(3):   # tufts: vertical strokes that lean
        h = np.where(np.roll(blades, k, 0), h + 0.35 - 0.1 * k, h)
    cols = [ramp('#5f8a3e', spread=0.6), ramp('#6c9444', spread=0.6)]
    tint = (fbm(rng, 2, 2) > 0.5).astype(int)
    n = normals_from_height(h, 2.5)
    rgb = bake(np.clip(h, 0, 1), n, cols, tint)
    flowers = (rng.random((T, T)) > 0.992)
    rgb[flowers] = (226, 214, 150)
    return rgb, n, h


def earth(seed):
    rng = np.random.default_rng(seed)
    h = fbm(rng, 2, 4) * 0.5
    peb = rng.random((T, T)) > 0.97
    for dy, dx in ((0, 0), (0, 1), (1, 0)):
        h = np.where(np.roll(peb, (dy, dx), (0, 1)), h + 0.45, h)
    n = normals_from_height(h, 2.4)
    rgb = bake(np.clip(h, 0, 1), n, [ramp('#a0825c', spread=0.45)])
    return rgb, n, h


def roof(seed):
    """Grey clay roof: convex tile rows (columns of cylinders) overlapping
    every 8px going down the slope."""
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:T, 0:T]
    u = (xs % 8) / 8.0
    cyl = np.sin(u * np.pi)                      # convex tile across
    step = (ys % 8) / 8.0                        # each course overlaps the next
    h = cyl * 0.7 + (1 - step) * 0.35 + fbm(rng, 8, 2) * 0.08
    lab = (xs // 8) + 10 * (ys // 8)
    n = normals_from_height(h, 2.4)
    cols = [ramp('#5d6470', spread=0.6), ramp('#626a76', spread=0.6)]
    tint = rng.integers(0, 2, 100)[lab]
    rgb = bake(h, n, cols, tint)
    gap = (xs % 8 == 0)
    rgb[gap] = np.array(ramp('#3a3f48')[2][:3])
    lip = (ys % 8 == 7)
    rgb[lip] = np.array(ramp('#3a3f48')[3][:3])
    return rgb, n, h


def red_wall(seed):
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:T, 0:T]
    h = fbm(rng, 4, 4) * 0.25 + 0.5
    n = normals_from_height(h, 1.6)
    rgb = bake(h, n, [ramp('#a3372c', spread=0.45)], bias=0.05)
    # weathering streaks running down
    streak = (pnoise(rng, 16)[0][None, :].repeat(T, 0) > 0.72) & (fbm(rng, 2, 2) > 0.45)
    rgb[streak] = np.array(ramp('#a3372c')[3][:3])
    return rgb, n, h


def pillar(seed):
    """Red lacquered round pillar seen from the front (tile column)."""
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:T, 0:T]
    cx = (xs - 15.5) / 12.0
    inside = np.abs(cx) < 1
    nz = np.sqrt(np.clip(1 - cx ** 2, 0, 1))
    n = np.dstack([cx, np.zeros_like(cx), nz])
    n[~inside] = (0, 0, 1)
    h = np.where(inside, nz, 0)
    rgb = bake(h, n, [ramp('#b23a2c', spread=0.7)], k_light=1.4, bias=0.05)
    spec = inside & (np.abs(cx + 0.45) < 0.08)
    rgb[spec] = np.array(ramp('#b23a2c', spread=0.7)[6][:3])
    rgb[~inside] = 0
    return rgb, n, h, inside


def stone_step(seed):
    """Front face of a stone stair step: tread on top, shadowed riser below."""
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:T, 0:T]
    h = np.where(ys < 18, 1.0, 0.3) + fbm(rng, 4, 3) * 0.2
    n = normals_from_height(h, 1.5)
    n[ys >= 18] = (0, -0.25, 0.97)
    n[ys == 17] = (0, 0.7, 0.71)
    rgb = bake(np.clip(h, 0, 1), n, [ramp('#a39d8f', spread=0.55)])
    rgb[ys == 18] = np.array(ramp('#6f6a61')[1][:3])
    return rgb, n, h


TILESET = [('flagstone', flagstones, 3), ('wood_floor', wood_floor, 2), ('grass', grass, 2),
           ('earth', earth, 2), ('roof_grey', roof, 1), ('red_wall', red_wall, 2),
           ('stone_step', stone_step, 1)]


def build():
    atlas, natlas, names = [], [], {}
    for name, fn, nv in TILESET:
        for v in range(nv):
            rgb, n, h = fn(100 + v * 17)[:3]
            r, nn = save_tile(f'{name}_{v}', rgb, n)
            names[f'{name}_{v}'] = [len(atlas) * T, 0]
            atlas.append(r); natlas.append(nn)
    rgb, n, h, inside = pillar(1)
    a = np.where(inside, 255, 0).astype(np.uint8)[..., None]
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(np.dstack([rgb, a])).save(os.path.join(OUT, 'pillar_red.png'))
    nn = np.clip((n * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(np.dstack([nn, a])).save(os.path.join(OUT, 'pillar_red_n.png'))
    A = np.concatenate(atlas, 1)
    NA = np.concatenate(natlas, 1)
    Image.fromarray(A).save(os.path.join(OUT, 'atlas.png'))
    Image.fromarray(NA).save(os.path.join(OUT, 'atlas_n.png'))
    json.dump(dict(tile=T, tiles=names), open(os.path.join(OUT, 'atlas.json'), 'w'), indent=1)
    return A


if __name__ == '__main__':
    A = build()
    # 3x3 repeat check of every tile
    rows = []
    for i in range(A.shape[1] // T):
        t = A[:, i * T:(i + 1) * T]
        rows.append(np.tile(t, (2, 2, 1)))
    big = np.concatenate(rows, 1)
    Image.fromarray(big).resize((big.shape[1] * 3, big.shape[0] * 3), Image.NEAREST).save('/tmp/claude-0/tiles.png')
