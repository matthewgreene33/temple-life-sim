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

# ------------------------------------------------------------------ legs
# length, thickness, thigh mass, toe length, toes as (across, forward, share of length)
BIRD = ((-.62, .78, .83), (0, 1, 1.0), (.62, .78, .83), (0, -1, .52))


def _legs(length=1.0, thick=1.0, thigh=1.0, toe=14.5, toes=BIRD, claw=1.0, web=False, spur=False, fluff=0.0):
    return dict(length=length, thick=thick, thigh=thigh, toe=toe, toes=toes, claw=claw, web=web, spur=spur, fluff=fluff)


LEG_SHAPES = {
    'classic': _legs(),
    'graceful': _legs(length=1.36, thick=1.02, thigh=1.0, toe=17, claw=2.0),
    'talons': _legs(length=1.0, thick=1.75, thigh=1.55, toe=20, claw=3.0, fluff=1.0, spur=True),
    'stilts': _legs(length=1.55, thick=.78, thigh=.8, toe=13),
    'stubby': _legs(length=.45, thick=1.7, thigh=1.1, toe=12),
    'sturdy': _legs(length=.8, thick=2.2, thigh=1.35, toe=15, claw=1.3),
    'raptor': _legs(length=.78, thick=1.7, thigh=1.5, toe=16, claw=3.2, fluff=1.0),
    'strider': _legs(length=1.12, thick=1.5, thigh=2.0, toe=17, toes=((-.3, .95, .65), (.12, 1, 1.0)), claw=1.6),
    'wader': _legs(length=1.15, thick=.9, toe=25, toes=((-.85, .55, .9), (0, 1, 1.0), (.85, .55, .9), (0, -1, .7))),
    'webbed': _legs(length=.62, thick=1.45, toe=17, web=True),
    'spurred': _legs(length=1.0, thick=1.4, thigh=1.2, claw=1.6, spur=True),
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
    return _rig()


def domed(ball, cone):
    """An old sage's brow: a tall swollen forehead over small eyes."""
    ball('head', (0, 0, -1), (6.8, 6.8, 7.4))
    ball('head', (0, 6.5, 1), (6.4, 8.0, 6.6), 4)
    ball('crown', (0, 13.0, 2), (4.6, 4.0, 4.8), 1)
    ball('head', (0, -1.8, 3.6), (4.6, 4.2, 5.4), 3)
    return _rig(eye=(5.3, .4, 3.6), eye_r=2.0, beak=(-.6, .5, 1.0, .9))


def wedge(ball, cone):
    """Long, low and flat."""
    ball('head', (0, -.6, 1), (5.8, 4.2, 10.5))
    ball('head', (0, -1.8, 9), (3.8, 2.8, 7), 3)
    ball('crown', (0, 2.4, -.5), (3.2, 1.8, 8.5), .6)
    return _rig(eye=(4.8, .4, 3.0), eye_r=2.1, beak=(-.4, 6.5, .9, 1.2))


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
    return _rig(eye=(6.6, 2.4, 3.6), eye_r=2.3, beak=(-1.0, 1.0, 2.5, .9))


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
    return _rig(eye=(3.7, .8, 4.0), eye_r=1.9, beak=(-.2, -.4, 1.15, .85))


def raptor(ball, cone):
    """Flat crown and a heavy overhanging brow."""
    ball('head', (0, 0, 0), (7.4, 6.0, 8.0))
    ball('head', (0, -1.8, 4.2), (5.2, 4.4, 5.6), 3)
    ball('crown', (0, 4.4, -1), (4.6, 2.0, 6.4), .8)
    for x in (-1, 1):
        cone('brow', (x * 2.2, 3.8, 8.4), (x * 7.6, 3.8, .2), 1.9, 1.2)
    return _rig(eye=(5.6, .4, 4.0), eye_r=2.3, beak=(-.5, .6, 1.35, .75))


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
        cone('brow', (x * 2.4, 4.8, 12.6), (x * 8.0, 7.8, 8.0), 1.5, 2.1, .6)      # a heavy lid, low by the beak
        cone('brow', (x * 8.0, 7.8, 8.0), (x * 9.4, 8.4, 3.0), 2.1, .4, .6)
    return _rig(eye=(6.3, 1.4, 8.6), eye_r=4.2, beak=(-2.0, 3.6, 1.45, 1.05), turn=48, size=1.2, squint=.66)


def regal(ball, cone):
    """A fine, narrow head with a clear eye under a swept brow and a slim red flash behind it."""
    ball('head', (0, .3, -.5), (6.4, 6.2, 8.0))
    ball('head', (0, -1.8, 4.2), (4.6, 4.0, 6.0), 3)
    ball('crown', (0, 4.9, .2), (3.6, 2.2, 6.0), .8)
    for x in (-1, 1):
        ball('mask', (x * 4.3, 1.2, 1.2), (2.6, 3.6, 6.4), .5)
        cone('brow', (x * 2.0, 3.4, 10.0), (x * 6.6, 5.6, 5.0), .9, 1.3, .5)
        cone('brow', (x * 6.6, 5.6, 5.0), (x * 7.2, 7.4, -5.0), 1.3, .15, .5)
    return _rig(eye=(5.0, .9, 5.6), eye_r=3.1, beak=(-.8, 1.4, 1.12, 1.12), turn=34, size=1.1, squint=.74)


HEADS = {'classic': classic, 'regal': regal, 'fierce': fierce, 'domed': domed, 'wedge': wedge, 'chick': chick, 'owl': owl, 'shoebill': shoebill,
         'casque': casque, 'vulture': vulture, 'raptor': raptor, 'hammer': hammer}
