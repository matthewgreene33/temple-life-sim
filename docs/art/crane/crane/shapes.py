"""The bare bird's own variety: neck, head, leg and body shapes. These change the silhouette, not the dressing."""
import numpy as np

V = lambda *a: np.array(a, float)

# ------------------------------------------------------------------ bodies
# girth (across, up, along), how far the front rises over the rear, and extra masses (where from the belly, radii)
def _torso(wide=1.0, tall=1.0, long=1.0, chest=1.0, rear=1.0, rise=0.0, extra=()):
    return dict(wide=wide, tall=tall, long=long, chest=chest, rear=rear, rise=rise, extra=extra)


TORSOS = {
    'classic': _torso(),
    'plump': _torso(wide=1.5, tall=1.4, long=.9, chest=1.1),
    'slender': _torso(wide=.7, tall=.66, long=1.12, chest=.85, rear=.8),
    'deep_chest': _torso(wide=1.08, chest=1.28, rear=.75, extra=(((0, -5, 12), (8, 10, 8)),)),
    'humpback': _torso(tall=1.05, extra=(((0, 12, 2), (10, 11, 12)), ((0, 17, -3), (6.5, 7, 8)))),
    'longboat': _torso(wide=.92, tall=.85, long=1.55),
    'upright': _torso(long=.72, tall=1.15, rise=17),
    'teardrop': _torso(chest=.75, rear=1.65, extra=(((0, -4, -15), (12, 11, 14)),)),
}

# ------------------------------------------------------------------ necks
# length, thickness at (base, middle, head), and the two handles of the curve as (up share of the rise, forward)
# for the lower one and (down share, back) for the upper one
def _neck(length=1.0, thick=(6.2, 3.3, 4.6), low=(.30, 17), high=(.42, 19), wave=0.0, sac=0.0):
    return dict(length=length, thick=thick, low=low, high=high, wave=wave, sac=sac)


NECKS_OF = {
    's_curve': _neck(),
    'stubby': _neck(length=.42, thick=(8.4, 6.6, 6.2), low=(.3, 8), high=(.4, 6)),
    'bull': _neck(length=.72, thick=(11.5, 8.4, 6.6), low=(.35, 12), high=(.3, 8)),
    'tower': _neck(length=1.62, thick=(6.0, 2.8, 4.0), low=(.4, 7), high=(.3, 7)),
    'swan': _neck(length=1.3, thick=(6.8, 3.6, 4.0), low=(.85, 26), high=(-.22, 24)),
    'heron_kink': _neck(length=1.05, thick=(6.0, 3.0, 4.2), low=(-.05, 34), high=(.12, 34)),
    'pouched': _neck(thick=(6.6, 4.2, 5.0), sac=1.0),
    'serpent': _neck(length=1.45, thick=(6.4, 3.8, 4.2), low=(.3, 20), high=(.4, 22), wave=11.0),
    'straight': _neck(low=(.35, 2), high=(.3, 0)),
    'coiled': _neck(),
    'twin': _neck(),
}

# ------------------------------------------------------------------ legs and feet
# legs: length, thickness, thigh mass, feathered trousers, knob at the joint. The first of each is the base.
def _legs(length=1.0, thick=1.0, thigh=1.0, fluff=0.0, knob=1.0):
    return dict(length=length, thick=thick, thigh=thigh, fluff=fluff, knob=knob)


LEG_SHAPES = {
    'graceful': _legs(length=1.36, thick=1.02),
    'classic': _legs(),
    'stilts': _legs(length=1.75, thick=.78, thigh=.8),
    'stubby': _legs(length=.55, thick=1.7, thigh=1.1),
    'sturdy': _legs(length=.85, thick=2.2, thigh=1.35),
    'trousered': _legs(length=1.0, thick=1.6, thigh=1.5, fluff=1.0),
    'drumstick': _legs(length=1.12, thick=1.25, thigh=2.3),
    'knotted': _legs(length=1.22, thick=1.1, knob=2.3),
}

