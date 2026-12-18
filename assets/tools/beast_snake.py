"""Great Beast base body: SERPENT (great-beasts.md §2a, §5).

Three coils piled on each other, with the tail tip trailing out of the bottom coil.

Layers (back to front), all on one 96x96 canvas per frame. Following the talk, the
game stacks whichever of these the beast has; each is recoloured by its own palette row:
  body        grey-index base (scale texture baked into shading)
  belly       decoration: pale ventral plates      (stackable, own palette)
  stripes     decoration: dorsal bands             (stackable, own palette)
  spots       decoration: leopard spots            (stackable, stripes palette)
  spines_*    part: spines down the neck, in a style ("Spined")
  horn_*      part: one horn, in a style            ("Horned")
  horns_*     part: a pair of horns, in a style     (Antlered is always branch)
  mouth       organics: tongue and fangs (slots 10, 11), so stone and gold beasts look alive
  eyes_1/2/3/6  one layer per head and count, shared by all eye palettes.
Run with --eyes-only to refresh all eye sheets and their normals after adjusting the eyes.
Optional parts are only hidden by the body, never by each other.
Idle (4 frames: neck sway + tongue flick) in 4 facings, plus normal maps.
"""
import json, math, os
import numpy as np
from PIL import Image
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb, C, E, S, K
V = lambda *a: np.array(a, float)

# Frames are wide so a serpent moving sideways can stretch out to its full length.
W, H = 176, 112
PIVOT = (88, 92)   # room below the feet for coils that come towards the camera
SCALE = 1.4
OUT = os.path.join(os.path.dirname(__file__), '..', 'generated', 'beasts', 'serpent')
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180}
NF = 6          # frames per animation row (cols in the sheet)
ANIMS = ('idle', 'move', 'bite', 'crush')
HEADS = ('blunt', 'viper', 'cobra', 'whip')
PATTERN_SETS = {
    'belly': ('belly_plates', 'belly_plain', 'belly_wide', 'belly_checker'),
    'stripes': ('stripes_bands', 'stripes_dorsal', 'stripes_diamond', 'stripes_rings', 'stripes_zigzag'),
    'spots': ('spots_blotch', 'spots_dots', 'spots_rosette', 'spots_speckle'),
}
DECALS = tuple(L for v in PATTERN_SETS.values() for L in v)
EYE_COUNTS = ('eyes_1', 'eyes_2', 'eyes_3', 'eyes_6')
# Horn and spine styles. A beast's word gives the count (Horned is one horn, a pair comes from
# extras that add two) and its seed rolls the style; Antlered is always 'branch'. A new style
# is one name here and one shape in model().
HORN_STYLES = ('swept', 'straight', 'hooked', 'ram', 'branch')
SPINE_STYLES = ('crest', 'fin', 'quills', 'row', 'frill')
WING_STYLES = ('feather', 'bat', 'insect', 'finwing')
WING_LAYERS = tuple(f'wings_{st}' for st in WING_STYLES)
HORN_LAYERS = tuple(f'{n}_{st}' for n in ('horn', 'horns') for st in HORN_STYLES)
SPINE_LAYERS = tuple(f'spines_{st}' for st in SPINE_STYLES)
HEAD_PARTS = HORN_LAYERS + ('mouth',) + EYE_COUNTS

# ---- materials you can see -------------------------------------------------------------
# A material shows in two ways. Its SURFACE is what a hide made of it is built from (rock
# slabs, bark, plates of metal); each surface also has CRACKS, which the hide's own dark
# shades fill, or another material's colours when that one "fills" (ice in the cracks of a
# stone serpent, lava, moss, gold). Its OVERLAYS are how it shows on any hide it isn't the
# hide of: frost crusts the top and hangs icicles, smoke rises, sparks jump. So any mix works
# from one rule: the hide's surface + every material's overlays + the best filler in the
# cracks. A new material is one entry here and one in palettes.py; a new surface or overlay
# is one function in model() and its name below.
SURFACES = ('stone', 'bark', 'metal', 'ice', 'bone', 'jade', 'rot')
BODY_OVERLAYS = ('ovl_frost', 'ovl_moss', 'ovl_gilt', 'ovl_inlay', 'ovl_veins', 'ovl_eyes', 'ovl_eyes_few')   # painted on
SOLID_OVERLAYS = ('ovl_rocks', 'ovl_ribs', 'ovl_boils', 'ovl_icicles')               # stuck on
AIR_OVERLAYS = ('ovl_smoke', 'ovl_sparks')                                          # around it
HEAD_OVERLAYS = ('ovl_frost', 'ovl_moss', 'ovl_gilt', 'ovl_veins', 'ovl_eyes', 'ovl_eyes_few')
MATERIALS = {
    # material: surface it makes as a hide, overlays it adds, and whether it fills cracks
    'stone':    dict(surface='stone', overlays=['ovl_rocks'], fills=False),
    'thicket':  dict(surface='bark', overlays=['ovl_moss'], fills=True),
    'golden':   dict(surface='metal', overlays=['ovl_gilt'], fills=True),
    'bronze':   dict(surface='metal', overlays=['ovl_gilt'], fills=True),
    'frost':    dict(surface='ice', overlays=['ovl_frost', 'ovl_icicles'], fills=True),
    'bone':     dict(surface='bone', overlays=['ovl_ribs'], fills=False),
    'jade':     dict(surface='jade', overlays=['ovl_inlay'], fills=True),
    'plague':   dict(surface='rot', overlays=['ovl_boils'], fills=True),
    'burning':  dict(surface='', overlays=['flames'], fills=True),
    'darkness': dict(surface='', overlays=['ovl_smoke'], fills=True),
    'ink':      dict(surface='', overlays=['ovl_smoke'], fills=True),
    'mist':     dict(surface='', overlays=['ovl_smoke'], fills=True),
    'thunder':  dict(surface='', overlays=['ovl_sparks'], fills=True),
    'vampire':  dict(surface='', overlays=['ovl_veins'], fills=True),
    'ghost':    dict(surface='', overlays=[], fills=True),     # shows by being see-through
    # eyes all over as the hide; as a mark on another hide, a few eyes open among its scales.
    # The eyes use the beast's own eye style.
    'thousand_eye': dict(surface='', overlays=['ovl_eyes'], mark_overlays=['ovl_eyes_few'], fills=False),
}

BODY_SURF = tuple(f'surf_{x}' for x in SURFACES)
BODY_CRACKS = tuple(f'cracks_{x}' for x in SURFACES)
HEAD_LOOKS = tuple(f'surf_{x}' for x in SURFACES) + tuple(f'cracks_{x}' for x in SURFACES) + HEAD_OVERLAYS
# back to front: body, its surface, patterns, cracks and overlays, flames, spines, the air
# around it, then each head with its own surface, cracks, overlays and parts
ORDER = (['body', *BODY_SURF, *DECALS, *BODY_CRACKS, *BODY_OVERLAYS, *SOLID_OVERLAYS, 'flames', *SPINE_LAYERS, *WING_LAYERS,
          *AIR_OVERLAYS] + ['head_' + h for h in HEADS] + [f'{x}__{h}' for h in HEADS for x in HEAD_LOOKS]
         + [f'{part}__{h}' for h in HEADS for part in HEAD_PARTS])
