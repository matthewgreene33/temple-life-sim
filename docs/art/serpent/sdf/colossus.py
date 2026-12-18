"""Great Serpent, Colossus base (approved foundation E): head port, review 1.

Brings the legacy Serpent's head ideas onto the new SDF Colossus, in one depth-resolved
scene with the body:

  heads   blunt, viper, cobra, whip   (legacy ids from beast_snake.py HEADS)
  eyes    one pair per head (legacy eyes_2); the 1/3/6-eye variants are not carried over
  mouth   jaw on a hinge, red mouth inside, upper/lower fangs, forked tongue
          (legacy 'mouth' layer: tongue slot 10, fang slot 11)

Every head part is placed in the head's own frame (x right, y up, z along the snout) and
scaled with the Colossus head scale, so the same head, eyes and mouth ride the rest coil and
the slither alike. Horns, spines, wings, patterns and materials come in later steps.

  python colossus.py                 # review sheet in renders/heads/heads.png
"""
import sys, math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
import foundations as F

unit = F.unit
BASE = 'E'
HEADS = ('blunt', 'viper', 'cobra', 'whip')

# ---- head shapes ---------------------------------------------------------------------
# Each ellipsoid: (centre, radii, blend). 'skull' is the cranium the extra eyes sit on;
# 'jaw' moves with the hinge. 'eye' is the main pair: (x, y, z, radius). 'mouth_y' and
# 'mouth_from' trace the lip line; 'tip' is the snout's front; 'fang' (x, z) is where
# the upper fangs hang. Blunt is the approved neutral Colossus head unchanged.
HEADSPEC = {
    'blunt': dict(
        skull=((0, .3, .5), (6.05, 3.2, 5.25), .82),
        shapes=[((0, .2, 4.9), (4.65, 2.8, 5.5), .66), ((0, -.10, 8.65), (3.5, 2.05, 2.6), .6),
                ((4.0, -.25, -.15), (2.85, 2.6, 4.4), .58), ((-4.0, -.25, -.15), (2.85, 2.6, 4.4), .58),
                ((4.5, 2.05, 2.9), (1.85, 1.22, 3.15), .45), ((-4.5, 2.05, 2.9), (1.85, 1.22, 3.15), .45)],
        jaw=[((0, -2.2, -.25), (5.1, 1.60, 4.25), .33), ((0, -1.94, 5.5), (4.05, 1.25, 5.15), .25)],
        eye=(5.05, 1.65, 4.25, 1.65), mouth_y=-1.10, mouth_x=2.1, tip=11.0, fang=(1.9, 8.4)),
    # broad triangular skull: swollen venom-gland cheeks, heavy brow plates, short snout
    'viper': dict(
        skull=((0, .25, -.2), (7.4, 3.0, 5.0), .8),
        shapes=[((0, .1, 4.3), (4.3, 2.5, 4.6), .62), ((0, -.15, 7.5), (2.9, 1.8, 2.3), .55),
                ((5.7, -.5, -1.4), (3.4, 2.9, 3.9), .6), ((-5.7, -.5, -1.4), (3.4, 2.9, 3.9), .6),
                ((4.7, 2.0, 2.3), (2.3, 1.15, 2.7), .4), ((-4.7, 2.0, 2.3), (2.3, 1.15, 2.7), .4)],
        jaw=[((0, -2.0, -.7), (6.6, 1.55, 4.3), .33), ((0, -1.75, 4.6), (3.9, 1.15, 4.4), .25)],
        eye=(5.1, 1.5, 3.4, 1.55), mouth_y=-1.05, mouth_x=2.0, tip=9.8, fang=(1.8, 7.6)),
    # smaller rounded head carried on a flared hood (the hood ribs are built on the neck)
    'cobra': dict(
        skull=((0, .3, .2), (5.1, 3.0, 4.9), .8),
        shapes=[((0, .1, 4.3), (3.9, 2.45, 4.6), .62), ((0, -.1, 7.7), (2.9, 1.8, 2.2), .55),
                ((3.5, -.3, -.4), (2.4, 2.3, 3.6), .55), ((-3.5, -.3, -.4), (2.4, 2.3, 3.6), .55),
                ((3.8, 1.85, 2.6), (1.5, 1.0, 2.6), .4), ((-3.8, 1.85, 2.6), (1.5, 1.0, 2.6), .4)],
        jaw=[((0, -2.0, -.2), (4.4, 1.4, 4.0), .3), ((0, -1.8, 4.5), (3.4, 1.1, 4.4), .25)],
        eye=(4.2, 1.45, 3.5, 1.45), mouth_y=-1.05, mouth_x=1.8, tip=9.9, fang=(1.5, 7.4), hood=True),
    # long narrow head with a drawn-out muzzle
    'whip': dict(
        skull=((0, .3, .4), (3.9, 2.7, 5.2), .75),
        shapes=[((0, .1, 5.9), (2.9, 2.1, 6.1), .6), ((0, -.1, 11.0), (2.0, 1.45, 2.6), .5),
                ((2.6, -.3, -.2), (1.8, 2.0, 3.4), .5), ((-2.6, -.3, -.2), (1.8, 2.0, 3.4), .5),
                ((3.0, 1.6, 3.0), (1.2, .9, 2.4), .35), ((-3.0, 1.6, 3.0), (1.2, .9, 2.4), .35)],
        jaw=[((0, -1.7, -.2), (3.4, 1.1, 4.0), .28), ((0, -1.5, 6.1), (2.6, .9, 5.8), .22)],
        eye=(3.35, 1.35, 3.4, 1.3), mouth_y=-.95, mouth_x=1.4, tip=13.4, fang=(1.2, 10.4)),
}