# feet: toe length, toes as (across, forward, share of length), claw size, toe thickness, webbing, spur
BIRD = ((-.62, .78, .83), (0, 1, 1.0), (.62, .78, .83), (0, -1, .52))


def _foot(toe=17.0, toes=BIRD, claw=2.0, thick=1.0, web=False, spur=False):
    return dict(toe=toe, toes=toes, claw=claw, thick=thick, web=web, spur=spur)


FEET = {
    'graceful': _foot(),
    'small': _foot(toe=11, claw=.8),
    'talons': _foot(toe=20, claw=4.2, thick=1.45),
    'wader': _foot(toe=27, toes=((-.85, .55, .9), (0, 1, 1.0), (.85, .55, .9), (0, -1, .7)), claw=1.0, thick=.85),
    'webbed': _foot(toe=18, claw=1.0, thick=1.2, web=True),
    'two_toed': _foot(toe=19, toes=((-.3, .95, .65), (.12, 1, 1.0)), claw=2.4, thick=1.8),
    'spurred': _foot(claw=2.2, thick=1.15, spur=True),
    'sickle': _foot(toe=16, toes=((-.6, .8, .8), (.1, 1, 1.0), (.7, .7, .8), (0, -1, .5)), claw=2.0, thick=1.2),
}


# ------------------------------------------------------------------ heads
# Each draws a skull with ball(owner, at, radii) and cone(owner, a, b, r0, r1) in head space and returns where
# the eyes sit and how the beak joins: (lift, push, thickness, length).
def _rig(eye=(4.7, .8, 3.8), eye_r=2.35, beak=(0, 0, 1.0, 1.0), turn=0, size=1.0, squint=1.0):
    """turn: degrees the eyes face forward from straight out to the side. size: the whole head."""
    return dict(eye=eye, eye_r=eye_r, beak=beak, turn=turn, size=size, squint=squint)


def classic(ball, cone):
    ball('head', (0, 0, 0), (6.4, 6.4, 7.2))
    ball('head', (0, -1.6, 3.6), (4.6, 4.2, 5.4), 3)
    ball('crown', (0, 4.6, 1.4), (4.2, 2.6, 5.0), .6)
    return _rig(eye=(4.9, .8, 4.2), eye_r=2.9, turn=30, squint=.8)


def domed(ball, cone):
    """An old sage's brow: a tall swollen forehead over small eyes."""
    ball('head', (0, 0, -1), (6.8, 6.8, 7.4))
    ball('head', (0, 6.5, 1), (6.4, 8.0, 6.6), 4)
    ball('crown', (0, 13.0, 2), (4.6, 4.0, 4.8), 1)
    ball('head', (0, -1.8, 3.6), (4.6, 4.2, 5.4), 3)
    return _rig(eye=(5.3, .4, 4.6), eye_r=2.8, beak=(-.6, .5, 1.0, .9), turn=30, squint=.8)


def wedge(ball, cone):
    """Long, low and flat."""
    ball('head', (0, -.6, 1), (5.8, 4.2, 10.5))
    ball('head', (0, -1.8, 9), (3.8, 2.8, 7), 3)
    ball('crown', (0, 2.4, -.5), (3.2, 1.8, 8.5), .6)
    return _rig(eye=(4.8, .6, 4.0), eye_r=2.7, beak=(-.4, 6.5, .9, 1.2), turn=30, squint=.8)


def chick(ball, cone):
    """Big round skull, huge eyes, hardly any face."""
    ball('head', (0, 2.0, -.5), (10.0, 9.8, 9.2))
    ball('head', (0, -1.0, 4), (6.4, 5.4, 5.4), 4)
    ball('crown', (0, 10.0, 1), (4.6, 2.6, 5.0), .8)
    return _rig(eye=(7.2, 2.0, 4.8), eye_r=3.5, beak=(-.2, 3.4, 1.05, .52))