PAINTED = set(BODY_SURF) | set(DECALS) | set(BODY_CRACKS) | set(BODY_OVERLAYS) | {'ovl_smoke'} | \
    {f'{x}__{h}' for h in HEADS for x in HEAD_LOOKS}
EYES = tuple(f'{e}__{h}' for h in HEADS for e in EYE_COUNTS)
# optional parts are alternatives: each is hidden only by the body, and a head's parts by that head
CUT_BY = {L: ['body'] for L in ORDER[1:]}
for h in HEADS:
    for part in HEAD_PARTS:
        CUT_BY[f'{part}__{h}'] = ['body', 'head_' + h]
TAIL_N = 12      # spine points in the tail, before the coils
COIL_N = 50      # ... in the coils
TURNS = 2.6


def pose(anim, f):
    """Where the shared body is in one frame. Every layer is built on this same spine,
    so one pose animates every serpent, whatever its parts and colours."""
    t = f / NF
    ph = 2 * math.pi * t
    P = dict(sway=math.sin(ph), bob=0.0, head=V(0, 0, 0), tilt=0.0, breath=math.sin(ph) * 0.05,
             flick=0.0, gape=0.0, coil_shift=0.0, surge=0.0)
    if anim == 'idle':
        # a slow figure-eight with the head, the coils breathing, the tongue out twice
        P['sway'] = math.sin(ph)
        P['bob'] = math.sin(2 * ph) * 0.8
        P['flick'] = (0.0, 0.0, 1.0, 0.6, 0.0, 0.0)[f]
    elif anim == 'move':
        # slither: the coils open into an S along the ground and a wave runs down it
        P['sway'] = math.sin(ph) * 0.6
        P['bob'] = math.sin(2 * ph) * 0.5
        P['flick'] = (0.0, 0.0, 0.0, 0.8, 0.0, 0.0)[f]
    elif anim == 'crush':
        # crushing coils: the body rears and surges forward, the coils swell and squeeze
        P['sway'] = (0.0, 0.0, 0.2, 0.0, -0.2, 0.0)[f]
        P['head'] = (V(0, 5, -4), V(0, 11, -7), V(0, 4, 5), V(0, -12, 12), V(0, -8, 9), V(0, 0, 1))[f]
        P['tilt'] = (-0.1, -0.35, 0.3, 0.9, 0.6, 0.1)[f]
        P['gape'] = (0.0, 0.15, 0.45, 0.35, 0.15, 0.0)[f]
        P['breath'] = (0.12, 0.25, 0.0, -0.22, -0.12, 0.03)[f]
        P['coil_shift'] = (0.0, -2.0, 1.5, 4.5, 3.0, 0.8)[f]
        P['surge'] = (0.0, -3.0, 3.0, 8.0, 5.0, 1.0)[f]
    else:
        # bite: draw back, hold, lunge with jaws open, recoil, settle
        P['sway'] = (0.0, -0.3, -0.2, 0.0, 0.2, 0.1)[f]
        P['head'] = (V(0, 2.5, -5), V(0, 4.0, -8), V(0, -2, 6), V(0, -7, 15), V(0, -3, 7), V(0, 1, -2))[f]
        P['tilt'] = (-0.15, -0.3, 0.25, 0.55, 0.3, 0.0)[f]
        P['gape'] = (0.1, 0.45, 0.85, 1.0, 0.55, 0.15)[f]
        P['breath'] = (0.06, 0.09, 0.0, -0.03, 0.0, 0.03)[f]
        P['coil_shift'] = (0.0, -0.6, 0.6, 1.4, 0.8, 0.2)[f]
    return P


def slither(P, p, side=False):
    """The moving body: the same spine points as the coiled one, laid out evenly along a wide
    S-curve on the ground that is about as long as the coils, so the serpent keeps its
    length when it moves. A wave travels down it, then the same raised neck."""
    n = TAIL_N + COIL_N
    if side:
        # seen from the side the S-curve's width points at the camera, so the serpent
        # stretches out long along the ground instead and the wave shows as low humps
        Z0, Z1, lam, wide, humps = -52.0, 30.0, 30.0, 7.0, 2.6
    else:
        Z0, Z1, lam, wide, humps = -33.0, 8.0, 22.0, 22.0, 1.8
    zs = np.linspace(Z0, Z1, 1200)
    t = (zs - Z0) / (Z1 - Z0)
    # wide in the middle, narrowing to the tail and to where the neck lifts
    amp = wide * np.clip(t * 3.0, 0.3, 1.0) * np.clip((1 - t) * 3.5, 0.35, 1.0)
    w = (zs - Z0) / lam * 2 * math.pi - p
    xs = amp * np.sin(w)
    curve = np.stack([xs, np.zeros_like(xs), zs], 1)
    arc = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(curve, axis=0), axis=1))])
    pts = []
    for i in range(n):
        u = i / (n - 1)
        a_ = u * arc[-1]
        j = min(np.searchsorted(arc, a_), len(zs) - 1)
        x, z = xs[j], zs[j]
        # the body lifts in low humps where it pushes off, so the wave reads from the side too
        hump = humps * max(0.0, math.sin(w[j] + math.pi / 2)) ** 2 * min(1.0, u * 4)
        rad = 0.6 + 2.9 * min(1.0, u / 0.2) ** 1.2 if u < 0.2 else 3.5 + 1.7 * min(1.0, (u - 0.2) * 2.5)
        pts.append((V(x, rad * 0.85 + hump, z), rad))
    p0 = pts[-1][0]
    p1 = p0 + V(0, 0, 6)
    p2 = V(p0[0] * 0.5, 9, p0[2] + 8)
    p3 = V(0, 17 + P['bob'], p0[2] + 13)
    n2 = 20
    for i in range(1, n2 + 1):
        t_ = i / n2
        q = ((1 - t_) ** 3) * p0 + 3 * ((1 - t_) ** 2) * t_ * p1 + 3 * (1 - t_) * t_ * t_ * p2 + t_ ** 3 * p3
        q = q + V(P['sway'] * 2.0 * t_ * t_, 0, 0)
        pts.append((q, 5.4 - 1.6 * t_))
    return pts


