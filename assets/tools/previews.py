"""Preview sheets for humans (assets/previews/). Not used by the game."""
import os, json
import numpy as np
from PIL import Image, ImageFilter, ImageDraw
import compose as Cm
import generator as G
import palettes as P
import disciple as D
import portrait as PR
import disciple_extras as X

OUT = os.path.join(os.path.dirname(__file__), '..', 'previews')
GEN = Cm.GEN


def bgfill(h, w, col=(46, 50, 58)):
    a = np.zeros((h, w, 4), np.uint8); a[..., :3] = col; a[..., 3] = 255
    return a


def save(img, name, scale=3):
    os.makedirs(OUT, exist_ok=True)
    im = Image.fromarray(img)
    if scale != 1:
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
    im.save(os.path.join(OUT, name))
    return os.path.join(OUT, name)


def paste(dst, src, x, y):
    h, w = src.shape[:2]
    H, W = dst.shape[:2]
    x0, y0 = max(0, x), max(0, y); x1, y1 = min(W, x + w), min(H, y + h)
    if x1 <= x0 or y1 <= y0:
        return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]
    m = s[..., 3:] > 0
    dst[y0:y1, x0:x1] = np.where(m, s, dst[y0:y1, x0:x1])


def parts_sheet():
    """Exploded layer stack + every variant on one body."""
    c = G.random_disciple(11, 'inner')
    c.update(body='average_m', hair='topknot', beard=None, face='bright', robe='standard', legwear='trousers', shoes='cloth')
    r = G.rows_for(c)
    full = [('body', r['skin']), ('legwear_trousers', r['legwear']), ('shoes_cloth', r['shoes']),
            ('robe_standard', r['robe']), ('sash_knot', r['sash']), ('face_bright', r['skin']), ('hair_topknot', r['hair'])]
    cells = []
    for k in range(1, len(full) + 1):
        im, _ = Cm.sprite_frame('average_m', full[:k], 0, 0)
        cells.append(im)
    rowA = cells
    rowB = []
    for h in D.HAIRSTYLES:
        hr = P.stubble_row(c['skin'], 'black') if h == 'shaved' else P.hair_row('black')
        im, _ = Cm.sprite_frame('average_f', [(k if not k.startswith('hair') else f'hair_{h}', rr if not k.startswith('hair') else hr) for k, rr in full], 0, 0)
        rowB.append(im)
    rowC = []
    for robe, cloth in (('work_tunic', 'outer_grey'), ('standard', 'inner_ochre'), ('standard', 'core_saffron'), ('formal', 'elder_red'), ('formal', 'abbot_gold')):
        st = [(k if not k.startswith('robe') else f'robe_{robe}', rr if not k.startswith('robe') else P.cloth_row(cloth)) for k, rr in full]
        im, _ = Cm.sprite_frame('broad_m', st, 0, 0)
        rowC.append(im)
    for b in D.BEARDS:
        st = full[:-1] + [(f'beard_{b}', P.hair_row('grey')), ('hair_shaved', P.stubble_row(c['skin'], 'grey'))]
        im, _ = Cm.sprite_frame('elder_m', st, 0, 0)
        rowC.append(im)
    rowD = []
    for body in [f'{s}_{g}' for s in D.BASE_SHAPES for g in 'mf']:
        im, _ = Cm.sprite_frame(body, full, 0, 0)
        rowD.append(im)
    cols = max(len(rowA), len(rowB), len(rowC), len(rowD))
    sheet = bgfill(4 * 52 + 4, cols * 34 + 2)
    for ri, rr in enumerate((rowA, rowB, rowC, rowD)):
        for ci, im in enumerate(rr):
            paste(sheet, im, 2 + ci * 34, 2 + ri * 52)
    return save(sheet, 'disciple_parts.png', 4)