def eye_layout(head):
    """The head's pair of eyes (x, y, z, radius) in head space. The legacy one, three and
    six eye layouts are left out of the 3D Serpent by request."""
    ex, ey, ez, er = HEADSPEC[head]['eye']
    return [(ex, ey, ez, er), (-ex, ey, ez, er)]


def rest_spine():
    return F.PROFILES[BASE][2]


def model(spine=None, head='blunt', jaw_open=0.0, tongue=0.0):
    """One Colossus: body from `spine` (control points, tail -> neck socket; default the
    approved rest coil), the chosen head, jaw angle (degrees) and tongue reach
    (0 in, 1 fully out)."""
    name, hs, _ = F.PROFILES[BASE]
    F.PROFILES['_colossus'] = (name, hs, spine if spine is not None else rest_spine())
    m = F.model('_colossus')
    keep = [i for i, o in enumerate(m['owners']) if o == 'body']
    prim = [m['pr'][i] for i in keep]; owners = ['body'] * len(prim)
    root, M = m['head_root'], m['head_frame']
    sp = HEADSPEC[head]

    def put(p, who): prim.append(p); owners.append(who)
    def world(p): return root + M @ (np.asarray(p, float) * hs)
    hinge = np.array([0., sp['mouth_y'] - .6, -2.0])
    a = np.deg2rad(jaw_open)
    J = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    def onjaw(c): return hinge + J @ (np.asarray(c, float) - hinge)

    def ell(c, r, who, blend, jaw=False):
        c = np.asarray(c, float); X = M
        if jaw: c = onjaw(c); X = M @ J
        C = world(c); put(dict(kind=0, a=C, b=np.asarray(r) * hs, blend=blend, hasx=1, X=X, c=C), who)

    def cone(p0, p1, r0, r1, who, jaw=False, blend=0.0):
        if jaw: p0, p1 = onjaw(p0), onjaw(p1)
        put(dict(kind=1, a=world(p0), b=world(p1), r1=r0 * hs, r2=r1 * hs, blend=blend), who)

    if sp.get('hood'):
        # Cobra hood: elongated neck ribs spread sideways a few units behind the head,
        # wide side to side and thin back to belly, so it fans out whatever the neck does.
        q, r, arc, bell, tan = m['q'], m['r'], m['arc'], m['bell'], m['tan']
        end = arc[-1]
        for i in range(len(q)):
            d = end - arc[i]
            if d > 30 * hs / 1.46 or d < 1.5:
                continue
            w = math.sin(math.pi * min(1, d / (30 * hs / 1.46))) ** .8
            # a cobra spreads its hood when it rears; laid along the ground it folds away
            w *= float(np.clip((q[i, 1] - .86 * r[i]) / 12, .15, 1))
            # spread level with the ground, across the neck, whichever way the neck turns
            T = tan[i]; X = np.cross(T, [0., 1., 0.])
            X = unit(X) if np.linalg.norm(X) > .2 else unit(np.cross(T, bell[i]))
            B = unit(np.cross(X, T))
            if np.dot(B, bell[i]) < 0: B = -B
            C = q[i] - B * r[i] * .15
            put(dict(kind=0, a=C, b=np.array([r[i] * (1 + 1.45 * w), r[i] * .55, 2.6]), blend=.6,
                     hasx=1, X=np.column_stack([X, B, T]), c=C), 'hood')

    c, rr, bl = sp['skull']; ell(c, rr, 'head', bl)
    for c, rr, bl in sp['shapes']:
        ell(c, rr, 'head', bl)
    for c, rr, bl in sp['jaw']:
        ell(c, rr, 'jaw', bl, jaw=True)

    my, tip = sp['mouth_y'], sp['tip']
    # red inside of the mouth: tucked between the jaws, it shows only as they part
    if jaw_open > 2:
        half = np.array([[1, 0, 0], [0, np.cos(a / 2), -np.sin(a / 2)], [0, np.sin(a / 2), np.cos(a / 2)]])
        mc = hinge + half @ (np.array([0., my - .55, tip * .42]) - hinge)
        mr = (sp['jaw'][1][1][0] * .82, .9 + .9 * min(1, jaw_open / 30), tip * .42)
        C = world(mc); put(dict(kind=0, a=C, b=np.asarray(mr) * hs, blend=0, hasx=1, X=M @ half, c=C), 'mouth')
    # fangs: upper pair hangs from the snout, its tips just showing at the lip when shut;
    # the lower pair rises from the chin and shows only with the jaw open
    fx, fz = sp['fang']
    for s in (-1, 1):
        cone((s * fx, my + .25, fz), (s * fx * .92, my - 1.0 - 1.1 * min(1, jaw_open / 30), fz + .35), .55, .14, 'fang')
        if jaw_open > 8:
            cone((s * fx * .8, my - 1.0, fz - 1.4), (s * fx * .8, my + .35, fz - 1.2), .45, .1, 'fang', jaw=True)
    # forked tongue, out of the notch at the front of the mouth
    if tongue > .05:
        t0 = np.array([0, my - .45, tip - 1.6]); reach = 7.5 * tongue
        t1 = t0 + np.array([0, -.35 * tongue, reach])
        cone(t0, t1, .62, .48, 'tongue')
        for s in (-1, 1):
            cone(t1, t1 + np.array([s * 1.1, -.3, 2.1]), .44, .26, 'tongue')

    eyes_l = eye_layout(head)
    for k, (x, y, z, er) in enumerate(eyes_l):
        ell((x, y, z), (er, er * .98, er * 1.2), f'eye{k}', 0)

    out = dict(m); out.update(pr=prim, owners=owners, head=head, eyes=eyes_l, hinge=hinge, jaw=J, spec=sp)
    return out