def spine(anim, frame, facing='down'):
    P = pose(anim, frame)
    sway = P['sway']
    p = 2 * math.pi * frame / NF
    if anim == 'move':
        return slither(P, p, side=facing in ('left', 'right')), P
    pts = []
    # The tail tip trails out of the bottom coil towards the front right, then the body
    # winds 2.6 times inward and upward, each coil resting on the one below.
    a0 = 1.0
    r0 = 19.0
    for i in range(TAIL_N):
        t = i / TAIL_N
        # the tail finishes the bottom coil: it wraps on round the outside of it and
        # tapers to a tip, so the bottom ring reads as whole from every side
        a = a0 - 3.4 * (1 - t)
        r = r0 + 1.5 + 2.2 * (1 - t) ** 1.5
        curl = 0.0
        rad = 0.6 + 2.9 * t ** 1.2
        pts.append((V((r + curl) * math.cos(a), rad * 0.85, (r + curl) * math.sin(a) * 0.8 - 2), rad))
    for i in range(COIL_N):
        t = i / (COIL_N - 1)
        a = a0 + t * TURNS * 2 * math.pi
        r = r0 - 10.0 * t
        rad = (3.5 + 1.7 * min(1.0, t * 2.5)) * (1 + P['breath'] * math.sin(t * 9 + p))
        lift = 5.3 * t * TURNS
        r = r + P['coil_shift'] * t
        pts.append((V(r * math.cos(a), rad * 0.85 + lift, r * math.sin(a) * 0.8 - 2 + P['surge'] * t), rad))
    p0 = pts[-1][0]
    p1 = p0 + (pts[-1][0] - pts[-2][0]) / np.linalg.norm(pts[-1][0] - pts[-2][0]) * 8
    p2 = V(-7, 30, -3 + P['surge']) + P['head'] * 0.45
    p3 = V(0, 41 + P['bob'], 3 + P['surge']) + P['head']
    n2 = 20
    for i in range(1, n2 + 1):
        t = i / n2
        q = ((1 - t) ** 3) * p0 + 3 * ((1 - t) ** 2) * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
        q = q + V(sway * 3.0 * t * t, 0, 0)
        pts.append((q, 5.4 - 1.6 * t))
    return pts, P