def crowd(n=48, cols=12, seed0=100):
    sheet = bgfill(((n + cols - 1) // cols) * 50 + 4, cols * 34 + 4)
    for i in range(n):
        c = G.random_disciple(seed0 + i)
        im, _ = G.sprite(c, 0, 0)
        paste(sheet, im, 2 + (i % cols) * 34, 2 + (i // cols) * 50)
    return save(sheet, 'disciple_crowd.png', 3)


def walk_gif(seeds=(5, 21, 33, 47), path='disciple_walk.gif'):
    frames = []
    cs = [G.random_disciple(s) for s in seeds]
    for f in range(12):
        img = bgfill(4 * 50 + 4, len(cs) * 2 * 36 + 4, (58, 66, 60))
        for k, c in enumerate(cs):
            for fi, facing in enumerate(['down', 'left', 'right', 'up']):
                im, _ = G.sprite(c, 4 + fi, f % 6)
                paste(img, im, 2 + k * 72, 2 + fi * 50)
                im, _ = G.sprite(c, fi, (f // 3) % 4)
                paste(img, im, 2 + k * 72 + 36, 2 + fi * 50)
        frames.append(Image.fromarray(img[..., :3]).resize((img.shape[1] * 3, img.shape[0] * 3), Image.NEAREST))
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, path)
    frames[0].save(p, save_all=True, append_images=frames[1:], duration=130, loop=0)
    return p


def portraits(n=12, seed0=300):
    cs = [G.random_disciple(seed0 + i) for i in range(n)]
    sheet = bgfill(2 * 98 + 98 + 4, 6 * 98 + 4, (40, 42, 54))
    for i, c in enumerate(cs):
        im, _ = G.portrait(c)
        paste(sheet, im, 2 + (i % 6) * 98, 2 + (i // 6) * 98)
    c = cs[0]
    for j, emo in enumerate(['happy', 'sad', 'angry', 'shocked', 'smug', 'sleepy']):
        im, _ = G.portrait(c, emo)
        paste(sheet, im, 2 + j * 98, 2 + 2 * 98)
    return save(sheet, 'portraits.png', 2)


def sprite_and_portrait_pairs(seeds=(7, 19, 64, 88, 123, 150)):
    sheet = bgfill(100, len(seeds) * 134 + 4, (40, 42, 54))
    for k, s in enumerate(seeds):
        c = G.random_disciple(s)
        p, _ = G.portrait(c)
        sp, _ = G.sprite(c)
        paste(sheet, p, 2 + k * 134, 2)
        big = np.kron(sp, np.ones((2, 2, 1), np.uint8))
        paste(sheet, big[:, :], 2 + k * 134 + 96, 2)
    return save(sheet, 'sprite_portrait_pairs.png', 2)


def _base(seed, **kw):
    c = G.random_disciple(seed, kw.pop('rank', 'inner'))
    c.update(blade=None, hilt=None, tassel=None, headwear=None, ornament=None, earring=None, neck=None, gear=None,
             trim_robe=None, mark=None)
    c.update(kw)
    return c


def _grid(cells, cols, cw, ch, scale, name, bg=(46, 50, 58)):
    rows = (len(cells) + cols - 1) // cols
    sheet = bgfill(rows * ch + 4, cols * cw + 4, bg)
    for i, im in enumerate(cells):
        paste(sheet, im, 2 + (i % cols) * cw, 2 + (i // cols) * ch)
    return save(sheet, name, scale)


def weapons_sheet():
    """Held blades: every blade x hilt x tassel look, different steels, wraps and silks,
    seen front, back and walking."""
    combos = [('jian', 'wing', 'long', 'steel', 'brass', 'red_cord', 'red'), ('jian', 'cloud', 'bead', 'bright_steel', 'silver', 'blue_cord', 'blue'),
              ('dao', 'disc', 'short', 'steel', 'iron', 'black_cord', 'gold'), ('dao', 'ring', 'long', 'dark_iron', 'bronze', 'leather', 'black'),
              ('liuye', 'cloud', 'short', 'bronze', 'brass', 'red_cord', 'red'), ('liuye', 'wing', 'bead', 'jade_blade', 'jade', 'white_cord', 'jade'),
              ('dadao', 'ring', 'long', 'dark_iron', 'iron', 'red_cord', 'purple'), ('dadao', 'disc', 'short', 'black_iron', 'bronze', 'leather', 'red'),
              ('dagger', 'disc', None, 'bright_steel', 'silver', 'black_cord', 'white'), ('dagger', 'wing', 'short', 'bronze', 'brass', 'white_cord', 'gold')]
    cells = []
    for k, (bl, hl, ts, mat, metal, wrap, silk) in enumerate(combos):
        c = _base(40 + k * 3, blade=bl, hilt=hl, tassel=ts, blade_mat=mat, metal=metal, wrap=wrap, silk=silk, gem=['ruby', 'jade', 'sapphire', 'amber', 'pearl'][k % 5])
        c['body'] = ['average_m', 'broad_m', 'slim_f', 'average_f', 'heavy_m'][k % 5]
        c['shape'], c['build'] = c['body'].rsplit('_', 1)
        row = []
        for ri, col in ((0, 0), (3, 0), (4, 1), (4, 4)):
            im, _ = G.sprite(c, ri, col)
            row.append(im)
        cells += row
    return _grid(cells, 8, 34, 50, 4, 'weapons.png')


def extras_sheet():
    """Every cheap variety layer worn on the same two people."""
    cells = []
    for body in ('average_m', 'slim_f'):
        for L, vs in (('headwear', X.HEADWEAR), ('ornament', X.ORNAMENTS), ('earring', X.EARRINGS), ('neck', X.NECKWEAR),
                      ('gear', X.GEAR), ('mark', X.MARKS), ('trim_robe', list(D.ROBES))):
            for v in vs:
                kw = {L: v}
                if L == 'trim_robe':
                    if v != 'standard':
                        continue
                    kw = dict(trim_robe='standard', robe_trim_col='abbot_gold')
                c = _base(11 if body == 'average_m' else 12, body=body, shape=body.split('_')[0], build=body[-1],
                          hair='topknot' if body == 'average_m' else 'twin_buns', beard=None, robe='standard', face='bright', **kw)
                if L == 'neck':
                    c['bead_col'] = ['black_wood', 'jade_beads', 'rosewood'][X.NECKWEAR.index(v)]
                im, _ = G.sprite(c, 0, 0)
                cells.append(im)
    return _grid(cells, 12, 34, 50, 4, 'extras_sheet.png')


def hair_colours_sheet():
    """Hair colour is its own palette row: same cut, every colour."""
    cells = []
    for i, hc in enumerate(P.HAIR):
        c = _base(21, body='average_f', shape='average', build='f', hair='long' if i % 2 else 'braid', beard=None, hair_col=hc)
        im, _ = G.sprite(c, 0, 0)
        cells.append(im)
    for i, hc in enumerate(P.HAIR):
        c = _base(21, body='average_m', shape='average', build='m', hair='topknot' if i % 2 else 'cropped', beard='goatee' if i % 3 == 0 else None, hair_col=hc, beard_col=hc)
        im, _ = G.sprite(c, 0, 0)
        cells.append(im)
    return _grid(cells, 21, 34, 50, 3, 'hair_colours.png')


def portrait_extras_sheet():
    """Portraits wearing each head/neck layer and mark (same parts as the sprite)."""
    cells = []
    for L, vs in (('headwear', X.HEADWEAR), ('ornament', X.ORNAMENTS), ('earring', X.EARRINGS), ('neck', X.NECKWEAR), ('mark', X.MARKS)):
        for v in vs:
            c = _base(7, body='average_f', shape='average', build='f', head='oval', hair='twin_buns', beard=None, robe='standard',
                      extra=None, **{L: v})
            im, _ = G.portrait(c)
            cells.append(im)
    return _grid(cells, 6, 98, 98, 2, 'portrait_extras.png', (40, 42, 54))


def tiles_sheet():
    A = np.array(Image.open(os.path.join(GEN, 'tiles', 'atlas.png')).convert('RGBA'))
    meta = json.load(open(os.path.join(GEN, 'tiles', 'atlas.json')))
    n = A.shape[1] // 32
    sheet = bgfill(70, n * 70 + 4)
    for i in range(n):
        t = A[:, i * 32:(i + 1) * 32]
        paste(sheet, np.tile(t, (2, 2, 1)), 2 + i * 70, 2)
    return save(sheet, 'tiles.png', 3)


def serpent_frame(aspect, facing_row=0, col=0, with_horns=True, with_stripes=True, extra=()):
    d = os.path.join(GEN, 'beasts', 'serpent')
    sheet = json.load(open(os.path.join(d, 'sheet.json')))
    rows = P.beast_rows(aspect)
    out = np.zeros((96, 96, 4), np.uint8)
    nrm = np.zeros((96, 96, 3)); nrm[..., 2] = 1
    glow = np.zeros((96, 96))
    want = {'body', 'belly', 'mouth', 'eyes_2'} | set(extra)
    if with_horns:
        want.add('horns')
    if with_stripes:
        want.add('stripes')
    if 'eyes_1' in want or 'eyes_3' in want or 'eyes_6' in want:
        want.discard('eyes_2')
    for L in sheet['layers']:
        if L not in want:
            continue
        idx = Cm.load(os.path.join(d, L + '.png'))[facing_row * 96:(facing_row + 1) * 96, col * 96:(col + 1) * 96]
        n = Cm.load_n(os.path.join(d, L + '_n.png'))[facing_row * 96:(facing_row + 1) * 96, col * 96:(col + 1) * 96]
        r, g = rows[sheet['palette_layer'][L]]
        out = Cm.over(out, Cm.colourise(idx, r))
        nrm = np.where(idx[..., None] > 0, n, nrm)
        glow = np.where(idx > 0, np.array(g)[idx] / 255.0, glow)
    return out, nrm, glow


SERPENT_SHOWCASE = [   # (material, extra layers) -- one per column
    ('natural', ('horns', 'stripes')), ('natural_black', ('stripes',)), ('natural_red', ('spots', 'spines')),
    ('golden', ('spots', 'horn')), ('jade', ('eyes_3',)), ('burning', ('spines', 'horns')),
    ('darkness', ('eyes_6', 'horn')), ('frost', ('spines', 'stripes')), ('bone', ('eyes_1',)), ('ghost', ('horns',)),
    ('ink', ('spots',)), ('thunder', ('stripes', 'horn')),
]


def serpent_sheet():
    cols = SERPENT_SHOWCASE
    sheet = bgfill(2 * 98 + 2, len(cols) * 98 + 2, (50, 56, 50))
    night = bgfill(98, len(cols) * 98 + 2, (12, 14, 24))
    for i, (a, extra) in enumerate(cols):
        im, n, g = serpent_frame(a, 0, 0, with_horns=False, with_stripes=False, extra=extra)
        paste(sheet, im, 2 + i * 98, 2)
        im2, _, _ = serpent_frame(a, 1, 1, with_horns=False, with_stripes=False, extra=extra)
        paste(sheet, im2, 2 + i * 98, 100)
        lit = Cm.light(im, n, [((-0.3, 0.5, 0.8), (0.25, 0.3, 0.55), 0.8, False)], ambient=(0.05, 0.06, 0.1),
                       emission=(im[..., :3] / 255.0) * g[..., None] * 1.3)
        paste(night, lit, 2 + i * 98, 0)
    out = np.concatenate([sheet, night], 0)
    return save(out, 'serpent_aspects.png', 3)


def diorama(path='hd2d_courtyard_night.png', day=False):
    """A small courtyard composited in 2D with normal-mapped lighting, bloom,
    vignette and tilt-shift blur, to show the intended HD-2D look."""
    TW, TH = 12, 8
    W, Hh = TW * 32, TH * 32
    tiles = {k: np.array(Image.open(os.path.join(GEN, 'tiles', k + '.png')).convert('RGBA')) for k in
             ['flagstone_0', 'flagstone_1', 'flagstone_2', 'grass_0', 'grass_1', 'red_wall_0', 'roof_grey_0', 'stone_step_0', 'earth_0']}
    tn = {k: np.array(Image.open(os.path.join(GEN, 'tiles', k + '_n.png')).convert('RGB')).astype(float) / 127.5 - 1 for k in tiles}
    alb = np.zeros((Hh, W, 4), np.uint8)
    nrm = np.zeros((Hh, W, 3))
    emi = np.zeros((Hh, W, 3))
    rng = np.random.default_rng(4)
    for ty in range(TH):
        for tx in range(TW):
            if ty == 0:
                k = 'roof_grey_0'
            elif ty == 1:
                k = 'red_wall_0'
            elif ty == 2:
                k = 'stone_step_0'
            elif tx in (0, TW - 1):
                k = 'grass_%d' % rng.integers(2)
            else:
                k = 'flagstone_%d' % rng.integers(3)
            alb[ty * 32:(ty + 1) * 32, tx * 32:(tx + 1) * 32] = tiles[k]
            tnk = tn[k] * np.array([0.45, 0.45, 1.0])     # flatter ground relief
            nrm[ty * 32:(ty + 1) * 32, tx * 32:(tx + 1) * 32] = tnk / np.linalg.norm(tnk, axis=-1, keepdims=True)
    # pillars on the wall
    pil = np.array(Image.open(os.path.join(GEN, 'tiles', 'pillar_red.png')).convert('RGBA'))
    piln = np.array(Image.open(os.path.join(GEN, 'tiles', 'pillar_red_n.png')).convert('RGB')).astype(float) / 127.5 - 1
    for px in (2, 6, 9):
        for py in (1,):
            m = pil[..., 3] > 0
            sl = (slice(py * 32 + 8, py * 32 + 40), slice(px * 32, px * 32 + 32))
            alb[sl] = np.where(m[..., None], pil, alb[sl])
            nrm[sl] = np.where(m[..., None], piln, nrm[sl])
    # actors: disciples and the serpent, sorted by feet y
    actors = []
    spots = [(70, 150, 2), (120, 170, 0), (170, 140, 4), (215, 196, 1), (300, 150, 5), (330, 205, 4), (95, 215, 0), (250, 120, 7)]
    for i, (x, y, rowi) in enumerate(spots):
        c = G.random_disciple(500 + i * 7)
        im, n = G.sprite(c, rowi, i % 4 if rowi < 4 else i % 6)
        actors.append((y, x - 16, y - 46, im, n, None))
    sim, sn, sg = serpent_frame('burning' if not day else 'natural', 2, 1)
    actors.append((236, 268 - 48, 236 - 88, sim, sn, sg))
    # contact shadows
    shade = np.ones((Hh, W))
    yy, xx = np.mgrid[0:Hh, 0:W]
    for fy, x0, y0, im, n, g in actors:
        cx = x0 + im.shape[1] / 2
        rx = 9 if im.shape[1] == 32 else 30
        e = ((xx - cx) / rx) ** 2 + ((yy - fy) / (rx * 0.35)) ** 2
        shade *= np.where(e < 1, 0.55 + 0.45 * e, 1)
    a3 = alb[..., :3].astype(float) * shade[..., None]
    alb[..., :3] = a3.astype(np.uint8)
    for fy, x0, y0, im, n, g in sorted(actors, key=lambda a: a[0]):
        h, w = im.shape[:2]
        m = im[..., 3] > 0
        sl = (slice(y0, y0 + h), slice(x0, x0 + w))
        alb[sl] = np.where(m[..., None], im, alb[sl])
        nrm[sl] = np.where(m[..., None], n, nrm[sl])
        if g is not None:
            emi[sl] = np.where(m[..., None], (im[..., :3] / 255.0) * g[..., None] * 1.4, emi[sl])
    # lanterns (emissive dots + point lights)
    lanterns = [(64, 58), (192, 58), (304, 58)]
    if day:
        lights = [((-0.4, 0.6, 0.7), (1.0, 0.95, 0.85), 0.9, False)]
        amb = (0.55, 0.56, 0.6)
    else:
        lights = [((x, y + 4, 26, 70), (1.0, 0.62, 0.3), 1.25, True) for x, y in lanterns]
        lights.append(((268, 200, 30, 80), (1.0, 0.45, 0.15), 1.6, True))       # the burning beast lights the yard
        lights.append(((-0.2, 0.7, 0.6), (0.35, 0.45, 0.8), 0.35, False))     # moon
        amb = (0.10, 0.12, 0.22)
    lit = Cm.light(alb, nrm, lights, ambient=amb, emission=emi).astype(float) / 255.0
    lit = lit[..., :3]
    if not day:
        for x, y in lanterns:
            d = np.sqrt((xx - x) ** 2 + ((yy - y) * 1.2) ** 2)
            body = d < 5
            lit[body] = (1.0, 0.75, 0.4)
            lit[(np.abs(xx - x) < 1) & (yy < y - 4) & (yy > y - 16)] = (0.15, 0.08, 0.05)
    # upscale, bloom, tilt-shift, vignette, slight colour grade
    S = 3
    big = Image.fromarray((np.clip(lit, 0, 1) * 255).astype(np.uint8)).resize((W * S, Hh * S), Image.NEAREST)
    arr = np.asarray(big).astype(float) / 255
    lum = arr.mean(-1)
    bright = np.clip((lum - 0.55) / 0.45, 0, 1)[..., None] * arr
    bl = np.asarray(Image.fromarray((bright * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(10 * S / 3))).astype(float) / 255
    bl2 = np.asarray(Image.fromarray((bright * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(28 * S / 3))).astype(float) / 255
    arr = arr + bl * 0.7 + bl2 * 0.5
    blurred = np.asarray(Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3.2))).astype(float) / 255
    yy2 = np.linspace(0, 1, Hh * S)[:, None, None]
    focus = np.clip(np.abs(yy2 - 0.6) / 0.35, 0, 1) ** 1.6
    arr = arr * (1 - focus) + blurred * focus
    Y, X = np.mgrid[0:Hh * S, 0:W * S]
    v = ((X / (W * S) - 0.5) ** 2 + (Y / (Hh * S) - 0.5) ** 2)
    arr *= (1 - 0.9 * v)[..., None]
    arr = arr ** 0.95
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, path)
    Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8)).save(p)
    return p


if __name__ == '__main__':
    import sys
    which = sys.argv[1:] or ['parts', 'crowd', 'walk', 'portraits', 'pairs', 'tiles', 'serpent', 'diorama', 'weapons', 'extras', 'haircolours', 'portrait_extras']
    for w in which:
        f = {'parts': parts_sheet, 'crowd': crowd, 'walk': walk_gif, 'portraits': portraits, 'pairs': sprite_and_portrait_pairs,
             'tiles': tiles_sheet, 'weapons': weapons_sheet, 'extras': extras_sheet, 'haircolours': hair_colours_sheet, 'portrait_extras': portrait_extras_sheet, 'serpent': serpent_sheet, 'diorama': lambda: (diorama(), diorama('hd2d_courtyard_day.png', True))}[w]
        print(w, f())
