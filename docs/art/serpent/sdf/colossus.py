"""Great Serpent, Colossus base (approved foundation E): head port, review 1.

Brings the legacy Serpent's head ideas onto the new SDF Colossus, in one depth-resolved
scene with the body:

  heads   lantern, blade, crown, maw, spade (original); the legacy ids blunt, viper,
          cobra, whip are kept as adapted versions for comparison
  eyes    one pair per head (legacy eyes_2); the 1/3/6-eye variants are not carried over
  mouth   jaw on a hinge, red mouth inside, upper/lower fangs, forked tongue
          (legacy 'mouth' layer: tongue slot 10, fang slot 11)

Every head part is placed in the head's own frame (x right, y up, z along the snout) and
scaled with the Colossus head scale, so the same head, eyes and mouth ride the rest coil and
the slither alike. Horns, spines, wings, patterns and materials come in later steps.

  python colossus.py                 # renders/heads/straight.png, rest.png, heads.png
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

# ---- head shapes ---------------------------------------------------------------------
# The legacy head ids are kept, but each is now adapted from a real snake rather than
# ported shape for shape: its skull, eyes, pupils, face marks and neck.
#   blunt  python / boa: broad rounded snout, heat pits along the lips, small eyes.
#   viper  pit viper: very wide triangular head, raised brow horns, a heat pit between
#          eye and nostril, long fangs, and the neck narrowing under the head.
#   cobra  a broad flat hood spread from the neck behind the head, round pupils.
#   whip   vine snake: long pointed upturned snout, big forward-set eyes with keyhole
#          pupils and sighting grooves, a slender neck.
# These are modular pieces on the one approved body and pose: no head brings a stance.
# Each ellipsoid: (centre, radii, blend) in head space (x right, y up, z along the snout),
# scaled with the Colossus head. 'jaw' moves with the hinge. 'eye' is the pair (x, y, z,
# radius); 'mouth_y'/'mouth_x' trace the lip line; 'tip' is the snout's front; 'fang' (x, z)
# where the upper fangs hang, 'fang_len' how far; 'neck' (thickness at the socket, length)
# slims the neck into the head; 'pupil' slit, round or keyhole.
HEADSPEC = {
    'blunt': dict(
        skull=((0, .3, .3), (6.0, 3.1, 5.4), .82),
        shapes=[((0, .1, 5.2), (5.0, 2.8, 5.6), .7), ((0, -.15, 9.2), (4.1, 2.1, 2.4), .6),
                ((4.2, -.5, -.3), (2.6, 2.4, 4.4), .58), ((-4.2, -.5, -.3), (2.6, 2.4, 4.4), .58),
                ((4.3, 1.85, 3.2), (1.6, 1.0, 3.0), .45), ((-4.3, 1.85, 3.2), (1.6, 1.0, 3.0), .45)],
        jaw=[((0, -2.2, -.3), (5.2, 1.6, 4.4), .33), ((0, -1.95, 5.6), (4.4, 1.3, 5.3), .25)],
        eye=(4.75, 1.55, 4.0, 1.35), mouth_y=-1.10, mouth_x=2.1, tip=11.4, fang=(2.0, 8.8), fang_len=.9,
        neck=(1.0, 0), pupil='slit', pits='lips'),
    'viper': dict(
        skull=((0, .2, -.5), (8.2, 2.9, 5.0), .8),
        shapes=[((0, 0, 4.0), (4.4, 2.3, 4.6), .6), ((0, -.1, 7.1), (2.8, 1.7, 2.0), .5),
                ((6.3, -.6, -1.8), (3.6, 2.9, 3.8), .6), ((-6.3, -.6, -1.8), (3.6, 2.9, 3.8), .6),
                ((4.6, 2.4, 2.6), (1.9, 1.35, 2.4), .35), ((-4.6, 2.4, 2.6), (1.9, 1.35, 2.4), .35)],
        horns=[((4.7, 2.9, 2.6), (5.3, 5.0, 2.1), .95, .2), ((-4.7, 2.9, 2.6), (-5.3, 5.0, 2.1), .95, .2)],
        jaw=[((0, -2.0, -.9), (7.0, 1.5, 4.2), .33), ((0, -1.7, 4.3), (3.8, 1.1, 4.2), .25)],
        eye=(5.0, 1.55, 3.2, 1.45), mouth_y=-1.05, mouth_x=2.0, tip=9.2, fang=(1.7, 6.8), fang_len=1.6,
        neck=(.62, 24), pupil='slit', pits='face', scale=1.15),
    # rebuilt from scratch: see COBRA below for the upper-neck piece and hood
    'cobra': dict(
        skull=((0, .45, 0), (5.0, 2.6, 5.2), .8),
        shapes=[((0, .15, 4.6), (4.0, 2.25, 4.4), .65), ((0, -.15, 7.9), (2.9, 1.7, 2.0), .55),
                ((3.6, -.5, -.6), (2.3, 2.2, 3.6), .55), ((-3.6, -.5, -.6), (2.3, 2.2, 3.6), .55),
                ((3.7, 1.55, 3.0), (1.5, .9, 2.4), .4), ((-3.7, 1.55, 3.0), (1.5, .9, 2.4), .4),
                ((0, 1.6, 1.0), (4.2, 1.6, 4.4), .7)],      # the broad flat crown plates
        jaw=[((0, -2.0, -.2), (4.3, 1.3, 4.0), .3), ((0, -1.75, 4.4), (3.3, 1.05, 4.3), .25)],
        eye=(4.05, 1.2, 3.9, 1.35), mouth_y=-1.05, mouth_x=1.8, tip=9.9, fang=(1.5, 7.6), fang_len=.9,
        neck=(1.0, 0), pupil='round', hood=True, scale=1.15),
    'whip': dict(
        skull=((0, .3, .2), (3.8, 2.6, 4.8), .75),
        shapes=[((0, .15, 5.8), (2.6, 1.9, 6.2), .6), ((0, .05, 11.4), (1.4, 1.05, 3.0), .5),
                ((2.4, -.3, -.3), (1.7, 1.9, 3.2), .5), ((-2.4, -.3, -.3), (1.7, 1.9, 3.2), .5),
                ((2.9, 1.5, 3.0), (1.1, .8, 2.2), .35), ((-2.9, 1.5, 3.0), (1.1, .8, 2.2), .35)],
        horns=[((0, .15, 13.2), (0, .75, 16.0), .8, .22)],     # the long upturned snout tip
        jaw=[((0, -1.5, -.2), (3.2, 1.0, 3.8), .28), ((0, -1.35, 6.0), (2.3, .8, 6.4), .22)],
        eye=(3.0, 1.25, 3.7, 1.6), mouth_y=-.9, mouth_x=1.3, tip=15.0, fang=(1.1, 11.0), fang_len=.7,
        neck=(.74, 28), pupil='keyhole', grooves=True),
}


# ---- original heads ----------------------------------------------------------------------
# Five heads designed for the Great Serpent itself, not taken from any real snake or from
# the legacy set. Each is built straight on first (see straight_spine) and is a modular
# piece on the one approved body.
#   lantern  tall domed cranium and a short face, big low eyes: an old, knowing beast
#   blade    a long flat arrowhead with swept cheek blades and a ridge down the brow
#   crown    a broad skull ringed at the back with a crown of short swept spikes
#   maw      a short, deep, heavy face: overhanging brow, jowls and tusk fangs that show shut
#   spade    a wide flat shovel of a head, eyes raised on turrets on top
ORIGINAL = {
    'lantern': dict(
        skull=((0, 1.0, 0), (5.6, 4.4, 5.2), .85),
        shapes=[((0, -.2, 5.0), (3.9, 2.4, 4.0), .7), ((0, -.5, 7.8), (2.8, 1.7, 1.8), .55),
                ((3.9, -.6, 0), (2.4, 2.4, 3.8), .6), ((-3.9, -.6, 0), (2.4, 2.4, 3.8), .6),
                ((0, 2.6, 2.6), (4.6, 2.4, 3.0), .8)],
        jaw=[((0, -2.3, 0), (4.6, 1.5, 4.0), .3), ((0, -2.1, 4.6), (3.4, 1.1, 4.0), .25)],
        eye=(3.85, .55, 4.7, 1.55), mouth_y=-1.35, mouth_x=1.8, tip=9.6, fang=(1.5, 7.4), fang_len=.8,
        neck=(1.0, 0), pupil='round', scale=1.35),
    'blade': dict(
        skull=((0, .1, .5), (5.2, 2.2, 6.0), .75),
        shapes=[((0, 0, 6.5), (3.4, 1.7, 6.0), .6), ((0, -.1, 11.8), (1.6, 1.1, 2.4), .5),
                ((3.2, -.3, 1.0), (2.2, 1.6, 4.2), .5), ((-3.2, -.3, 1.0), (2.2, 1.6, 4.2), .5)],
        horns=[((4.0, 0, 4.2), (8.2, -.3, -4.8), 1.3, .3), ((-4.0, 0, 4.2), (-8.2, -.3, -4.8), 1.3, .3),
               ((0, 1.9, 8.0), (0, 2.3, -2.6), .7, .55)],
        jaw=[((0, -1.7, .5), (4.6, 1.1, 5.0), .3), ((0, -1.5, 6.8), (3.0, .9, 5.6), .22)],
        eye=(3.55, 1.0, 4.6, 1.3), mouth_y=-.9, mouth_x=1.6, tip=14.0, fang=(1.3, 10.6), fang_len=1.1,
        neck=(.8, 22), pupil='slit', scale=1.3),
    'crown': dict(
        skull=((0, .4, 0), (6.2, 3.2, 5.4), .82),
        shapes=[((0, .1, 5.0), (4.4, 2.5, 4.8), .66), ((0, -.1, 8.6), (3.2, 1.9, 2.2), .55),
                ((4.3, -.4, -.4), (2.7, 2.5, 4.0), .58), ((-4.3, -.4, -.4), (2.7, 2.5, 4.0), .58)],
        horns=[((-2.60, -2.08, -2.4), (-4.90, -5.72, -7.8), 1.0, .16),
               ((-4.71, -0.71, -2.4), (-8.88, -2.49, -7.8), 1.0, .16),
               ((-5.12, 1.14, -2.4), (-9.65, 1.87, -7.8), 1.0, .16),
               ((-3.68, 2.79, -2.4), (-6.93, 5.76, -7.8), 1.0, .16),
               ((3.68, 2.79, -2.4), (6.93, 5.76, -7.8), 1.0, .16),
               ((5.12, 1.14, -2.4), (9.65, 1.87, -7.8), 1.0, .16),
               ((4.71, -0.71, -2.4), (8.88, -2.49, -7.8), 1.0, .16),
               ((2.60, -2.08, -2.4), (4.90, -5.72, -7.8), 1.0, .16),
               ((0, 3.5, -1.6), (0, 8.4, -7.0), 1.15, .18)],
        jaw=[((0, -2.2, -.3), (5.1, 1.6, 4.2), .33), ((0, -1.95, 5.2), (4.0, 1.25, 4.8), .25)],
        eye=(4.8, 1.5, 3.6, 1.45), mouth_y=-1.1, mouth_x=2.0, tip=10.8, fang=(1.8, 8.2), fang_len=1.0,
        neck=(1.0, 0), pupil='slit', scale=1.35),
    'maw': dict(
        skull=((0, .6, -.3), (6.4, 3.6, 5.0), .82),
        shapes=[((0, 0, 4.2), (4.8, 3.0, 3.8), .7), ((0, -.3, 6.9), (3.8, 2.3, 1.8), .6),
                ((5.0, -1.6, -.6), (2.6, 2.6, 4.0), .6), ((-5.0, -1.6, -.6), (2.6, 2.6, 4.0), .6),
                ((3.6, 2.6, 2.4), (2.6, 1.4, 2.6), .5), ((-3.6, 2.6, 2.4), (2.6, 1.4, 2.6), .5)],
        jaw=[((0, -3.0, -.4), (6.0, 2.3, 4.4), .35), ((0, -2.6, 4.0), (4.6, 1.9, 3.8), .3)],
        eye=(4.25, 1.35, 3.5, 1.2), mouth_y=-1.5, mouth_x=2.4, tip=8.7, fang=(2.5, 5.8), fang_len=2.0,
        neck=(1.0, 0), pupil='slit', scale=1.4),
    'spade': dict(
        skull=((0, 0, 0), (6.4, 2.4, 5.4), .8),
        shapes=[((0, -.3, 5.4), (5.8, 1.7, 5.4), .7), ((0, -.5, 9.6), (5.0, 1.3, 2.0), .6),
                ((3.2, 1.5, 2.6), (1.9, 1.4, 2.0), .5), ((-3.2, 1.5, 2.6), (1.9, 1.4, 2.0), .5)],
        jaw=[((0, -1.8, 0), (6.0, 1.1, 4.6), .3), ((0, -1.6, 5.4), (5.4, .9, 5.0), .22)],
        eye=(3.2, 2.45, 2.7, 1.3), mouth_y=-1.0, mouth_x=3.0, tip=11.6, fang=(2.6, 9.0), fang_len=.9,
        neck=(1.0, 0), pupil='keyhole', scale=1.4),
}
HEADSPEC.update(ORIGINAL)
LEGACY_ADAPTED = ('blunt', 'viper', 'cobra', 'whip')
HEADS = tuple(ORIGINAL) + ('blunt', 'viper', 'whip', 'cobra')


def eye_layout(head):
    """The head's pair of eyes (x, y, z, radius) in head space. The legacy one, three and
    six eye layouts are left out of the 3D Serpent by request."""
    ex, ey, ez, er = HEADSPEC[head]['eye']
    return [(ex, ey, ez, er), (-ex, ey, ez, er)]


def rest_spine(head='blunt'):
    """The approved Colossus rest coil. Heads are modular pieces: every head sits on this
    same body and pose; none brings its own stance."""
    return F.PROFILES[BASE][2]


def straight_spine(lift=0.0):
    """The Colossus laid out dead straight along the ground, head toward +z: the design
    view for building head and neck pieces straight on before they ride a pose. With
    `lift`, the last `lift` units of neck stand straight up, head on top (for the cobra)."""
    _, _, data = F.PROFILES[BASE]
    q, r, arc, _, _ = F.make_spine(data)
    L = arc[-1]; s = np.linspace(0, L, 40)
    rr = np.interp(s, arc, r)
    ground = L - lift
    pts = []
    for si, ri in zip(s, rr):
        base = .86 * ri + .12
        if si <= ground:
            pts.append((0, base, si - L * .62, ri))
        else:
            pts.append((0, base + (si - ground), ground - L * .62 + ri * .4, ri))
    return pts


def slim_neck(spine, factor, length):
    """Thin the neck into the head over its last `length` units (pit vipers and vine
    snakes have a narrow neck under a wider head)."""
    if factor >= 1 or not length:
        return spine
    p = np.array(spine, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[:, :3], axis=0), axis=1))]
    back = d[-1] - d
    p[:, 3] *= 1 - (1 - factor) * np.clip(1 - back / length, 0, 1) ** 1.5
    return [tuple(v) for v in p]


# ---- cobra: head + upper-neck piece ----------------------------------------------------
# A cobra's hood is a tall rounded shield, two to three head-lengths long, standing on an
# upright neck under a level head. So the cobra piece owns the top of the neck: it re-bends
# the last NECK_JOIN units of whatever spine it is given into a straight column that rises
# under the head, lifting the head COBRA_LIFT higher than the body put it. The rest of the
# body is untouched, so it stays a modular piece. When the head is carried low (the
# slither) there is no room to rear: the neck is left alone and the hood folds down.
NECK_JOIN, COBRA_LIFT = 64.0, 12.0
# Hood outline, built straight on in head units: (distance down the neck from the top
# edge, half-width). Narrow where it leaves the back of the head, swelling to its widest
# a third of the way down, then a long taper into the throat.
HOOD = [(0, 3.6), (1.2, 6.0), (3, 8.2), (5.5, 9.9), (8, 10.5), (10.5, 10.2), (13, 9.1), (15.5, 7.5),
        (18, 5.7), (20.5, 4.1), (22.5, 3.0)]
HOOD_TOP = 2.2          # top edge, above the socket
HOOD_CUP = 26           # degrees the hood's edges curl forward


def raise_neck(spine, hs):
    """Cobra upper neck: lift the head and stand the neck straight up under it, long enough
    to carry the hood. Returns the new control points and how far the hood can spread."""
    q, r, arc, _, tan = F.make_spine(spine)
    S = q[-1]
    spread = float(np.clip((S[1] - 16) / 18, 0, 1))
    if spread < .5:
        return spine, spread
    up = np.array([0., 1., 0.])
    top = S + up * COBRA_LIFT
    column = (HOOD[-1][0] - HOOD_TOP) * hs + 4.0           # the hood's length of upright neck
    B = top - up * column
    cut = arc[-1] - NECK_JOIN
    j = int(np.searchsorted(arc, cut))
    P0, T0 = q[j], tan[j]
    L = np.linalg.norm(B - P0)
    P1, P2 = P0 + T0 * L * .4, B - up * L * .45
    t = np.linspace(0, 1, 16)[1:, None]
    bez = (1 - t) ** 3 * P0 + 3 * (1 - t) ** 2 * t * P1 + 3 * (1 - t) * t ** 2 * P2 + t ** 3 * B
    col = B + up * (np.linspace(0, 1, 10)[1:, None] * column)
    new = np.vstack([bez, col])
    rr = np.interp(np.linspace(cut, arc[-1], len(new) + 1)[1:], arc, r)
    keep = [tuple(np.r_[q[i], r[i]]) for i in range(0, j + 1, 2)]
    return keep + [tuple(np.r_[p_, ri]) for p_, ri in zip(new, rr)], spread


def model(spine=None, head='lantern', jaw_open=0.0, tongue=0.0):
    """One Colossus: body from `spine` (control points, tail -> neck socket; default the
    approved rest coil), the chosen head, jaw angle (degrees) and tongue reach
    (0 in, 1 fully out)."""
    name, hs, _ = F.PROFILES[BASE]
    sp = HEADSPEC[head]
    body = slim_neck(spine if spine is not None else rest_spine(head), *sp['neck'])
    spread = 0.0
    if sp.get('hood'):
        body, spread = raise_neck(body, hs * sp.get('scale', 1.0))
    F.PROFILES['_colossus'] = (name, hs, body)
    m = F.model('_colossus')
    keep = [i for i, o in enumerate(m['owners']) if o == 'body']
    prim = [m['pr'][i] for i in keep]; owners = ['body'] * len(prim)
    root, M = m['head_root'], m['head_frame']
    hs = hs * sp.get('scale', 1.0)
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

    # The head's own frame carried back down the neck without twisting (each step turns it
    # only as far as the neck bends). Neck pieces are built straight on in this frame, as if
    # the neck ran straight back from a head seen face-on, and so bend with the neck onto
    # any pose. The neck's belly is set from it too, so the pale underside meets the chin.
    q, arc, bell = m['q'], m['arc'], m['bell'].copy()
    k = hs / 1.46
    nX, nY = {}, {}
    Xp, Yp = M[:, 0], M[:, 1]
    for i in range(len(q) - 1, -1, -1):
        d = (arc[-1] - arc[i]) / k
        if d > 48:
            break
        T = m['tan'][i]
        Xp = unit(Xp - T * np.dot(Xp, T)); Yp = unit(np.cross(T, Xp))
        if np.dot(Yp, M[:, 1]) < 0 and d < 1: Yp = -Yp
        nX[i], nY[i] = Xp, Yp
        t = float(np.clip((48 - d) / 16, 0, 1))          # ease into the body's own belly
        bell[i] = unit((1 - t) * bell[i] + t * -Yp)
    m['bell'] = bell

    hood_frame = None
    if sp.get('hood') and spread >= .5:
        # The hood, built straight on: a thin sheet in the head's own left-right and the
        # neck's straight-down direction, standing just behind the head. Each level is a
        # left and a right wing, turned so the outer edges curl forward like a real hood,
        # blended into one smooth cupped shield through which the neck runs.
        X = M[:, 0]; D = unit(np.array([0., -1., 0.]) - X * -X[1]); N = unit(np.cross(D, X))
        f = (spread - .5) * 2
        O = root + D * -HOOD_TOP * hs - N * .4 * hs
        hood_frame = (O, X, D, N)
        vv, ww = zip(*HOOD)
        for v in np.arange(0, vv[-1] + .01, .9):
            w = np.interp(v, vv, ww) * (.55 + .45 * f)
            for side in (-1, 1):
                a_ = np.deg2rad(HOOD_CUP) * side
                ax = unit(X * np.cos(a_) + N * np.sin(a_))         # wing turned forward
                nz = unit(np.cross(D, ax)) * side
                C = O + D * v * hs + ax * side * w * .5 * hs
                put(dict(kind=0, a=C, b=np.array([w * .56, 1.3, .55]) * hs, blend=1.1 * hs,
                         hasx=1, X=np.column_stack([ax, D, nz * side]), c=C), 'hood')
    elif sp.get('hood'):
        # head carried low: the hood folds down to a slight flare of the neck
        for i, p in enumerate(prim):
            d = (arc[-1] - arc[i]) / k
            if d > 30 or i not in nX:
                continue
            w = math.sin(math.pi * d / 30) * .5
            p['X'] = np.r_[nX[i], nY[i], [0, 0, 0]]
            p['r1'] *= 1 + w; p['r2'] *= 1 + w
            p['c'] = [p['c'][0] / (1 + w), 0, 0]

    c, rr, bl = sp['skull']; ell(c, rr, 'head', bl)
    for c, rr, bl in sp['shapes']:
        ell(c, rr, 'head', bl)
    for p0, p1, r0, r1 in sp.get('horns', []):
        cone(p0, p1, r0, r1, 'head', blend=.5)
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
        cone((s * fx, my + .25, fz), (s * fx * .92, my - .1 - sp['fang_len'] - 1.1 * min(1, jaw_open / 30), fz + .35), .55, .14, 'fang')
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

    out = dict(m); out.update(pr=prim, owners=owners, head_scale=hs, head=head, eyes=eyes_l, hinge=hinge, jaw=J, spec=sp, hood=hood_frame)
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
    marks = mouth | nostril
    if sp.get('pits') == 'lips':     # python: a row of heat pits along the upper lip
        for zi in (3.2, 5.4, 7.6, 9.6):
            marks |= hd & (np.abs(z - zi) < .5) & (np.abs(y - (my + .75)) < .4) & (np.abs(x) > .55 * sp['shapes'][0][1][0])
    if sp.get('pits') == 'face':     # pit viper: the heat pit between eye and nostril
        ex, ey, ez, er = sp['eye']
        marks |= hd & (np.abs(z - (ez + 2.6)) < .75) & (np.abs(y - (ey - .9)) < .5) & (np.abs(x) > ex * .62)
    if sp.get('grooves'):            # vine snake: sighting grooves from the eyes to the snout
        ex, ey, ez, er = sp['eye']
        gz = (z > ez + er) & (z < sp['tip'] - 3)
        gy = ey - .15 - (z - ez) * .06
        marks |= hd & gz & (np.abs(y - gy) < .3) & (np.abs(x) < ex * .75) & (np.abs(x) > .35)
    col[marks] = F.SKIN[0]
    hood = cov & (owner == 'hood')
    if hood.any() and m.get('hood') is not None:
        # Hood markings: the pale front with dark bands across the throat, and the
        # spectacle on the back, two dark rings joined by a curve, pale inside.
        O, X, D, N = m['hood']
        rel = pp[hood] - O
        u, v = rel @ X / hs, rel @ D / hs
        facing = c['normal'][hood] @ N
        t = tone[hood]
        hc = F.SKIN[t].copy()
        vv, ww = zip(*HOOD)
        wmax = max(ww)
        front = facing > .1
        hc[front] = F.BELLY[t[front]]
        band = front & (((v > 7.0) & (v < 8.4)) | ((v > 9.6) & (v < 10.4)) | ((v > 11.6) & (v < 12.2))) & (np.abs(u) < 3.6)
        hc[band] = F.SKIN[np.maximum(1, t[band] - 1)]
        back = facing < -.1
        cx, cy, R = wmax * .4, 6.0, wmax * .22
        dist = np.minimum(np.hypot(np.abs(u) - cx, v - cy), 99)
        ring = back & (np.abs(dist - R) < .55)
        inner = back & (dist < R - .55)
        bridge = back & (np.abs(np.hypot(u, (v - cy) * 1.4) - (cx - R * .1)) < .45) & (v > cy + R * .4)
        hc[inner] = F.BELLY[np.clip(t[inner], 1, 5)]
        hc[ring | bridge] = F.SKIN[0]
        col[hood] = hc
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
        kind = sp['pupil']
        if kind == 'slit':
            pupil = (np.abs(side) < .22) & (front > .3) & (np.abs(up) < .85)
        elif kind == 'round':
            pupil = (side ** 2 + up ** 2 < .2) & (front > .3)
        else:   # keyhole: a horizontal bar with a round notch, like a vine snake's
            pupil = (front > .3) & (((np.abs(up + .05) < .2) & (np.abs(side) < .7)) | (side ** 2 + (up + .1) ** 2 < .1))
        cc[pupil] = PUPIL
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
    crops = {'battle': (40, 30, 150, 140), 'side': (24, 30, 150, 130)}
    def check(im, tag):
        bb = im.getbbox(); assert bb[0] > 0 and bb[1] > 0 and bb[2] < F.W and bb[3] < F.H, (tag, bb)
    # design view: each head piece built straight on, on a straight neck, before the coil
    cells, labels = [], []
    for h in HEADS:
        m = model(straight_spine(40 if HEADSPEC[h].get('hood') else 0), head=h)
        F.W, F.H, F.PIVOT = 240, 192, (120, 60)
        cells.append(render(m, 0).crop((70, 50, 170, 150))); labels.append(f'{h}  straight, head-on')
        F.W, F.H, F.PIVOT = 520, 150, (260, 120)
        cells.append(render(m, -90).crop((40, 60, 200, 140))); labels.append(f'{h}  straight, side')
    _grid(cells, labels, 2, out / 'straight.png')
    F.W, F.H, F.PIVOT = 240, 192, (120, 138)
    cells, labels = [], []
    for h in HEADS:
        for view in ('battle', 'side'):
            im = render(model(head=h), view); check(im, (h, view, 'rest'))
            cells.append(im.crop((20, 30, 220, 176))); labels.append(f'{h}  {view}  rest')
    _grid(cells, labels, 2, out / 'rest.png')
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