def model(anim, frame, facing='down'):
    pts, P = spine(anim, frame, facing)
    sway = P['sway']
    centres = np.array([q for q, r in pts])
    s_param = np.linspace(0, 1, len(pts))
    # ventral direction per spine point: down on the ground, forward when raised
    ventral = []
    for i, (q, r) in enumerate(pts):
        nxt = pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0]
        tang = nxt / (np.linalg.norm(nxt) + 1e-6)
        down = V(0, -1, 0)
        v = down - tang * (down @ tang)
        if np.linalg.norm(v) < 0.3:
            v = V(0, 0, 1)
        if i >= TAIL_N + COIL_N:   # raised neck: belly faces forward
            v = v * 0.2 + V(0, 0, 1) * 0.8
        ventral.append(v / np.linalg.norm(v))
    ventral = np.array(ventral)
    tangents = np.array([(lambda d: d / (np.linalg.norm(d) + 1e-6))(pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0])
                         for i in range(len(pts))])

    def frame_at(p):
        """Body coordinates of surface points: s along the body (0 tail, 1 head),
        theta around it (0 on top of the back, +-pi on the belly). Patterns use
        these, so they ride along with the body when it moves."""
        d = ((p[:, None, :] - centres[None]) ** 2).sum(-1)
        k = d.argmin(1)
        rel = p - centres[k]
        rel /= np.linalg.norm(rel, axis=1, keepdims=True) + 1e-6
        v = ventral[k]
        tang = tangents[k]
        side = np.cross(tang, v)
        theta = np.arctan2((rel * side).sum(1), -(rel * v).sum(1))
        return k, s_param[k], theta

    def scales(p, n, li):
        k, s, th = frame_at(p)
        a = s * 140
        b = th * 4
        dia = np.sin(a + b) * np.sin(a - b)
        return li * (1 - 0.12 * (dia > 0.3))

    def tri(x):
        return 2 * np.abs(2 * (x - np.floor(x + 0.5))) - 1

    def hash2(a, b):
        return np.modf(np.sin(a * 12.9898 + b * 78.233) * 43758.5453)[0] % 1.0

    BELLY_EDGE = 2.2   # |theta| beyond this is the belly
    def pat(fn):
        def run(p, n, li):
            k, s, th = frame_at(p)
            keep, dark = fn(s, th)
            out = np.where(dark, li * 0.84, li)
            return np.where(keep, out, -1.0)
        return run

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
    derive = {L: ('body', pat(fn)) for L, fn in PATTERNS.items()}

    prims = {L: [] for L in ORDER}
    for i in range(len(pts) - 1):
        (a, ra), (b, rb) = pts[i], pts[i + 1]
        prims['body'].append(C('body', a, b, ra, rb, blend=0.6, shade=scales))

    # ---- heads: four shapes, each its own layer, each with its own spots for parts
    neck_end = pts[-1][0]
    hc = neck_end + V(sway * 0.6, 2.2, 3.4)
    fwd = V(0, -0.42 - P['tilt'], 1); fwd /= np.linalg.norm(fwd)
    gape = P['gape']

    def at(x, y, z):
        # a point on the skull, offset from the head's centre
        return hc + V(x, y, z)

    def fz(x, y, z):
        # a point along the snout, which tips down with the head
        return hc + fwd * z + V(x, y, 0)

    def lighter(p, n, li):
        return 15.0 + 0 * li   # jaw and chin: the lightest hide shade

    HEADSPEC = {
        'blunt': dict(shapes=[(at(0, 0, 0), (6.0, 4.0, 7.2)), (fz(0, -0.3, 5.6), (4.3, 2.8, 4.8)),
                              (at(3.0, 2.0, 1.6), (2.0, 1.3, 3.0)), (at(-3.0, 2.0, 1.6), (2.0, 1.3, 3.0))],
                      eye=(4.1, 1.5, 3.2, 1.35), horn=(0, 3.4, 0.6), horns=(2.6, 2.6, -0.5), tip=10.2, fang=(1.8, 8.0)),
        'viper': dict(shapes=[(at(0, 0, -0.6), (7.8, 3.6, 6.4)), (fz(0, -0.4, 5.2), (4.4, 2.5, 4.6)),
                              (at(4.9, -0.6, -1.4), (3.2, 2.8, 3.8)), (at(-4.9, -0.6, -1.4), (3.2, 2.8, 3.8)),
                              (at(3.9, 2.1, 2.2), (2.4, 1.1, 2.6)), (at(-3.9, 2.1, 2.2), (2.4, 1.1, 2.6))],
                      eye=(4.7, 1.4, 2.6, 1.3), horn=(0, 3.0, 0.4), horns=(3.5, 2.4, -1.2), tip=9.6, fang=(2.1, 7.6)),
        'cobra': dict(shapes=[(at(0, 0, 0), (5.2, 3.6, 6.4)), (fz(0, -0.3, 5.0), (3.8, 2.5, 4.2)),
                              (hc + V(0, -5.5, -4.6), (10.5, 8.0, 1.8)), (hc + V(0, -9.0, -4.0), (7.0, 5.5, 2.0))],
                      eye=(3.6, 1.4, 3.2, 1.25), horn=(0, 3.2, 0.4), horns=(2.4, 2.6, -0.6), tip=9.4, fang=(1.6, 7.4)),
        'whip': dict(shapes=[(at(0, 0, 0.5), (4.0, 3.2, 7.0)), (fz(0, -0.4, 7.2), (2.6, 2.0, 5.6))],
                     eye=(3.0, 1.5, 2.8, 1.15), horn=(0, 3.0, 0.0), horns=(2.0, 2.4, -1.0), tip=12.6, fang=(1.2, 10.2)),
    }
    eye_specs = {}
    def rx(t):
        c, s_ = math.cos(t), math.sin(t)
        return np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])

    # The mouth opens like a real one: the upper jaw tips up a little and the lower jaw
    # swings down a lot, both turning on a hinge at the back of the skull. A positive
    # angle tips a shape's front downward.
    up_a, lo_a = -gape * 0.28, gape * 0.85
    R_up, R_lo, R_mid = rx(up_a), rx(lo_a), rx((up_a + lo_a) * 0.5)

    for h, sp in HEADSPEC.items():
        HL = 'head_' + h
        hinge = hc - fwd * 1.2 + V(0, -1.6, 0)

        def swing(pt, R, hinge=hinge):
            return hinge + R @ (pt - hinge)

        for k, (c, r) in enumerate(sp['shapes']):
            if k == 1:   # the snout is the upper jaw
                prims[HL].append(E(HL, c, V(*r), blend=1.6, shade=scales, xform=R_up, center=hinge))
            else:
                prims[HL].append(E(HL, c, V(*r), blend=1.6, shade=scales))
        snout_c, snout_r = sp['shapes'][1]
        # the lower jaw: a flatter copy of the snout tucked under it, pale underneath
        jaw_c = snout_c + V(0, -snout_r[1] * 0.75, -0.6)
        prims[HL].append(E(HL, jaw_c, V(snout_r[0] * 0.92, snout_r[1] * 0.6, snout_r[2] * 1.05),
                           blend=1.0, shade=lighter, xform=R_lo, center=hinge))
        # horns: one in the middle or a pair, in each style. Each is a chain of tapering
        # cones; 'ram' curls round beside the head and 'branch' grows tines off its beam.
        def chain(L, pts_, r0, r1):
            n = len(pts_) - 1
            for k in range(n):
                prims[L].append(C(L, pts_[k], pts_[k + 1], r0 + (r1 - r0) * k / n, r0 + (r1 - r0) * (k + 1) / n))
        hx, hy, hz = sp['horn']
        b0 = at(hx, hy, hz)
        one = {
            'swept':    ([b0, b0 + V(0, 3.6, -1.8), b0 + V(0, 5.2, -5.4)], 1.7, 0.25),
            'straight': ([b0, b0 + V(0, 3.0, 0.9), b0 + V(0, 6.0, 1.8)], 1.6, 0.2),
            'hooked':   ([b0, b0 + V(0, 2.8, 0.2), b0 + V(0, 4.4, 1.6), b0 + V(0, 4.6, 3.2)], 1.8, 0.25),
            'ram':      ([b0, b0 + V(0, 2.6, -1.6), b0 + V(0, 3.2, -4.0), b0 + V(0, 1.6, -5.4), b0 + V(0, -0.2, -4.6)], 1.6, 0.4),
            'branch':   ([b0, b0 + V(0, 3.4, -1.2), b0 + V(0, 6.2, -2.8)], 1.2, 0.3),
        }
        for st, (ps, r0, r1) in one.items():
            L = f'horn_{st}__{h}'
            ps = [b0 + (q - b0) * 1.35 for q in ps]   # a lone horn reads bigger than one of a pair
            r0 *= 1.15
            chain(L, ps, r0, r1)
            if st == 'branch':
                for k, (dv, ln) in enumerate([(V(0, 1.0, 1.4), 2.2), (V(0, 1.6, 0.6), 2.0)]):
                    q = ps[0] + (ps[2] - ps[0]) * (0.45 + 0.3 * k)
                    prims[L].append(C(L, q, q + dv / np.linalg.norm(dv) * ln, 0.7, 0.2))
        px, py, pz = sp['horns']
        for sx in (1, -1):
            b1 = at(sx * px, py, pz)
            pair = {
                'swept':    ([b1, b1 + V(sx * 1.6, 3.2, -3.2), b1 + V(sx * 2.2, 4.6, -7.2)], 1.3, 0.25),
                'straight': ([b1, b1 + V(sx * 0.8, 2.4, 0.2), b1 + V(sx * 1.4, 4.8, 0.4)], 1.3, 0.2),
                'hooked':   ([b1, b1 + V(sx * 2.2, 1.8, -0.6), b1 + V(sx * 3.4, 3.6, 0.2), b1 + V(sx * 3.0, 4.8, 1.6)], 1.3, 0.25),
                'ram':      ([b1 + V(sx * (0.4 + 0.5 * k), 2.2 * math.sin(a_), -2.4 + 2.4 * math.cos(a_) - 0.3 * k)
                              * 1.0 for k, a_ in enumerate(np.linspace(-0.4, 4.2, 8))], 1.4, 0.45),
                'branch':   ([b1, b1 + V(sx * 1.8, 3.0, -1.6), b1 + V(sx * 2.8, 6.0, -3.2)], 1.0, 0.3),
            }
            for st, (ps, r0, r1) in pair.items():
                L = f'horns_{st}__{h}'
                if st == 'ram':   # the curl starts at the skull and winds out and down
                    ps = [b1] + [b1 + (q - ps[0]) for q in ps[1:]]
                chain(L, ps, r0, r1)
                if st == 'branch':
                    for k, dv in enumerate([V(sx * 0.4, 1.2, 1.2), V(sx * 0.6, 1.4, 0.2), V(sx * 1.0, 0.8, -1.0)]):
                        q = ps[0] + (ps[2] - ps[0]) * (0.35 + 0.25 * k)
                        prims[L].append(C(L, q, q + dv / np.linalg.norm(dv) * 2.0, 0.6, 0.18))
        # mouth: a red inside that sits between the jaws, hidden while they're shut and
        # showing more as they part, so it never pops in; the tongue; and fangs
        ML = 'mouth__' + h
        if gape > 0.02:
            prims[ML].append(E(ML, snout_c + V(0, -snout_r[1] * 0.45, -0.4),
                               V(snout_r[0] * 0.78, snout_r[1] * 0.55, snout_r[2] * 0.9),
                               fixed=10, xform=R_mid, center=hinge))
        tl = 4.5 * P['flick']
        tip = swing(fz(0, -1.6, sp['tip'] - 0.6), rx((up_a + lo_a) * 0.5))
        tdir = R_mid @ fwd
        if tl > 0.5:
            fork = tip + tdir * tl
            prims[ML] += [C(ML, tip, fork, 0.45, 0.35, fixed=10),
                          C(ML, fork, fork + V(0.9, -0.3, 1.6), 0.3, 0.2, fixed=10),
                          C(ML, fork, fork + V(-0.9, -0.3, 1.6), 0.3, 0.2, fixed=10)]
        # fangs ride the jaws: upper ones hang from the snout, lower ones rise from the chin,
        # both tucked inside when shut
        fx_, fang_z = sp['fang']
        dn = V(0, -1, 0)
        for sx in (1, -1):
            f0 = fz(sx * fx_, -snout_r[1] * 0.55, fang_z)
            prims[ML].append(C(ML, swing(f0, R_up), swing(f0 + dn * (0.9 + gape * 1.6), R_up),
                               0.45 + gape * 0.1, 0.14, fixed=11))
            if gape > 0.2:
                c0 = jaw_c + V(sx * fx_ * 0.8, snout_r[1] * 0.3, snout_r[2] * 0.6)
                prims[ML].append(C(ML, swing(c0, R_lo), swing(c0 - dn * gape * 1.4, R_lo), 0.34, 0.12, fixed=11))
        eye_specs[h] = sp['eye']

    # spines (optional part), in each style, down the back of the neck and the top coil:
    # a crest of spikes, a webbed fin, long splayed quills, a short row of studs that runs
    # further down the coils, or a frill fanned out round the neck behind the head
    top = len(pts) - 1
    for i in range(TAIL_N + COIL_N - 18, top):
        q, r = pts[i]
        d = -ventral[i]
        t_ = pts[min(i + 1, top)][0] - pts[max(i - 1, 0)][0]
        t_ = t_ / (np.linalg.norm(t_) + 1e-9)
        side = np.cross(t_, d); side = side / (np.linalg.norm(side) + 1e-9)
        crest = i >= TAIL_N + COIL_N - 10
        if crest and (i - top) % 2 == 0 and i < top:
            prims['spines_crest'].append(C('spines_crest', q + d * (r * 0.6), q + d * (r + 4.6), 1.45, 0.2))
        if crest and i < top - 1:
            hgt = 2.6 + 1.6 * abs(math.sin(i * 0.9))   # scalloped edge between the rays
            prims['spines_fin'].append(C('spines_fin', q + d * (r * 0.6), q + d * (r + hgt), 0.9, 0.55))
            if (i - top) % 2 == 0:
                prims['spines_fin'].append(C('spines_fin', q + d * (r * 0.6), q + d * (r + hgt + 1.4), 0.5, 0.15))
        if crest and i < top - 1:
            for sgn in (1, -1):
                tip = q + (d * 0.85 + side * sgn * 0.5 - t_ * 0.35) * (r + 6.0)
                prims['spines_quills'].append(C('spines_quills', q + d * (r * 0.5), tip, 0.55, 0.1))
        if (i - top) % 2 == 0 and i < top:
            prims['spines_row'].append(C('spines_row', q + d * (r * 0.7), q + d * (r + 2.8), 1.45, 0.4))
    # the frill: rays fanned round the neck just behind the head
    q, r = pts[top - 3]
    t_ = pts[top][0] - pts[top - 5][0]; t_ = t_ / np.linalg.norm(t_)
    d = -ventral[top - 3]
    side = np.cross(t_, d); side = side / np.linalg.norm(side)
    for a_ in np.linspace(-2.0, 2.0, 13):   # a wide collar, rays close enough to read as webbed
        ray = d * math.cos(a_) + side * math.sin(a_)
        prims['spines_frill'].append(C('spines_frill', q + ray * r * 0.5, q + ray * (r + 6.0 + 1.0 * math.cos(a_ * 3)) - t_ * 1.6, 1.1, 0.45))

    # wings (optional part), a pair on the sides of the neck just above the coils. Spines run
    # down the middle of the back, so a serpent can have both without them fighting. They beat
    # slowly while it idles, faster as it moves, and spread wide when it strikes.
    wi = TAIL_N + COIL_N + 2
    q, r = pts[wi]
    t_ = pts[wi + 2][0] - pts[wi - 2][0]; t_ = t_ / (np.linalg.norm(t_) + 1e-9)
    up_w = -ventral[wi]
    side_w = np.cross(t_, up_w); side_w = side_w / (np.linalg.norm(side_w) + 1e-9)
    ph_w = 2 * math.pi * frame / NF
    if anim == 'idle':
        flap = 0.85 + 0.3 * math.sin(ph_w)
    elif anim == 'move':
        flap = 0.75 + 0.5 * math.sin(2 * ph_w)
    else:
        flap = 1.15 + 0.15 * math.sin(ph_w)
    # wings rise against the world's up and sweep toward the tail level with the ground,
    # whatever angle the neck is at
    back = -t_ * np.array([1.0, 0.0, 1.0]); back = back / (np.linalg.norm(back) + 1e-9)
    up_w = V(0, 1, 0)
    side_w = np.cross(back, up_w); side_w = side_w / (np.linalg.norm(side_w) + 1e-9)
    for sx in (1, -1):
        root = q + side_w * sx * r * 0.8 + up_w * r * 0.3
        S_ = 1.7   # wings read at game size only when big
        out_ = side_w * sx * math.cos(flap) * 0.7 + up_w * math.sin(flap) + back * 0.15
        out_ = out_ / np.linalg.norm(out_)
        def fan(L, n, a0, a1, lens, r0, r1, start=None):
            for k in range(n):
                b = a0 + (a1 - a0) * k / max(n - 1, 1)
                dv = out_ * math.cos(b) + back * math.sin(b)
                o = root if start is None else start
                prims[L].append(C(L, o, o + dv * lens[k % len(lens)] * S_, r0, r1))
        # feathered: a fan of long flight feathers, longest at the front
        fan('wings_feather', 11, -0.3, 1.5, [11.0, 10.8, 10.4, 10.0, 9.4, 8.8, 8.2, 7.6, 7.0, 6.4, 5.8], 1.7, 0.8)
        # bat: an arm out to the wrist, finger bones fanning back, membrane filling between
        wrist = root + (out_ * 6.5 + up_w * 1.2) * S_
        prims['wings_bat'].append(C('wings_bat', root, wrist, 1.4, 0.9))
        for k, b in enumerate(np.linspace(-0.1, 1.6, 4)):
            dv = out_ * math.cos(b) + back * math.sin(b) - up_w * 0.25
            tip = wrist + dv * (6.0 - k * 0.8) * S_
            prims['wings_bat'].append(C('wings_bat', wrist, tip, 0.8, 0.3))
            for m in range(1, 9):   # the membrane: thin spokes from the body side to each finger
                prims['wings_bat'].append(C('wings_bat', root + back * (k * 1.2 * S_), wrist + (tip - wrist) * (m / 9.0), 1.1, 0.9))
        # insect: two long thin blades, the hind one shorter, lifted on a faster beat
        for k, (b, ln) in enumerate([(0.25, 12.0), (0.85, 9.0)]):
            dv = out_ * math.cos(b) + back * math.sin(b)
            mid = root + dv * ln * 0.45 * S_
            prims['wings_insect'].append(C('wings_insect', root, mid, 0.7, 2.6))
            prims['wings_insect'].append(C('wings_insect', mid, root + dv * ln * S_, 2.6, 0.5))
        # fin-wings: small webbed fins, like a flying fish
        fan('wings_finwing', 9, -0.2, 1.5, [6.5, 6.2, 5.8, 5.4, 5.0, 4.6, 4.2, 3.8, 3.4], 1.3, 0.8)

    # flames (a material mark): tongues of fire that sway and flicker as a loop, hot pale
    # yellow at the root fading through orange to deep red at the tips, with wisps that break
    # off and rise. Drawn in a fire palette over whatever the hide is made of.
    def dither(p):
        q = np.floor(p * 0.9)
        return np.modf(np.sin(q @ V(12.9898, 78.233, 37.719)) * 43758.5453)[0] % 1.0

    def flame_shade(p, n, li, base=None, up=None, h=1.0):
        u = np.clip(((p - base) @ up) / h, 0, 1)
        u = u + (dither(p) - 0.5) * 0.12
        band = np.digitize(u, (0.16, 0.36, 0.58, 0.8))
        return 12.0 + band + 0.0 * li          # slots 2 (pale core) .. 6 (deep red)
    ph = 2 * math.pi * frame / NF
    for j, i in enumerate(range(TAIL_N + 3, len(pts) - 3, 2)):
        q, r = pts[i]
        d = -ventral[i]
        up = d * 0.45 + V(0, 0.55, 0)
        up /= np.linalg.norm(up)
        tang = pts[i + 1][0] - pts[i - 1][0]
        side = np.cross(up, tang)
        side /= max(np.linalg.norm(side), 1e-6)
        big = j % 2 == 0
        h = (14.0 if big else 9.0) * (0.7 + 0.3 * math.sin(2 * ph + j * 2.4))
        base = q + d * (r * 0.75)
        sh = lambda p, n, li, b=base, u_=up, hh=h: flame_shade(p, n, li, b, u_, hh)
        prev, r0 = base, (3.2 if big else 2.3)
        for k in range(1, 6):
            t = k / 5
            wave = math.sin(ph + j * 1.3 - t * 3.6) * (2.4 if big else 1.6) * t
            pt = base + up * (h * t) + side * wave + V(0, 0, -0.9 * t * t)
            prims['flames'].append(C('flames', prev, pt, r0 * (1.08 - (k - 1) / 5), r0 * (1.08 - k / 5) + 0.08,
                                     blend=0.8, shade=sh))
            prev = pt
        # a wisp that breaks off the tip, rises and shrinks away through the loop
        rise = (frame / NF + j * 0.37) % 1.0
        wr = (0.95 if big else 0.7) * (1.0 - rise)
        if wr > 0.3:
            wp = prev + up * (1.2 + rise * 5.5) + side * math.sin(ph + j) * 1.0
            prims['flames'].append(S('flames', wp, wr, fixed=4 if rise < 0.5 else 5))
    # ---- surfaces, cracks and overlays (see MATERIALS) ------------------------------
    radii = np.array([r for q, r in pts])
    arc = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(centres, axis=0), axis=1))])

    def body_uv(p):
        """Smooth body coordinates in world units: along the body, around it, 0."""
        k, s_, th = frame_at(p)
        u = arc[k] + ((p - centres[k]) * tangents[k]).sum(1)
        return np.stack([u, th * radii[k], np.zeros_like(u)], 1), th

    def head_uv(p):
        q = p - hc
        return q, np.zeros(len(p))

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

    for x, fn in SURF_FN.items():
        derive[f'surf_{x}'] = ('body', surf_layer(fn, body_uv, True))
        derive[f'cracks_{x}'] = ('body', crack_layer(fn, body_uv, True))
    for o in BODY_OVERLAYS:
        derive[o] = ('body', ovl_layer(OVL_FN[o], body_uv, True))
    for h in HEADS:
        for x, fn in SURF_FN.items():
            derive[f'surf_{x}__{h}'] = ('head_' + h, surf_layer(fn, head_uv, False))
            derive[f'cracks_{x}__{h}'] = ('head_' + h, crack_layer(fn, head_uv, False))
        for o in HEAD_OVERLAYS:
            derive[f'{o}__{h}'] = ('head_' + h, ovl_layer(OVL_FN[o], head_uv, False))

    # solid overlays, stuck on the body; spots are hashed by spine index so they hold still
    def hi(i, salt):
        return (math.sin(i * 12.9898 + salt * 78.233) * 43758.5453) % 1.0

    coil_mid = centres[TAIL_N:TAIL_N + COIL_N].mean(0)
    for i in range(TAIL_N, len(pts) - 2):
        q, r = pts[i]
        d = -ventral[i]
        tang = tangents[i]
        side = np.cross(tang, d)
        side /= max(np.linalg.norm(side), 1e-6)
        out = q - coil_mid; out[1] = 0
        out = out / max(np.linalg.norm(out), 1e-6)
        if i % 3 == 0:   # rocks: craggy chunks fused onto the back and flanks
            a = (hi(i, 1) - 0.5) * 2.2
            c = q + (d * math.cos(a) + side * math.sin(a)) * (r * 0.85)
            rr = 1.4 + 1.3 * hi(i, 2)
            prims['ovl_rocks'].append(E('ovl_rocks', c, V(rr * 1.2, rr * 0.8, rr), blend=0.5))
            prims['ovl_rocks'].append(E('ovl_rocks', c + tang * rr * 0.9 + d * 0.4, V(rr * 0.7, rr * 0.6, rr * 0.8), blend=0.5))
        if i % 4 == 1:   # ribs: half hoops of bone over the back
            arcs = [-1.7, -0.9, 0.0, 0.9, 1.7]
            ring = [q + (d * math.cos(a) + side * math.sin(a)) * (r + 0.5) for a in arcs]
            for a0, a1 in zip(ring, ring[1:]):
                prims['ovl_ribs'].append(C('ovl_ribs', a0, a1, 0.6, 0.6, blend=0.3))
        if i % 3 == 2 and hi(i, 3) > 0.35:   # boils: swollen blisters on the flanks
            a = (hi(i, 4) - 0.5) * 3.6
            c = q + (d * math.cos(a) + side * math.sin(a)) * (r * 0.92)
            prims['ovl_boils'].append(S('ovl_boils', c, 0.8 + 0.7 * hi(i, 5)))
        if i % 2 == 0 and i < TAIL_N + COIL_N and hi(i, 6) > 0.25:   # icicles off the outside of the coils
            top = q + out * (r * 0.92) + V(0, -r * 0.1, 0)
            ln = 3.5 + 4.0 * hi(i, 7)
            prims['ovl_icicles'].append(C('ovl_icicles', top, top + V(0, -ln, 0) + out * 1.0, 1.15, 0.15))

    # air overlays: smoke that rises off the back and sparks that jump, both looping per frame
    ph = 2 * math.pi * frame / NF
    def smoke_shade(p, n, li, c0=None, rise=0.0):
        # soft and broken up, thinning as it rises, so it reads as smoke and not a rock
        h = h3(np.floor(p * 1.1))
        keep = h > 0.15 + 0.55 * rise + 0.25 * np.clip((p - c0)[:, 1] / 3.0, 0, 1)
        return np.where(keep, np.clip(li * 0.5 + 0.35 - 0.2 * rise, 0, 0.999), -1.0)

    for j, i in enumerate(range(TAIL_N + 4, len(pts) - 3, 4)):
        q, r = pts[i]
        d = -ventral[i]
        for w in range(2):
            rise = (frame / NF + j * 0.29 + w * 0.5) % 1.0
            c = q + d * (r + 0.8) + V(0, 1.5 + rise * 10.0, 0) + V(math.sin(ph + j + w) * 1.8, 0, math.cos(ph + j * 1.7))
            sh = lambda p, n, li, c0=c, rr=rise: smoke_shade(p, n, li, c0, rr)
            prims['ovl_smoke'] += [S('ovl_smoke', c, 1.6 + 1.8 * rise, blend=0.8, shade=sh),
                                   S('ovl_smoke', c + V(1.4, 1.2 + rise, 0.5), 1.0 + 1.4 * rise, blend=0.8, shade=sh),
                                   S('ovl_smoke', c + V(-1.2, 2.2 + rise, -0.3), 0.8 + 1.0 * rise, blend=0.8, shade=sh)]
    for j, i in enumerate(range(TAIL_N + 3, len(pts) - 3, 6)):
        if hi(i + frame * 5, 8) < 0.4:
            continue
        q, r = pts[i]
        d = -ventral[i]
        tang = tangents[i]
        p0 = q + d * (r * 0.9)
        for k in range(4):
            jitter = V(hi(i, 9 + k + frame) - 0.5, 0.7, hi(i, 13 + k + frame) - 0.5) * 4.2
            p1 = p0 + jitter + tang * (1.6 if k % 2 else -1.6)
            prims['ovl_sparks'].append(C('ovl_sparks', p0, p1, 0.6, 0.45, fixed=6))
            p0 = p1

    return prims, derive, (hc, eye_specs)


