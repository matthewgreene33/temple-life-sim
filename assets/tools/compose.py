"""Assemble generated parts into finished, coloured images (for previews and
as a reference for the in-game palette shader)."""
import json, os
import numpy as np
from PIL import Image

GEN = os.path.join(os.path.dirname(__file__), '..', 'generated')
_cache = {}


def load(path):
    if path not in _cache:
        a = np.array(Image.open(path).convert('RGBA'))
        idx = np.where(a[..., 3] > 0, a[..., 0] // 16, 0).astype(np.uint8)
        _cache[path] = idx
    return _cache[path]


def load_n(path):
    key = path + '#n'
    if key not in _cache:
        a = np.array(Image.open(path).convert('RGBA')).astype(float)
        _cache[key] = a[..., :3] / 127.5 - 1.0
    return _cache[key]


def colourise(idx, row):
    pal = np.array(row, np.uint8)
    return pal[idx]


def over(dst, src):
    m = src[..., 3:] > 0
    return np.where(m, src, dst)


def sprite_frame(body, stack, row_i, col):
    """stack: list of (layer_key, palette_row). Returns RGBA + normal."""
    d = os.path.join(GEN, 'disciples', body)
    meta = json.load(open(os.path.join(d, 'sheet.json')))
    W, H = meta['cell']
    out = np.zeros((H, W, 4), np.uint8)
    nrm = np.zeros((H, W, 3)); nrm[..., 2] = 1
    for key, row in stack:
        idx = load(os.path.join(d, key + '.png'))[row_i * H:(row_i + 1) * H, col * W:(col + 1) * W]
        n = load_n(os.path.join(d, key + '_n.png'))[row_i * H:(row_i + 1) * H, col * W:(col + 1) * W]
        out = over(out, colourise(idx, row))
        nrm = np.where(idx[..., None] > 0, n, nrm)
    return out, nrm


def portrait(body, head, stack):
    d = os.path.join(GEN, 'portraits', body)
    meta = json.load(open(os.path.join(d, head + '.json')))
    W, H = meta['cell']
    atlas = load(os.path.join(d, head + '.png'))
    natlas = load_n(os.path.join(d, head + '_n.png'))
    out = np.zeros((H, W, 4), np.uint8)
    nrm = np.zeros((H, W, 3)); nrm[..., 2] = 1
    for key, row in stack:
        if key not in meta['layers']:
            continue
        x, y = meta['layers'][key]
        idx = atlas[y:y + H, x:x + W]
        out = over(out, colourise(idx, row))
        nrm = np.where(idx[..., None] > 0, natlas[y:y + H, x:x + W], nrm)
    return out, nrm


def light(rgba, nrm, lights, ambient=(0.35, 0.38, 0.5), emission=None):
    """Simple HD-2D style relight: albedo * (ambient + sum lambert*colour).
    lights: list of (dir3 or (x,y,z) point, colour, intensity, is_point)."""
    H, W = rgba.shape[:2]
    alb = rgba[..., :3] / 255.0
    acc = np.ones((H, W, 3)) * np.array(ambient)
    ys, xs = np.mgrid[0:H, 0:W]
    for pos, col, inten, point in lights:
        if point:
            v = np.stack([pos[0] - xs, -(pos[1] - ys), np.full_like(xs, pos[2], dtype=float)], -1).astype(float)
            dist = np.linalg.norm(v, axis=-1)
            v /= dist[..., None]
            att = 1.0 / (1 + (dist / pos[3]) ** 2)
        else:
            v = np.broadcast_to(np.asarray(pos, float) / np.linalg.norm(pos), (H, W, 3))
            att = 1.0
        lam = np.clip(np.sum(nrm * v, -1), 0, 1) * att * inten
        acc += lam[..., None] * np.array(col)
    out = alb * acc
    if emission is not None:
        out = out + emission
    out = np.clip(out, 0, 1)
    return np.dstack([(out * 255).astype(np.uint8), rgba[..., 3]])