def owl(ball, cone):
    """Broad and flat-faced, eyes to the front in two pale discs, with tufts."""
    ball('head', (0, 1.0, -1), (10.8, 8.4, 7.2))
    for x in (-1, 1):
        ball('disc', (x * 5.0, .4, 3.4), (5.4, 5.8, 3.0), .5)
        cone('head', (x * 6.5, 6.5, -1), (x * 11.5, 15.5, -4), 2.6, .2)
    ball('crown', (0, 8.2, 0), (3.6, 2.2, 4.4), .6)
    return _rig(eye=(5.0, .8, 6.0), eye_r=3.0, beak=(-1.8, 1.0, 1.15, .5))


def shoebill(ball, cone):
    ball('head', (0, .8, -.5), (8.0, 7.4, 8.2))
    ball('head', (0, -1.4, 4.5), (6.8, 5.8, 6.0), 3)
    ball('crown', (0, 6.8, -1), (4.4, 2.6, 5.0), .6)
    cone('crown', (0, 7, -3), (0, 11.5, -9), 1.6, .3)
    return _rig(eye=(6.6, 2.4, 4.6), eye_r=3.0, beak=(-1.0, 1.0, 2.5, .9), turn=30, squint=.8)


def casque(ball, cone):
    """A hornbill's helmet riding over the beak."""
    rig = classic(ball, cone)
    ball('casque', (0, 6.6, 6), (2.8, 4.6, 8.0), .6)
    cone('casque', (0, 6.8, 10), (0, 4.4, 20), 2.8, 1.0, .6)
    cone('casque', (0, 7.4, 2), (0, 12.0, -3), 2.8, .6, .6)
    return dict(rig, beak=(0, 0, 1.3, 1.0))


def vulture(ball, cone):
    """A small bare skull with a wrinkled brow and a feather collar behind it."""
    ball('crown', (0, .2, 1.5), (4.6, 4.6, 6.6))
    ball('crown', (0, -1.4, 5), (3.6, 3.4, 4.4), 2)
    for z in (-1.5, 2.0):
        ball('crown', (0, 4.0, z), (3.4, 1.1, 1.0), .3)
    for n in range(11):
        a = n / 11 * 2 * np.pi
        cone('collar', (np.sin(a) * 2.5, np.cos(a) * 2.5, -5), (np.sin(a) * 9.5, np.cos(a) * 9.5 - 1.5, -9.5), 2.8, .5)
    return _rig(eye=(3.9, .8, 4.6), eye_r=2.5, beak=(-.2, -.4, 1.15, .85), turn=30, squint=.8, size=1.1)


def raptor(ball, cone):
    """Flat crown and a heavy overhanging brow."""
    ball('head', (0, 0, 0), (7.4, 6.0, 8.0))
    ball('head', (0, -1.8, 4.2), (5.2, 4.4, 5.6), 3)
    ball('crown', (0, 4.4, -1), (4.6, 2.0, 6.4), .8)
    return _rig(eye=(5.8, .6, 4.8), eye_r=3.0, beak=(-.5, .6, 1.35, .75), turn=34, squint=.8)


def hammer(ball, cone):
    """A hammer-shaped head: a thick blade of a crest straight out behind."""
    rig = classic(ball, cone)
    cone('head', (0, 2.0, -3), (0, 4.5, -19), 4.8, 2.0, 2)
    cone('crown', (0, 6.0, -5), (0, 8.0, -18), 2.4, .8, 1)
    return rig


def fierce(ball, cone):
    """The warlord's face: a big skull, huge forward-set eyes under slanted brows, and a red war mask."""
    ball('head', (0, .5, -1), (8.6, 8.0, 9.0))
    ball('head', (0, -2.2, 4.8), (6.4, 5.4, 7.0), 3)
    ball('crown', (0, 6.4, -.5), (4.6, 3.0, 7.0), 1)
    for x in (-1, 1):
        ball('mask', (x * 5.6, 1.6, 2.4), (3.6, 5.0, 7.4), .6)          # bare red skin round each eye
    return _rig(eye=(6.3, 1.4, 8.6), eye_r=4.2, beak=(-2.0, 3.6, 1.45, 1.05), turn=48, size=1.2, squint=.66)