IRIS, IRIS_DK, PUPIL, SHINE = [193, 152, 62], [128, 92, 42], [18, 21, 16], [224, 199, 120]
MOUTH_RED = F.ramp('2a0f12 4a1a1e 6e2a2c 8e3b3a a2504a b8645a')
FANG = F.ramp('5a5446 8e8670 b4ab8e d2c9a8 e6dfc2 f3eed8')
TONGUE = F.ramp('2a0d14 4c1424 74203a 962c48 b03c58 c85870')


def paint(m, c):
    """Body by the approved painter; then the head's own lip line, nostrils and chin, the
    red mouth, ivory fangs, the tongue and every eye."""
    im = np.array(F.paint(dict(m, owners=['body' if o == 'body' else ('head' if o in ('head', 'jaw') else 'x')
                                          for o in m['owners']]), c))
    cov, pp = c['cov'], c['pp']
    owner = np.array(m['owners'] + ['x'])[np.where(cov, c['pid'], len(m['owners']))]
    tone = np.clip(np.floor(c['light'] * 5).astype(int) + 1, 1, 5)
    sp, hs, M, root = m['spec'], m['head_scale'], m['head_frame'], m['head_root']
    lp = (pp - root) @ M / hs; x, y, z = np.moveaxis(lp, -1, 0)
    hd = cov & np.isin(owner, ['head', 'jaw'])
    col = im[..., :3]
    col[hd] = F.SKIN[tone[hd]]
    my, tip = sp['mouth_y'], sp['tip']
    chin = hd & ((owner == 'jaw') | (y < my - .65))
    col[chin] = F.BELLY[tone[chin]]
    mouth = hd & (z > -.8) & (np.abs(y - (my - .04 * (z - 3))) < .46) & ((np.abs(x) > sp['mouth_x']) | (z > tip - 2.7))
    nostril = hd & (z > tip - 1.9) & (y > .6) & (y < 1.45) & (np.abs(x) > .45 * sp['shapes'][1][1][0]) & (np.abs(x) < .75 * sp['shapes'][1][1][0])
    col[mouth | nostril] = F.SKIN[0]
    hood = cov & (owner == 'hood')
    col[hood] = F.SKIN[tone[hood]]
    for who, ramp in (('mouth', MOUTH_RED), ('fang', FANG), ('tongue', TONGUE)):
        k = cov & (owner == who)
        col[k] = ramp[np.clip(tone[k] + (1 if who == 'fang' else 0), 0, 5)]
    # eyes: lid band on top, iris, a vertical slit facing out from the skull, a catchlight
    skull_c = np.array(sp['skull'][0])
    for k, (ex, ey, ez, er) in enumerate(m['eyes']):
        e = cov & (owner == f'eye{k}')
        if not e.any():
            continue
        g = unit(np.array([ex, ey, ez]) - skull_c + np.array([0, 0, 2.5]))   # where it looks
        across = np.cross([0., 1., 0.], g)
        across = unit(across) if np.linalg.norm(across) > .3 else np.array([1., 0., 0.])
        rel = (lp[e] - np.array([ex, ey, ez])) / er
        front = rel @ g; side = rel @ across; up = rel[:, 1]
        cc = np.tile(np.array(IRIS, np.uint8), (len(rel), 1))
        cc[up < -.15] = IRIS_DK
        cc[(up > .25) & (front > .35) & (side * np.sign(ex or 1) < .1)] = SHINE
        cc[(np.abs(side) < .22) & (front > .3) & (np.abs(up) < .85)] = PUPIL
        cc[(up > .72) | (up < -.86)] = F.SKIN[1]
        col[e] = cc
    # dark outline on the hide only; eyes, fangs and the tongue keep their own colours
    edge = (c['border'] | c['crease']) & np.isin(owner, ['body', 'head', 'jaw', 'hood'])
    col[edge] = F.SKIN[0]
    im[..., :3] = col
    return Image.fromarray(im, 'RGBA')