# Where each eye sits, in whole pixels from the snapped skull, as
# (right, down, size). Size 2 is a 5-pixel eye and size 3 a 7-pixel one;
# nothing smaller, since a 3-pixel eye reads as a gem. Eyes may share a rim
# pixel but never overlap inside. Pairs are written once with a positive
# x and mirrored. 'front' is the down view; 'side' is the left view, with
# the snout to the left, and is mirrored for the right view.
_SIDE = {'eyes_1': [(-5, -1, 3)],
         'eyes_2': [(-5, 0, 2)],
         'eyes_3': [(-5, 1, 2), (-1, -2, 2)],
         'eyes_6': [(-6, 1, 2), (-2, -1, 2), (2, -2, 2)]}
EYE_LAYOUTS = {
    # Six eyes: an inner pair high on the brow, an outer pair at the
    # temples and a pair below, like a jumping spider's face.
    'blunt': {'front': {'eyes_1': [(0, 0, 3)],
                        'eyes_2': [(5, 1, 2)],
                        'eyes_3': [(5, 2, 2), (0, -2, 2)],
                        'eyes_6': [(2, -2, 2), (6, 1, 2), (3, 5, 2)]},
              'side': _SIDE},
    'viper': {'front': {'eyes_1': [(0, 0, 3)],
                        'eyes_2': [(6, 0, 2)],
                        'eyes_3': [(6, 1, 2), (0, -2, 2)],
                        'eyes_6': [(2, -2, 2), (6, 0, 2), (3, 4, 2)]},
              'side': _SIDE},
    'cobra': {'front': {'eyes_1': [(0, 0, 3)],
                        'eyes_2': [(6, 1, 2)],
                        'eyes_3': [(6, 2, 2), (0, -2, 2)],
                        'eyes_6': [(2, -3, 2), (7, 0, 2), (4, 4, 2)]},
              'side': _SIDE},
    # The whip head is too narrow for the spider face, so its six eyes
    # zigzag down the face.
    'whip':  {'front': {'eyes_1': [(0, 0, 3)],
                        'eyes_2': [(3, 1, 2)],
                        'eyes_3': [(3, 2, 2), (0, -3, 2)],
                        'eyes_6': [(2, -3, 2), (4, 1, 2), (2, 5, 2)]},
              'side': _SIDE},
}


