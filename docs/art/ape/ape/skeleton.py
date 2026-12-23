"""Body forms (proportions) and poses (stances). Every pose works on every body.

Coordinates: x = the ape's left (screen right from the front), y = up, z = forward. Ground is y = 0.
A pose gives hand and foot targets as fractions of limb length; elbows and knees are solved.
"""
import numpy as np

V = lambda *a: np.array(a, float)


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


BODIES = {
    # hip height, torso lift and lean, chest/belly/pelvis radii, shoulder and hip half widths,
    # arm and leg bone lengths, limb radii, head scale and face width
    'lean': dict(hip=44, rise=22, lean=2, chest=(15, 15, 11), belly=(10, 12, 8), pelvis=(11, 9, 9), shoulder=15, hipw=7,
                 upper=20, fore=21, thigh=21, shin=21, arm=5.5, leg=6.0, head=.98, face=1.0),
    'brute': dict(hip=33, rise=25, lean=10, chest=(27, 22, 18), belly=(15, 14, 13), pelvis=(16, 12, 12), shoulder=25, hipw=11,
                  upper=27, fore=33, thigh=21, shin=19, arm=9.5, leg=8.5, head=1.0, face=1.12),
    'gibbon': dict(hip=36, rise=21, lean=6, chest=(11.5, 12, 9), belly=(8, 10, 7), pelvis=(9, 8, 8), shoulder=11, hipw=6,
                   upper=28, fore=32, thigh=19, shin=19, arm=4.4, leg=4.8, head=.95, face=1.0),
}

# hand: (out, up, forward) from the shoulder in arm lengths, aim direction, grip. up=None plants it on the ground.
# foot: (out, lift, forward) from the hip, out/forward in leg lengths, lift above ground in leg lengths.
POSES = {
    'stand': dict(drop=0.0, hands=[((.18, -.9, .12), (0, -1, .2), 'fist')] * 2, feet=[(.06, 0, .04)] * 2),
    'guard': dict(drop=.12, hands=[((.45, .02, .62), (0, 1, .4), 'open'), ((.0, -.32, .55), (0, .6, 1), 'open')],
                  feet=[(.22, 0, .3), (.3, 0, -.22)]),
    'crane': dict(drop=.08, hands=[((.62, .42, .05), (.1, .3, 1), 'open'), ((-.02, -.25, .6), (0, 1, .35), 'open')],
                  feet=[(.14, .5, .34), (.14, 0, 0)]),
    'horse': dict(drop=.3, hands=[((.3, -.35, .75), (0, 0, 1), 'fist'), ((.45, -.4, -.2), (0, -.1, 1), 'fist')],
                  feet=[(.48, 0, .05), (.48, 0, .05)]),
    'crouch': dict(drop=.36, hands=[((.34, None, .38), (0, -.2, 1), 'open'), ((.55, .5, -.1), (0, 1, .2), 'fist')],
                   feet=[(.62, 0, -.05), (.3, 0, .28)]),
    'knuckle': dict(drop=.2, hands=[((.2, None, .32), (.1, -1, .25), 'fist'), ((.55, -.12, -.2), (-.35, -.05, 1), 'fist')],
                    feet=[(.4, 0, .15), (.4, 0, .15)]),
}


def bend(a, target, l1, l2, pole):
    """Two-bone IK: the middle joint and the reachable end."""
    d = target - a
    n = np.clip(np.linalg.norm(d), abs(l1 - l2) + .5, (l1 + l2) * .985)
    u = unit(d)
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    h = np.sqrt(max(l1 * l1 - x * x, 0))
    p = unit(pole - u * (pole @ u))
    return a + u * x + p * h, a + u * n


def joints(body, pose, breath=0.0):
    b, p = BODIES[body], POSES[pose]
    leg, arm = b['thigh'] + b['shin'], b['upper'] + b['fore']
    hip = b['hip'] * (1 - p['drop']) + 1
    pelvis = V(0, hip, -b['lean'])
    chest = V(0, hip + b['rise'] + breath, 0)
    out = dict(b=b, body=body, pose=pose, pelvis=pelvis, belly=(chest + pelvis) / 2 + V(0, -1, 1), chest=chest,
               head=V(0, chest[1] + b['chest'][1] * .55 + 11 * b['head'], b['lean'] * .5 + b['chest'][2] * .45),
               sides=[])
    for i, s in enumerate((-1, 1)):
        sh = chest + V(s * b['shoulder'], 6, 0)
        (ox, up, fz), aim, grip = p['hands'][i]
        ty = b['arm'] * 1.3 if up is None else sh[1] + up * arm
        el, wr = bend(sh, V(sh[0] + s * ox * arm, ty, sh[2] + fz * arm), b['upper'], b['fore'], V(s, -.25, -.7))
        hp = pelvis + V(s * b['hipw'], 0, 0)
        ox, lift, fz = p['feet'][i]
        kn, an = bend(hp, V(hp[0] + s * ox * leg, b['leg'] * .75 + lift * leg, hp[2] + fz * leg + 1), b['thigh'], b['shin'],
                      V(s * .45, .1, 1))
        out['sides'].append(dict(s=s, shoulder=sh, elbow=el, wrist=wr, hip=hp, knee=kn, ankle=an,
                                 aim=unit(V(s * aim[0], aim[1], aim[2])), grip=grip, lifted=lift > .1))
    return out