def render(m, view, size=None):
    if size:
        F.W, F.H, F.PIVOT = size
    return paint(m, F.capture(m, F.VIEWS[view] if isinstance(view, str) else view))


def review(out):
    """Head review sheets at the approved camera, 3x nearest-neighbour of native pixels."""
    out.mkdir(parents=True, exist_ok=True)
    F.W, F.H, F.PIVOT = 240, 192, (120, 138)
    crops = {'battle': (48, 52, 138, 136), 'side': (36, 48, 140, 124)}
    def check(im, tag):
        bb = im.getbbox(); assert bb[0] > 0 and bb[1] > 0 and bb[2] < F.W and bb[3] < F.H, (tag, bb)
    cells, labels = [], []
    for h in HEADS:
        for view in ('battle', 'side'):
            for jaw, tg, st in ((0, 0, 'shut'), (32, .9, 'open + tongue')):
                im = render(model(head=h, jaw_open=jaw, tongue=tg), view); check(im, (h, view, st))
                cells.append(im.crop(crops[view]))
                labels.append(f'{h}  {view}  {st}')
                print('head', h, view, st, flush=True)
    _grid(cells, labels, 4, out / 'heads.png')


def _grid(cells, labels, cols, path, zoom=3):
    w = max(c.width for c in cells); h = max(c.height for c in cells); lab = 18
    rows = (len(cells) + cols - 1) // cols
    img = Image.new('RGB', (w * zoom * cols, (h * zoom + lab) * rows), F.BG); d = ImageDraw.Draw(img)
    for i, t in enumerate(cells):
        x0, y0 = (i % cols) * w * zoom, (i // cols) * (h * zoom + lab)
        d.text((x0 + 6, y0 + 3), labels[i], fill='#e2dfcf')
        big = t.resize((t.width * zoom, t.height * zoom), Image.NEAREST); img.paste(big, (x0, y0 + lab), big)
    img.save(path)


if __name__ == '__main__':
    review(ROOT / 'renders' / 'heads')