def eye_layers(cam, facing, skull, specs):
    """Stamp each eye as a pixel-locked disc: dark rim, bright iris, slit
    pupil and a one-pixel shine.

    Snap the skull once and place every eye a fixed number of whole pixels
    from it, so the eyes never wobble between frames. Upper eyes are drawn
    first, so lower and nearer ones sit over them.
    """
    sx, sy, sz = cam.to_cam(skull)
    origin = np.floor(cam.pivot + V(sx, -sy) * cam.scale).astype(int)
    profile = {'left': -1, 'right': 1}.get(facing, 0)
    for head in specs:
        for kind in EYE_COUNTS:
            idx = np.zeros((H, W), np.uint8)
            normals = np.zeros((H, W, 3), np.float32)
            depth = np.full((H, W), np.inf)
            eyes = []
            # A front-facing eye is hidden behind the skull in the rear view.
            if facing != 'up':
                if profile:
                    for x, y, size in EYE_LAYOUTS[head]['side'][kind]:
                        eyes.append((-x * profile, y, size))
                else:
                    for x, y, size in EYE_LAYOUTS[head]['front'][kind]:
                        eyes += [(x, y, size)] + ([(-x, y, size)] if x else [])
            for ox, oy, size in sorted(eyes, key=lambda e: e[1]):
                cx, cy = origin[0] + ox, origin[1] + oy
                dy, dx = np.mgrid[-size:size+1, -size:size+1]
                rr = (size + 0.4)**2
                d2 = dx*dx + dy*dy
                mask = d2 <= rr
                dx, dy, d2 = dx[mask], dy[mask], d2[mask]
                px, py = cx + dx, cy + dy
                nz = np.sqrt(rr - d2)
                normals[py, px] = np.stack([dx, -dy, nz], 1) / np.sqrt(rr)
                depth[py, px] = 400 - sz - nz / cam.scale
                inner = size - 1
                # In profile the slit sits toward the snout.
                pupil = profile if inner >= 1 else 0
                slots = np.full(dx.shape, 8)
                slots[d2 > (inner + 0.5)**2] = 3                        # rim
                slots[(abs(dx - pupil) == 1) & (abs(dy) <= inner // 2) & (slots == 8) & (inner >= 2)] = 12
                slots[(dx == pupil) & (abs(dy) <= inner)] = 9             # slit
                # Catchlight: the top-left iris pixel, where the light falls.
                cand = slots == 8
                cand &= dy == dy[cand].min()
                slots[cand & (dx == dx[cand].min())] = 14
                idx[py, px] = slots
            yield kind + '__' + head, (idx, normals, depth)


def render_frame(facing, f, ss=2, anim='idle', eyes_only=False):
    prims, derive, eyes = model(anim, f, facing)
    cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=24, scale=SCALE, ss=ss)
    result = dict(eye_layers(cam, facing, *eyes))
    if eyes_only:
        return result
    order = [L for L in ORDER if L not in EYES]
    allp = sum((prims[L] for L in order), [])
    th = {L: 2 for L in order[1:]}
    th.update({L: 1 for L in order if L.startswith('mouth')})
    result.update(render_layers(allp, cam, order, thresh=th, decals={L: 1 for L in PAINTED}, cut_by=CUT_BY, derive=derive))
    return result


def _render_job(job):
    r, anim, facing, f, eyes_only = job
    res = render_frame(facing, f, anim=anim, eyes_only=eyes_only)
    return {L: (idx, None if L in PAINTED else n.astype(np.float32), None) for L, (idx, n, d) in res.items()}


def build(verbose=True, facings=None, frames=None, eyes_only=False):
    os.makedirs(OUT, exist_ok=True)
    rows = [(a, fc) for a in ANIMS for fc in FACINGS]
    sheets = {L: (np.zeros((len(rows) * H, NF * W), np.uint8),
                  None if L in PAINTED else np.zeros((len(rows) * H, NF * W, 3), np.float32)) for L in (EYES if eyes_only else ORDER)}
    emis = {}   # eyes glow by their style's palette now, so a socket or ink eye can stay dark
    jobs = [(r, anim, facing, f, eyes_only) for r, (anim, facing) in enumerate(rows) for f in range(NF)
            if (not facings or facing in facings) and (frames is None or f in frames)]
    from multiprocessing import Pool
    with Pool(min(4, os.cpu_count() or 1)) as pool:
        for (r, anim, facing, f, _), res in zip(jobs, pool.imap(_render_job, jobs)):
            for L, (idx, n, d) in res.items():
                si, sn = sheets[L]
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = idx
                if sn is not None:
                    sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = n
                if L in emis:
                    emis[L][r * H:(r + 1) * H, f * W:(f + 1) * W] = np.where((idx == 8) | (idx == 9), 255, 0)
            if verbose:
                print('serpent', anim, facing, f, flush=True)
    for L, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(os.path.join(OUT, f'{L}.png'))
        if sn is not None:   # painted layers share their base's shape; the game makes theirs
            Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(OUT, f'{L}_n.png'))
    if eyes_only:
        return
    for e, m in emis.items():
        Image.fromarray(m).save(os.path.join(OUT, f'{e}_e.png'))
    # drop sheets from earlier layouts (one head, one pattern each)
    # painted layers have no normal map, so an old one left over would not match the sheet
    keep = {f'{L}.png' for L in ORDER} | {f'{L}_n.png' for L in ORDER if L not in PAINTED} | {'sheet.json'}
    for old in os.listdir(OUT):
        if old not in keep and not old.endswith('.import') and old.endswith('.png'):
            os.remove(os.path.join(OUT, old))
            if os.path.exists(os.path.join(OUT, old + '.import')):
                os.remove(os.path.join(OUT, old + '.import'))

    def pal(L):
        base = L.split('__')[0]
        if base.startswith('eyes_') or base.startswith('ovl_eyes'):
            return 'eyes'   # the game picks eyes_<style> from the beast's eye style
        if base.startswith('cracks_'):
            return 'fill'
        if base == 'ovl_sparks':
            return 'belly'
        if base == 'ovl_veins':
            return 'stripes'
        if base.startswith('head_') or base.startswith('surf_') or base.startswith('ovl_') or base.startswith('wings_') or base in ('body', 'flames'):
            return 'body'
        if base.startswith('belly'):
            return 'belly'
        if base.startswith('stripes') or base.startswith('spots'):
            return 'stripes'
        if base.startswith('spines') or base.startswith('horn'):
            return 'horns'
        return 'organics'
    json.dump(dict(cell=[W, H], pivot=list(PIVOT), cols=NF,
                   rows=[dict(anim=a, facing=fc, frames=NF, fps={'idle': 5, 'move': 10}.get(a, 12)) for a, fc in rows],
                   layers=ORDER, heads=list(HEADS), head_parts=list(HEAD_PARTS), horn_styles=list(HORN_STYLES), spine_styles=list(SPINE_STYLES), wing_styles=list(WING_STYLES),
                   patterns={k: list(v) for k, v in PATTERN_SETS.items()}, eyes=list(EYE_COUNTS),
                   palette_layer={L: pal(L) for L in ORDER},
                   surfaces=list(SURFACES), head_looks=list(HEAD_LOOKS), materials=MATERIALS,
                   organics_slots={'8': 'eye', '9': 'pupil slit', '10': 'tongue', '11': 'fang'},
                   eye_slots={'3': 'lid', '8': 'iris', '9': 'slit', '12': 'round pupil', '13': 'facets', '14': 'shine'}),
              open(os.path.join(OUT, 'sheet.json'), 'w'), indent=1)