def regal(ball, cone):
    """A fine, narrow head with a clear eye under a swept brow and a slim red flash behind it."""
    ball('head', (0, .3, -.5), (6.4, 6.2, 8.0))
    ball('head', (0, -1.8, 4.2), (4.6, 4.0, 6.0), 3)
    ball('crown', (0, 4.9, .2), (3.6, 2.2, 6.0), .8)
    for x in (-1, 1):
        ball('mask', (x * 4.3, 1.2, 1.2), (2.6, 3.6, 6.4), .5)
    return _rig(eye=(5.0, .9, 5.6), eye_r=3.1, beak=(-.8, 1.4, 1.12, 1.12), turn=34, size=1.1, squint=.74)


HEADS = {'regal': regal, 'classic': classic, 'fierce': fierce, 'domed': domed, 'wedge': wedge, 'chick': chick, 'owl': owl,
         'shoebill': shoebill, 'casque': casque, 'vulture': vulture, 'raptor': raptor, 'hammer': hammer}


# ------------------------------------------------------------------ brows (worn over any head, placed from its eyes)
def _arc(x, rig):
    """Three points over one eye: by the beak, over the pupil, back at the temple."""
    ex, ey, ez = rig['eye']
    r = rig['eye_r']
    return ((x * ex * .36, ey + r * .95, ez + r * 1.3), (x * (ex * 1.22 + r * .12), ey + r * 1.5, ez + r * .55),
            (x * (ex * 1.3 + r * .2), ey + r * 1.95, ez - r * 1.9))


def brow_swept(ball, cone, leaf, rig, wag):
    for x in (-1, 1):
        a, b, c = _arc(x, rig)
        cone('brow', a, b, .9, 1.35, .5)
        cone('brow', b, c, 1.35, .15, .5)


def brow_heavy(ball, cone, leaf, rig, wag):
    for x in (-1, 1):
        a, b, c = _arc(x, rig)
        cone('brow', a, b, 2.2, 2.8, .8)
        cone('brow', b, (b[0], b[1] - .6, b[2] - 6), 2.8, 1.4, .8)


def brow_sage(ball, cone, leaf, rig, wag):
    """An old master's long white brows, trailing past the neck."""
    for x in (-1, 1):
        a, b, c = _arc(x, rig)
        cone('brow_pale', a, b, 1.3, 1.6, .5)
        for n, (out, drop) in enumerate(((2.5, 10), (5.0, 18))):
            mid = (b[0] + x * out, b[1] - drop * .3 + np.sin(wag + n + x), b[2] - 7 - n * 3)
            end = (mid[0] + x * out * .4, mid[1] - drop * .8 + 1.5 * np.sin(wag + n + x + 1), mid[2] - 6)
            leaf('brow_pale', b, mid, 2.8)
            leaf('brow_pale', mid, end, 2.2)


def brow_flare(ball, cone, leaf, rig, wag):
    for x in (-1, 1):
        a, b, c = _arc(x, rig)
        cone('brow', a, b, 1.0, 1.4, .5)
        for n in range(3):
            tip = (b[0] + x * (3 + n * 1.6), b[1] + 11 - n * 2.5 + np.sin(wag + n), b[2] - 4 - n * 5)
            leaf('brow', (b[0], b[1], b[2] - n * 1.6), tip, 3.4)


def brow_horned(ball, cone, leaf, rig, wag):
    for x in (-1, 1):
        a, b, c = _arc(x, rig)
        cone('brow', a, b, 1.1, 1.7, .6)
        mid = (b[0] + x * 3.5, b[1] + 6, b[2] - 3)
        cone('horn', b, mid, 2.0, 1.2, .4)
        cone('horn', mid, (mid[0] - x * .5, mid[1] + 8, mid[2] + 3), 1.2, .15, .4)


BROWS = {'none': None, 'swept': brow_swept, 'heavy': brow_heavy, 'sage': brow_sage, 'flare': brow_flare, 'horned': brow_horned}