def quick(path='/tmp/serpent_quick.png', aspect='natural', layers=None):
    """Frame 0, down and left, all layers stacked, for checking the shape fast."""
    import palettes as P
    rows = P.beast_rows(aspect)
    pal_of = {'spots': 'stripes', 'flames': 'body', 'mouth': 'organics', **{L: 'horns' for L in SPINE_LAYERS + HORN_LAYERS}}
    tiles = []
    for facing in ('down', 'left'):
        res = render_frame(facing, 0, ss=2)
        out = np.zeros((H, W, 3), np.uint8) + np.array([46, 50, 58], np.uint8)
        for L in ORDER:
            if L not in res or (layers and L not in layers):
                continue
            idx = res[L][0]
            row = rows[pal_of.get(L, 'organics' if L.startswith('eyes') else L)][0]
            col = np.array([c[:3] for c in row], np.uint8)
            out = np.where((idx > 0)[..., None], col[idx], out)
        tiles.append(out)
    img = Image.fromarray(np.concatenate(tiles, 1)).resize((W * 2 * 4, H * 4), Image.NEAREST)
    img.save(path)
    return path
if __name__ == '__main__':
    import sys, time; t = time.time()
    if 'quick' in sys.argv:
        print(quick(layers=[a for a in sys.argv[2:]] or None))
    else:
        build(eyes_only='--eyes-only' in sys.argv)
    print(time.time() - t)
