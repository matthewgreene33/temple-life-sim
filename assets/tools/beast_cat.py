"""Great Beast base body: GREAT CAT, built the Mantis way, rolled the serpent way.

Process (from beast_mantis.py): one skeleton drives every layer and every frame. Legs are
two-link inverse kinematics chains, so a planted paw stays on its spot while the body moves
over it, and every attack has a gather, a held wind-up, the strike and a follow-through.
Parts that can be lost (the tail) keep only the pixels in front of what is always there, so
removing them never leaves a hole.

Variety (from beast_snake.py): the same category tables and layer names as the serpent, so
scripts/render/beast_look.gd reads the cat's sheet.json with no special cases:
  body               torso, neck and all four legs; fur shading
  surf_*/cracks_*    a material hide (beast_materials.py), on the body, each head and each tail
  belly/stripes/spots pattern shapes painted in body coordinates, also on the tail
  ovl_*, flames      material overlays, painted, stuck on, or in the air round it
  mane, spines_*, wings_*   optional parts
  head_<shape>       four head shapes, each with its own horns, mouth and eyes (__<shape>)
  tail_<style>       four tails (fox is the Seven-Tailed fan), drawn last, dropped when broken
  claws              organics: the claws that come out for a strike
Axes are +Y up and +Z forward (the cat faces +Z); +X is the cat's own left.

  python3 beast_cat.py                 build every sheet (several minutes, 4 processes)
  python3 beast_cat.py --anatomy-study the four facings and every part on its own, for review
"""
import json
import math
import os
from math import sin, cos, tau
from pathlib import Path

import numpy as np
from PIL import Image

import beast_materials as BM
from beast_snake import MATERIALS, SURFACES
from sdf3d import C, E, S, Camera, index_to_grey, normal_to_rgb, render_layers, rot_x, rot_y, rot_z

OUT = Path(__file__).resolve().parents[1] / "generated/beasts/cat"
W, H = 256, 192
PIVOT = (128, 140)
SCALE = 1.7
PITCH = 24
FACINGS = {"down": 0, "left": -90, "right": 90, "up": 180}
NF = 6
ANIMS = {"idle": 5, "move": 10, "pounce": 10, "claws": 10, "bite": 10}

HEADS = ("round", "tufted", "long", "broad")
TAIL_STYLES = ("long", "plume", "curl", "fox")     # fox: the Seven-Tailed fan, never rolled
PATTERN_SETS = {
    "belly": ("belly_pale", "belly_bib", "belly_socks"),
    "stripes": ("stripes_tiger", "stripes_dorsal", "stripes_mackerel", "stripes_bands"),
    "spots": ("spots_rosette", "spots_dots", "spots_blotch"),
}
DECALS = tuple(L for v in PATTERN_SETS.values() for L in v)
EYE_COUNTS = ("eyes_1", "eyes_2", "eyes_3", "eyes_6")
HORN_STYLES = ("swept", "straight", "hooked", "ram", "branch")
SPINE_STYLES = ("crest", "fin", "quills", "row", "frill")
WING_STYLES = ("feather", "bat", "insect", "finwing")
HORN_LAYERS = tuple(f"{n}_{st}" for n in ("horn", "horns") for st in HORN_STYLES)
SPINE_LAYERS = tuple(f"spines_{st}" for st in SPINE_STYLES)
WING_LAYERS = tuple(f"wings_{st}" for st in WING_STYLES)
HEAD_PARTS = HORN_LAYERS + ("mouth",) + EYE_COUNTS

BODY_OVERLAYS = ("ovl_frost", "ovl_moss", "ovl_gilt", "ovl_inlay", "ovl_veins", "ovl_eyes", "ovl_eyes_few")
SOLID_OVERLAYS = ("ovl_rocks", "ovl_ribs", "ovl_boils", "ovl_icicles")
AIR_OVERLAYS = ("ovl_smoke", "ovl_sparks")
HEAD_OVERLAYS = ("ovl_frost", "ovl_moss", "ovl_gilt", "ovl_veins", "ovl_eyes", "ovl_eyes_few")
BODY_SURF = tuple(f"surf_{x}" for x in SURFACES)
BODY_CRACKS = tuple(f"cracks_{x}" for x in SURFACES)
HEAD_LOOKS = BODY_SURF + BODY_CRACKS + HEAD_OVERLAYS
TAIL_LOOKS = BODY_SURF + BODY_CRACKS + HEAD_OVERLAYS + DECALS
TAILS = tuple(f"tail_{t}" for t in TAIL_STYLES)

# Back to front, which is also the game's draw order. The tail comes last and is hidden
# only by what a cat never loses (body, head) plus the parts that usually stand in front
# of it, so dropping a broken tail never opens a hole.
ORDER = (["body", *BODY_SURF, *DECALS, *BODY_CRACKS, *BODY_OVERLAYS, *SOLID_OVERLAYS, "claws", "mane",
          *SPINE_LAYERS, *WING_LAYERS, "flames", *AIR_OVERLAYS]
         + ["head_" + h for h in HEADS] + [f"{x}__{h}" for h in HEADS for x in HEAD_LOOKS]
         + [f"{p}__{h}" for h in HEADS for p in HEAD_PARTS if not p.startswith("eyes")]
         + [f"{e}__{h}" for h in HEADS for e in EYE_COUNTS]
         + [L for t in TAILS for L in (t, *(f"{x}__{t}" for x in TAIL_LOOKS))])
PAINTED = (set(BODY_SURF) | set(DECALS) | set(BODY_CRACKS) | set(BODY_OVERLAYS) | {"ovl_smoke"}
           | {f"{x}__{h}" for h in HEADS for x in HEAD_LOOKS} | {f"{x}__{t}" for t in TAILS for x in TAIL_LOOKS})
EYES = tuple(f"{e}__{h}" for h in HEADS for e in EYE_COUNTS)
SOLID_HEADS = ["head_" + h for h in HEADS]
CUT_BY = {L: ["body"] for L in ORDER[1:]}
for h in HEADS:
    for p in HEAD_PARTS:
        CUT_BY[f"{p}__{h}"] = ["body", "head_" + h]
for t in TAILS:
    hide = ["body", *SOLID_OVERLAYS, "mane", *SPINE_LAYERS, *WING_LAYERS, *SOLID_HEADS]
    CUT_BY[t] = hide
    for x in TAIL_LOOKS:
        CUT_BY[f"{x}__{t}"] = hide


def v(x, y, z):
    return np.array([x, y, z], dtype=float)


def unit(a):
    return a / max(np.linalg.norm(a), 1e-9)


# ---------------------------------------------------------------- skeleton and poses

ROOT = v(0, 17, 0)
HS = 1.25            # head size: a great cat's head is big for its body          # the torso turns about this point
# Rest joints per side (s=+1 is the cat's left). Paws are where the feet are planted; the
# ankle offset is the wrist or hock above the paw; hint is the way the middle joint bends.
LEGS = {
    "front": dict(hip=v(4.0, 15.5, 11.5), paw=v(4.4, 1.0, 13.5), l1=7.6, l2=7.4,
                  ankle=v(0, 1.8, -1.1), hint=v(0, 0, -1)),
    "rear": dict(hip=v(4.6, 16.5, -12.0), paw=v(4.8, 1.0, -10.5), l1=8.4, l2=8.6,
                 ankle=v(0, 3.6, -3.0), hint=v(0, 0, 1)),
}
# Walk order: left hind, left fore, right hind, right fore, a quarter cycle apart as far as
# six frames allow. Each paw is planted for four frames, moving back the same distance each
# frame, then lifts for two frames to return.
WALK_PHASE = {("rear", 1): 0, ("front", 1): 1, ("rear", -1): 3, ("front", -1): 4}
WALK_Z = (4.5, 1.5, -1.5, -4.5, -1.5, 3.0)
WALK_Y = (0, 0, 0, 0, 3.2, 2.6)


def body_pose(anim, f):
    """Torso shift, pitch (+ is nose down), yaw, head pitch/yaw, jaw gape, tail lift/lash."""
    ph = tau * f / NF
    if anim == "idle":
        return dict(shift=v(0, .35 * sin(ph), 0), pitch=0, yaw=0, hpitch=2 * sin(ph), hyaw=7 * sin(ph),
                    gape=0, tail=0.0, lash=sin(ph), ear=max(0, sin(2 * ph)))
    if anim == "move":
        return dict(shift=v(.5 * sin(ph), -.3 + .45 * cos(2 * ph), 0), pitch=1.5 * sin(2 * ph), yaw=3 * sin(ph),
                    hpitch=4 + 2 * cos(2 * ph), hyaw=-3 * sin(ph), gape=0, tail=-0.3, lash=.6 * sin(ph), ear=0)
    if anim == "pounce":
        # Gather, crouch, held crouch (tail twitching), launch, land on the prey, settle.
        return dict(shift=(v(0, -1.5, -1), v(0, -5, -3), v(0, -5.5, -3.5), v(0, 6, 10), v(0, -.5, 12), v(0, -.5, 4))[f],
                    pitch=(2, 6, 5, -14, 10, 3)[f], yaw=0, hpitch=(4, 10, 10, -6, 14, 4)[f], hyaw=0,
                    gape=(0, 0, 0, .55, .25, 0)[f], tail=(-.4, -.8, -.8, -1.0, -.2, -.4)[f],
                    lash=(0, .4, -.5, 0, .3, 0)[f], ear=(0, .6, 1, 1, .4, 0)[f])
    if anim == "claws":
        # Weight back and up, left paw raised and held, the rake across and down, follow-through.
        return dict(shift=(v(0, 0, 0), v(-1, .5, -1.2), v(-1.5, .6, -1.5), v(1, -1, 3), v(1.5, -1.5, 2.5), v(.5, -.5, 1))[f],
                    pitch=(0, -4, -5, 6, 8, 2)[f], yaw=(0, 6, 9, -8, -12, -3)[f], hpitch=(0, -4, -6, 6, 8, 2)[f],
                    hyaw=(0, 6, 8, -6, -10, -2)[f], gape=(0, .3, .45, .5, .2, 0)[f], tail=(0, .3, .4, -.2, -.2, 0)[f],
                    lash=(0, .6, -.6, .9, -.4, 0)[f], ear=(0, .8, 1, 1, .6, 0)[f])
    # bite: draw back with the mouth opening, hold, lunge with jaws wide, snap shut, settle.
    return dict(shift=(v(0, 0, 0), v(0, .4, -2.2), v(0, .5, -2.6), v(0, -1, 5), v(0, -1.2, 4.5), v(0, -.4, 1.5))[f],
                pitch=(0, -4, -5, 8, 9, 2)[f], yaw=0, hpitch=(0, -10, -12, 10, 14, 3)[f], hyaw=0,
                gape=(0, .45, .9, 1.0, .05, 0)[f], tail=(0, .2, .2, -.3, -.3, 0)[f],
                lash=(0, .5, -.4, .7, -.2, 0)[f], ear=(0, .7, 1, 1, .5, 0)[f])


def paw_target(kind, s, anim, f):
    """Where each paw is this frame, in world space."""
    rest = LEGS[kind]["paw"] * v(s, 1, 1)
    if anim == "move":
        i = (f + WALK_PHASE[(kind, s)]) % NF
        return rest + v(0, WALK_Y[i], WALK_Z[i])
    if anim == "pounce":
        front = kind == "front"
        return rest + ((v(0, 0, 0), v(0, 0, 0), v(0, 0, 0),
                        v(0, 9, 21) if front else v(0, 1.5, -1),
                        v(0, 0, 16) if front else v(0, 2.5, 8),
                        v(0, 0, 5) if front else v(0, 0, 2))[f])
    if anim == "claws" and kind == "front" and s == 1:
        return rest + (v(0, .8, 0), v(2, 13, -3), v(3, 15, -4), v(-5, 8, 12), v(-7, 2.5, 7), v(-1, .8, 1.5))[f]
    return rest


def ik(root, target, l1, l2, hint):
    """Two-link chain from root toward target, bending toward hint. Out of reach: straight."""
    axis = target - root
    length = np.linalg.norm(axis)
    axis = axis / length
    length = min(length, l1 + l2 - 1e-6)
    along = (l1 * l1 - l2 * l2 + length * length) / (2 * length)
    height = math.sqrt(max(0.0, l1 * l1 - along * along))
    bend = hint - axis * (hint @ axis)
    joint = root + along * axis + height * unit(bend)
    end = root + axis * length
    return joint, end


def rig(anim, f):
    """Every joint for one frame. Shared by the sheets, the anatomy study and the tests."""
    P = body_pose(anim, f)
    turn = rot_y(P["yaw"]) @ rot_x(P["pitch"])

    def torso(p):
        return ROOT + P["shift"] + turn @ (p - ROOT)

    legs = {}
    for kind, L in LEGS.items():
        for s in (1, -1):
            hip = torso(L["hip"] * v(s, 1, 1))
            paw = paw_target(kind, s, anim, f)
            ankle = paw + L["ankle"]
            if kind == "front" and anim == "claws" and s == 1 and f in (1, 2, 3, 4):
                ankle = paw + v(0, -.6, -1.8)          # the raised paw hangs from its wrist
            if anim == "pounce" and f == 3:
                ankle = paw + (v(0, 1.2, -1.9) if kind == "front" else v(0, 2.6, -4.0))
            knee, ankle_hit = ik(hip, ankle, L["l1"], L["l2"], turn @ L["hint"])
            legs[(kind, s)] = (hip, knee, ankle_hit, ankle_hit + (paw - ankle))
    neck0 = torso(v(0, 21.5, 11))
    hturn = turn @ rot_y(P["hyaw"]) @ rot_x(P["hpitch"])
    reach = v(0, 0, 0)
    if anim == "bite":
        reach = v(0, (0, .5, .8, -2.5, -3.5, -.8)[f], (0, -2, -2.4, 4.5, 4, 1)[f])
    skull = torso(v(0, 27.6, 20.0)) + turn @ reach
    # Tail: rises from the rump, droops, and curves up toward the tip. Lift raises the whole
    # curve; lash travels down it as a wave.
    root = torso(v(0, 20.5, -16.5))
    tail = [root]
    d = turn @ unit(v(0, .1 + .25 * P["tail"], -1))
    side = turn @ v(1, 0, 0)
    for i in range(1, 13):
        t = i / 12
        bendy = -0.55 + 1.35 * t * t + 0.4 * P["tail"]
        dirn = unit(d + v(0, bendy, 0) + side * (P["lash"] * sin(2.2 * t + 0.6) * 0.9 * t))
        tail.append(tail[-1] + dirn * 2.1)
    return dict(P=P, turn=turn, torso=torso, legs=legs, neck0=neck0, skull=skull, hturn=hturn, tail=tail)


# ---------------------------------------------------------------- shapes

def fur(p, n, li):
    # Fur reads by its soft edge more than by texture at this size: keep the shading clean
    # and lift the top a touch, the way a coat catches the light.
    return np.clip(li + 0.05 * np.maximum(n[:, 1], 0), 0, 0.999)


HEADSPEC = {
    # cranium, cheeks, muzzle (upper jaw), nose; ears (base, tip, radius); horn anchors;
    # eyes (x, y, z, pixel size) for each count; fangs (x, z).
    "round": dict(cran=(5.2, 4.6, 4.8), cheek=(3.1, -1.6, 1.4, 2.6), muzzle=(0, -1.9, 4.2, 2.6, 1.8, 2.2),
                  ears=((3.0, 3.2, -0.6), (4.0, 7.4, -0.8), 2.2), tuft=0, ruff=0,
                  horn=(0, 4.4, 1.2), horns=(1.9, 4.1, 0.6), fang=(1.1, 5.0)),
    "tufted": dict(cran=(5.0, 4.6, 4.8), cheek=(3.2, -1.8, 1.0, 2.6), muzzle=(0, -1.9, 4.1, 2.5, 1.8, 2.2),
                   ears=((2.8, 3.4, -0.8), (3.6, 8.6, -1.2), 2.0), tuft=3.0, ruff=1,
                   horn=(0, 4.5, 1.2), horns=(1.8, 4.2, 0.6), fang=(1.0, 4.9)),
    "long": dict(cran=(4.3, 4.2, 5.4), cheek=(2.4, -1.4, 1.6, 2.0), muzzle=(0, -1.8, 5.2, 2.2, 1.7, 2.9),
                 ears=((3.0, 3.0, -1.0), (3.6, 5.6, -1.2), 1.9), tuft=0, ruff=0,
                 horn=(0, 4.1, 1.4), horns=(1.6, 3.8, 0.8), fang=(0.9, 6.4)),
    "broad": dict(cran=(6.2, 4.4, 4.6), cheek=(3.9, -1.7, 1.0, 3.0), muzzle=(0, -2.0, 3.8, 2.8, 1.8, 2.0),
                  ears=((4.6, 2.4, -0.8), (5.8, 4.8, -1.0), 2.0), tuft=0, ruff=0,
                  horn=(0, 4.2, 1.0), horns=(2.4, 3.9, 0.4), fang=(1.3, 4.6)),
}
# Eye centres on the face, per count, as (x, y, z, pixel size). Pairs are written once with
# a positive x and mirrored. Size 2 is a 5-pixel eye and 3 a 7-pixel one, never smaller, so
# they read as eyes (the serpent rule).
EYE_SPOTS = {
    "eyes_1": [(0, 0.8, 4.3, 3)],
    "eyes_2": [(2.4, 0.7, 4.0, 2)],
    "eyes_3": [(2.5, 0.4, 3.9, 2), (0, 3.5, 3.6, 2)],
    "eyes_6": [(1.5, 3.3, 3.5, 2), (3.4, 0.6, 3.5, 2), (2.0, -1.6, 4.4, 2)],
}


def model(anim="idle", f=0):
    R = rig(anim, f)
    P, turn, torso, hturn = R["P"], R["turn"], R["torso"], R["hturn"]
    prims = {L: [] for L in ORDER}
    B = prims["body"]

    # ---- torso: rump, waist, ribcage and shoulders, all turned with the torso
    def oval(center, radii, blend=1.6):
        c = torso(center)
        B.append(E("body", c, v(*radii), blend=blend, shade=fur, xform=turn, center=c))

    oval(v(0, 18.2, -11.5), (6.3, 6.6, 6.6))      # rump
    oval(v(0, 17.6, -3.5), (5.6, 5.8, 7.8))       # waist, a little tucked
    oval(v(0, 17.0, 5.5), (6.4, 7.6, 7.0))        # ribcage, deep in the chest
    oval(v(0, 18.8, 11.0), (6.0, 6.6, 5.0))       # shoulders and chest front
    for s in (1, -1):                             # shoulder blades and thighs carry the legs
        oval(v(s * 3.9, 17.6, 10.6), (3.0, 5.0, 3.8), blend=1.4)
        oval(v(s * 4.1, 16.2, -11.6), (3.2, 5.4, 5.0), blend=1.4)
    # neck up to the back of the skull
    B.append(C("body", R["neck0"], R["skull"] + hturn @ v(0, -1.2, -2.6), 4.9, 3.8, blend=1.8, shade=fur))

    # ---- legs: thick at the top, a slim wrist, a round paw
    for (kind, s), (hip, knee, ankle, paw) in R["legs"].items():
        big = 1.0 if kind == "front" else 1.12
        B.append(C("body", hip, knee, 3.1 * big, 2.2 * big, blend=1.0, shade=fur))
        B.append(C("body", knee, ankle, 2.1 * big, 1.5, blend=.6, shade=fur))
        B.append(C("body", ankle, paw, 1.55, 1.45, blend=.5, shade=fur))
        fwd = unit((turn @ v(0, 0, 1)) * v(1, 0, 1)) if np.linalg.norm(paw - ankle) > 2.4 else unit(paw - ankle)
        B.append(E("body", paw + fwd * .5 + v(0, .1, 0), v(1.9, 1.3, 2.4), blend=.6, shade=fur))

    # ---- claws come out for the rake and the pounce
    if anim in ("claws", "pounce") and f in (1, 2, 3, 4):
        for (kind, s), (hip, knee, ankle, paw) in R["legs"].items():
            if kind != "front" or (anim == "claws" and s != 1):
                continue
            fwd = unit(paw - ankle)
            sd = unit(np.cross(fwd, v(0, 1, 0))) if abs(fwd[1]) < .95 else v(1, 0, 0)
            for k in (-1.5, -.5, .5, 1.5):
                c0 = paw + fwd * 1.6 + sd * k * .6
                prims["claws"].append(C("claws", c0, c0 + fwd * 1.4 + v(0, -.7, 0), .42, .12, fixed=11))

    # ---- body coordinates: the spine from tail root to skull, then each leg on its own.
    spine = [torso(v(0, 18.0, -17)), torso(v(0, 18.0, -11.5)), torso(v(0, 17.6, -3.5)),
             torso(v(0, 17.4, 5.5)), torso(v(0, 18.4, 11.5)), R["skull"] + hturn @ v(0, -1.2, -2.6)]
    segs = []
    u = 0.0
    for a, b in zip(spine, spine[1:]):
        segs.append((a, b, u, 0, None))
        u += np.linalg.norm(b - a)
    body_len = u
    for (kind, s), (hip, knee, ankle, paw) in R["legs"].items():
        u = 0.0
        for a, b in ((hip, knee), (knee, ankle), (ankle, paw)):
            segs.append((a, b, u, 1, turn @ v(-s, 0, 0)))      # a leg's 'belly' faces inward
            u += np.linalg.norm(b - a)

    def frame_of(p, segments):
        """Nearest bone for each point: (u along it, theta around it, 0 top/out, +-pi under/in;
        kind 0 spine, 1 leg, 2 tail; u along the whole leg or tail)."""
        best = np.full(len(p), np.inf)
        U = np.zeros(len(p)); TH = np.zeros(len(p)); KIND = np.zeros(len(p), int); FRAC = np.zeros(len(p))
        for a, b, u0, kind, inward in segments:
            ab = b - a
            ll = max(ab @ ab, 1e-9)
            t = np.clip(((p - a) @ ab) / ll, 0, 1)
            q = a + t[:, None] * ab
            rel = p - q
            dist = np.linalg.norm(rel, axis=1)
            closer = dist < best
            if not closer.any():
                continue
            tang = ab / math.sqrt(ll)
            down = inward if inward is not None else v(0, -1, 0)
            vent = unit(down - tang * (down @ tang)) if np.linalg.norm(down - tang * (down @ tang)) > .2 else v(0, 0, 1)
            side = np.cross(tang, vent)
            rn = rel / np.maximum(dist[:, None], 1e-6)
            th = np.arctan2(rn @ side, -(rn @ vent))
            best = np.where(closer, dist, best)
            U = np.where(closer, u0 + t * math.sqrt(ll), U)
            TH = np.where(closer, th, TH)
            KIND = np.where(closer, kind, KIND)
        return U, TH, KIND

    body_segs = segs

    def hash2(a, b):
        return np.modf(np.abs(np.sin(a * 12.9898 + b * 78.233) * 43758.5453))[0]

    def cells(u, th, cu, ct, r0, r1=None):
        """Marks scattered on a grid along u (units) and round theta (radians)."""
        row = np.floor(th / ct)
        uu = u / cu + 0.5 * (row % 2) + 0.3 * (hash2(row, 1.7) - .5)
        fu, ft = np.modf(uu)[0] - .5, np.modf(th / ct)[0] - .5
        fu = np.where(fu < -.5, fu + 1, fu)
        ft = np.where(ft < -.5, ft + 1, ft)
        r2 = fu * fu + ft * ft
        return (r2 < r0) if r1 is None else ((r2 > r1) & (r2 < r0))

    def pattern(name, u, th, kind, chest, low):
        """(keep, darker) for a pattern on fur. chest: 0..1 how near the chest; low: 0..1 how
        far down a leg. Patterns are in world units so the tail and body match."""
        a = np.abs(th)
        legs_ = kind == 1
        z = np.zeros_like(u, bool)
        if name == "belly_pale":
            return np.where(legs_, a > 2.2, a > 1.9), z
        if name == "belly_bib":
            return np.where(legs_, a > 2.3, (a > 2.25) | ((chest > .55) & (a > 1.3))), z
        if name == "belly_socks":
            return np.where(legs_, (low > .62) | (a > 2.4), a > 2.0), z
        if name == "stripes_tiger":
            band = np.sin(u * .62 + .8 * np.sin(th * 1.4) + .4 * np.sin(u * .23))
            return np.where(legs_, (band > .72) & (a < 1.9), (band > .6) & (a < 1.85)), z
        if name == "stripes_dorsal":
            return (kind != 1) & (a < .38), (kind != 1) & (a < .14)
        if name == "stripes_mackerel":
            w = np.sin(u * 1.05 + .9 * np.sin(th * 3.0))
            return (w > .8) & (a < 1.8), z
        if name == "stripes_bands":
            return (np.modf(u / 5.5)[0] < .3) & (a < 2.2), z
        if name == "spots_rosette":
            return cells(u, th, 4.2, .9, .16, .055) & (a < 2.0), z
        if name == "spots_dots":
            return cells(u, th, 2.8, .65, .06) & (a < 2.1), z
        if name == "spots_blotch":
            g = np.sin(u * .55 + 1.2 * np.sin(th * 2.3)) * np.sin(th * 2.1 + .7 + .3 * np.sin(u * .4))
            return (g > .4) & (a < 1.9), z
        raise KeyError(name)

    def decal(name, segments, chest_from):
        def run(p, n, li):
            u, th, kind = frame_of(p, segments)
            chest = np.clip((u - chest_from) / 8.0, 0, 1) * (kind == 0)
            low = np.where(kind == 1, np.clip(u / 15.0, 0, 1), 0)
            keep, dark = pattern(name, u, th, kind, chest, low)
            return np.where(keep, np.where(dark, li * .84, li), -1.0)
        return run

    derive = {L: ("body", decal(L, body_segs, body_len - 14)) for L in DECALS}

    def uv_of(segments):
        def uv(p):
            u, th, kind = frame_of(p, segments)
            return np.stack([u, th * 5.5, np.zeros_like(u)], 1), th
        return uv

    body_uv = uv_of(body_segs)
    for x, fn in BM.SURF_FN.items():
        derive[f"surf_{x}"] = ("body", BM.surf_layer(fn, body_uv, True))
        derive[f"cracks_{x}"] = ("body", BM.crack_layer(fn, body_uv, True))
    for o in BODY_OVERLAYS:
        derive[o] = ("body", BM.ovl_layer(BM.OVL_FN[o], body_uv, True))

    # ---- heads: four shapes, each its own layer, with anchors for its parts
    skull = R["skull"]
    gape = P["gape"]

    def at(x, y, z):
        return skull + hturn @ (v(x, y, z) * HS)

    def rx(deg):
        return hturn @ rot_x(deg) @ hturn.T      # a turn about the head's own x axis

    hinge = at(0, -1.4, 0.4)
    R_up, R_lo = rx(-gape * 10), rx(gape * 38)

    def swing(pt, Rm):
        return hinge + Rm @ (pt - hinge)

    def pale(p, n, li):
        return 15.0 + 0 * li     # chin and muzzle: the lightest hide shade

    eye_anchor = {}
    for h, sp in HEADSPEC.items():
        HL = "head_" + h
        H_ = prims[HL]
        rot = hturn

        def ell(c, r, blend=1.4, shade=fur, xform=None, center=None):
            H_.append(E(HL, c, v(*r) * HS, blend=blend, shade=shade,
                        xform=(rot if xform is None else xform), center=(c if center is None else center)))
        cr = sp["cran"]
        ell(at(0, 0, 0), cr)
        cx, cy, cz, cs = sp["cheek"]
        for sx in (1, -1):
            ell(at(sx * cx, cy, cz), (cs, cs * .9, cs))
        mx, my, mz, rx_, ry_, rz_ = sp["muzzle"]
        mc = at(mx, my, mz)
        H_.append(E(HL, mc, v(rx_, ry_, rz_) * HS, blend=1.2, shade=fur, xform=R_up @ rot, center=hinge))
        H_.append(E(HL, swing(at(0, my - .6, mz + rz_ * .8), R_up), v(1.0, .75, .7) * HS, blend=.4, shade=fur))   # nose
        # the lower jaw: a flatter copy under the muzzle, pale underneath, swinging on the hinge
        jc = at(0, my - ry_ * .9, mz - .3)
        H_.append(E(HL, jc, v(rx_ * .82, ry_ * .55, rz_ * .95) * HS, blend=.8, shade=pale, xform=R_lo @ rot, center=hinge))
        # ears, flicking back when it means business
        (bx, by, bz), (tx, ty, tz), er = sp["ears"]
        flick = P["ear"]
        for sx in (1, -1):
            base = at(sx * bx, by, bz)
            tip = at(sx * (tx + .6 * flick), ty - 1.2 * flick, tz - 2.2 * flick)
            H_.append(C(HL, base, tip, er * HS, .4, blend=.7, shade=fur))
            if sp["tuft"]:
                H_.append(C(HL, tip, tip + hturn @ v(sx * .2, sp["tuft"], -.4), .42, .18))
            if sp["ruff"]:     # cheek ruff: fur that flares out under the ears
                for k in range(3):
                    c0 = at(sx * (cx + .8), cy - .6 - .7 * k, cz - .6)
                    H_.append(C(HL, c0, c0 + hturn @ v(sx * 2.4, -1.2 - .4 * k, -1.0), .9, .25, blend=.4))
        # horns: the serpent's styles, grown from this head's anchors
        def chain(L, pts_, r0, r1):
            nn = len(pts_) - 1
            for k in range(nn):
                prims[L].append(C(L, pts_[k], pts_[k + 1], r0 + (r1 - r0) * k / nn, r0 + (r1 - r0) * (k + 1) / nn))
        b0 = at(*sp["horn"])
        L3 = lambda x, y, z: hturn @ v(x, y, z)
        one = {
            "swept": ([b0, b0 + L3(0, 3.6, -1.8), b0 + L3(0, 5.2, -5.4)], 1.7, .25),
            "straight": ([b0, b0 + L3(0, 3.0, .9), b0 + L3(0, 6.0, 1.8)], 1.6, .2),
            "hooked": ([b0, b0 + L3(0, 2.8, .2), b0 + L3(0, 4.4, 1.6), b0 + L3(0, 4.6, 3.2)], 1.8, .25),
            "ram": ([b0, b0 + L3(0, 2.6, -1.6), b0 + L3(0, 3.2, -4.0), b0 + L3(0, 1.6, -5.4), b0 + L3(0, -.2, -4.6)], 1.6, .4),
            "branch": ([b0, b0 + L3(0, 3.4, -1.2), b0 + L3(0, 6.2, -2.8)], 1.2, .3),
        }
        for st, (ps, r0, r1) in one.items():
            L = f"horn_{st}__{h}"
            ps = [b0 + (q - b0) * 1.35 for q in ps]
            chain(L, ps, r0 * 1.15, r1)
            if st == "branch":
                for k, (dv, ln) in enumerate([(L3(0, 1.0, 1.4), 2.2), (L3(0, 1.6, .6), 2.0)]):
                    q = ps[0] + (ps[2] - ps[0]) * (.45 + .3 * k)
                    prims[L].append(C(L, q, q + unit(dv) * ln, .7, .2))
        px, py, pz = sp["horns"]
        for sx in (1, -1):
            b1 = at(sx * px, py, pz)
            pair = {
                "swept": ([b1, b1 + L3(sx * 1.6, 3.2, -3.2), b1 + L3(sx * 2.2, 4.6, -7.2)], 1.3, .25),
                "straight": ([b1, b1 + L3(sx * .8, 2.4, .2), b1 + L3(sx * 1.4, 4.8, .4)], 1.3, .2),
                "hooked": ([b1, b1 + L3(sx * 2.2, 1.8, -.6), b1 + L3(sx * 3.4, 3.6, .2), b1 + L3(sx * 3.0, 4.8, 1.6)], 1.3, .25),
                "ram": ([b1] + [b1 + L3(sx * (.4 + .5 * k), 2.2 * math.sin(a_), -2.4 + 2.4 * math.cos(a_) - .3 * k)
                                - L3(0, 2.2 * math.sin(-.4), -2.4 + 2.4 * math.cos(-.4))
                                for k, a_ in enumerate(np.linspace(-.4, 4.2, 8))][1:], 1.4, .45),
                "branch": ([b1, b1 + L3(sx * 1.8, 3.0, -1.6), b1 + L3(sx * 2.8, 6.0, -3.2)], 1.0, .3),
            }
            for st, (ps, r0, r1) in pair.items():
                L = f"horns_{st}__{h}"
                chain(L, ps, r0, r1)
                if st == "branch":
                    for k, dv in enumerate([L3(sx * .4, 1.2, 1.2), L3(sx * .6, 1.4, .2), L3(sx * 1.0, .8, -1.0)]):
                        q = ps[0] + (ps[2] - ps[0]) * (.35 + .25 * k)
                        prims[L].append(C(L, q, q + unit(dv) * 2.0, .6, .18))
        # mouth: red inside between the jaws, showing more as they part; four fangs
        ML = "mouth__" + h
        if gape > .02:
            Rm = rx(gape * 12)
            prims[ML].append(E(ML, mc + hturn @ v(0, -ry_ * .55 * HS, -.3), v(rx_ * .75, ry_ * .6, rz_ * .85) * HS,
                               fixed=10, xform=Rm @ hturn, center=hinge))
        fx_, fz_ = sp["fang"]
        for sx in (1, -1):
            f0 = at(sx * fx_, my - ry_ * .55, fz_)
            prims[ML].append(C(ML, swing(f0, R_up), swing(f0 + hturn @ v(0, -(.8 + gape * 1.3), 0), R_up),
                               .42 + gape * .1, .13, fixed=11))
            if gape > .2:
                c0 = at(sx * fx_ * .9, my - ry_ * .9 - .1, fz_ - .3)
                prims[ML].append(C(ML, swing(c0, R_lo), swing(c0 + hturn @ v(0, gape * 1.1, 0), R_lo), .34, .12, fixed=11))
        eye_anchor[h] = (skull, hturn)

    # head looks: the hide's surface, cracks and overlays on every head
    def head_uv(p):
        return (p - skull) @ hturn, np.zeros(len(p))

    for h in HEADS:
        for x, fn in BM.SURF_FN.items():
            derive[f"surf_{x}__{h}"] = ("head_" + h, BM.surf_layer(fn, head_uv, False))
            derive[f"cracks_{x}__{h}"] = ("head_" + h, BM.crack_layer(fn, head_uv, False))
        for o in HEAD_OVERLAYS:
            derive[f"{o}__{h}"] = ("head_" + h, BM.ovl_layer(BM.OVL_FN[o], head_uv, False))

    # ---- tails, one layer per style, each with its own looks
    pts = R["tail"]
    side = turn @ v(1, 0, 0)
    up = turn @ v(0, 1, 0)

    def tail_chain(L, pts_, radii):
        for k in range(len(pts_) - 1):
            prims[L].append(C(L, pts_[k], pts_[k + 1], radii[k], radii[k + 1], blend=.8, shade=fur))

    n = len(pts)
    tail_chain("tail_long", pts, [2.2 - .9 * k / (n - 1) + .25 * (k == n - 1) for k in range(n)])
    tail_chain("tail_plume", pts, [2.0 + 1.5 * math.sin(math.pi * min(1, .25 + k / (n - 1))) for k in range(n)])
    # curl: shorter, carried up and over the back
    curl = [pts[0]]
    for i in range(1, 9):
        a_ = -0.2 + 3.4 * i / 8
        curl.append(curl[-1] + unit(up * math.sin(a_) - (turn @ v(0, 0, 1)) * math.cos(a_)
                                    + side * .25 * P["lash"]) * 1.9)
    tail_chain("tail_curl", curl, [2.6 - .8 * k / 8 for k in range(9)])
    # fox: seven plumes fanned out and up from one root, each swaying on its own beat
    for j in range(7):
        a_ = (j - 3) / 3
        fan = [pts[0]]
        for i in range(1, 11):
            t = i / 10
            dirn = unit(turn @ v(0, 0, -1) * (1 - .35 * t) + up * (.15 + 1.25 * t * t)
                        + side * (1.05 * a_ * (.4 + t) + .35 * P["lash"] * math.sin(2.4 * t + j)))
            fan.append(fan[-1] + dirn * 1.9)
        tail_chain("tail_fox", fan, [1.3 + 1.1 * math.sin(math.pi * min(1, .25 + i / 10)) for i in range(11)])
    tail_pts = {"tail_long": pts, "tail_plume": pts, "tail_curl": curl, "tail_fox": None}
    for t in TAILS:
        if tail_pts[t] is not None:
            tp = tail_pts[t]
            tsegs, u = [], body_len + 0.0
            for a, b in zip(tp, tp[1:]):
                tsegs.append((a, b, u, 2, None))
                u += np.linalg.norm(b - a)
        else:      # the fan: pattern it along the middle plume's line
            tsegs = [(a, b, body_len + 2.1 * k, 2, None) for k, (a, b) in enumerate(zip(pts, pts[1:]))]
        segs_t = tsegs
        for L in DECALS:
            derive[f"{L}__{t}"] = (t, decal(L, segs_t, 1e9))
        tuv = uv_of(segs_t)
        for x, fn in BM.SURF_FN.items():
            derive[f"surf_{x}__{t}"] = (t, BM.surf_layer(fn, tuv, True))
            derive[f"cracks_{x}__{t}"] = (t, BM.crack_layer(fn, tuv, True))
        for o in HEAD_OVERLAYS:
            derive[f"{o}__{t}"] = (t, BM.ovl_layer(BM.OVL_FN[o], tuv, True))

    # ---- mane: a thick ruff of tufts round the neck, framing the head from the front
    neck_top = R["neck0"] + up * 1.5
    nk = R["skull"] + hturn @ v(0, -.6, -2.0)
    fwd_ = unit(nk - neck_top)
    for i in range(7):
        t = i / 6
        q = neck_top + (nk - neck_top) * t
        for a_ in np.linspace(-2.9, 2.9, 11):
            ray = up * math.cos(a_) + side * math.sin(a_)
            ln = (7.0 + 3.0 * math.sin(math.pi * t)) * (1 - .18 * abs(math.sin(i * 1.7 + a_ * 2.3)))
            if abs(a_) > 2.2:
                ln *= .7
            prims["mane"].append(C("mane", q + ray * 3.0, q + ray * (3.0 + ln) - fwd_ * (1.8 + 1.2 * t), 2.6, .7,
                                   blend=1.0, shade=fur))
    # ---- spines down the back, in each style
    back = [torso(v(0, 18.0 + 6.0, z)) for z in np.linspace(-14, 12, 14)]
    for i, q in enumerate(back):
        dorsal = up
        if i % 2 == 0 and i >= 6:
            prims["spines_crest"].append(C("spines_crest", q - dorsal * 1.2, q + dorsal * 4.4, 1.45, .2))
        if i >= 6:
            hgt = 2.6 + 1.6 * abs(math.sin(i * .9))
            prims["spines_fin"].append(C("spines_fin", q - dorsal * 1.2, q + dorsal * hgt, .9, .55))
            if i % 2 == 0:
                prims["spines_fin"].append(C("spines_fin", q - dorsal * 1.2, q + dorsal * (hgt + 1.4), .5, .15))
            for sg in (1, -1):
                tip = q + (dorsal * .85 + side * sg * .5 - turn @ v(0, 0, .35)) * 6.0
                prims["spines_quills"].append(C("spines_quills", q - dorsal, tip, .55, .1))
        if i % 2 == 0:
            prims["spines_row"].append(C("spines_row", q - dorsal * 1.0, q + dorsal * 2.6, 1.45, .4))
    q = R["neck0"] + (R["skull"] - R["neck0"]) * .55
    t_ = unit(R["skull"] - R["neck0"])
    dd = unit(up - t_ * (up @ t_))
    sd = unit(np.cross(t_, dd))
    for a_ in np.linspace(-2.0, 2.0, 13):
        ray = dd * math.cos(a_) + sd * math.sin(a_)
        prims["spines_frill"].append(C("spines_frill", q + ray * 2.5, q + ray * (8.0 + math.cos(a_ * 3)) - t_ * 1.6, 1.1, .45))

    # ---- wings on the shoulders: beat slowly at rest, faster walking, spread wide to strike
    ph = tau * f / NF
    flap = {"idle": .85 + .3 * sin(ph), "move": .75 + .5 * sin(2 * ph)}.get(anim, 1.15 + .15 * sin(ph))
    bk = unit((turn @ v(0, 0, -1)) * v(1, 0, 1))
    wu = v(0, 1, 0)
    ws = unit(np.cross(bk, wu))
    for sx in (1, -1):
        root = torso(v(sx * 4.2, 23.0, 8.0))
        S_ = 1.7
        out_ = unit(ws * sx * math.cos(flap) * .7 + wu * math.sin(flap) + bk * .15)

        def fan(L, cnt, a0, a1, lens, r0, r1):
            for k in range(cnt):
                b = a0 + (a1 - a0) * k / max(cnt - 1, 1)
                dv = out_ * math.cos(b) + bk * math.sin(b)
                prims[L].append(C(L, root, root + dv * lens[k % len(lens)] * S_, r0, r1))
        fan("wings_feather", 11, -.3, 1.5, [11.0, 10.8, 10.4, 10.0, 9.4, 8.8, 8.2, 7.6, 7.0, 6.4, 5.8], 1.7, .8)
        wrist = root + (out_ * 6.5 + wu * 1.2) * S_
        prims["wings_bat"].append(C("wings_bat", root, wrist, 1.4, .9))
        for k, b in enumerate(np.linspace(-.1, 1.6, 4)):
            dv = out_ * math.cos(b) + bk * math.sin(b) - wu * .25
            tip = wrist + dv * (6.0 - k * .8) * S_
            prims["wings_bat"].append(C("wings_bat", wrist, tip, .8, .3))
            for m in range(1, 9):
                prims["wings_bat"].append(C("wings_bat", root + bk * (k * 1.2 * S_), wrist + (tip - wrist) * (m / 9), 1.1, .9))
        for k, (b, ln) in enumerate([(.25, 12.0), (.85, 9.0)]):
            dv = out_ * math.cos(b) + bk * math.sin(b)
            mid = root + dv * ln * .45 * S_
            prims["wings_insect"].append(C("wings_insect", root, mid, .7, 2.6))
            prims["wings_insect"].append(C("wings_insect", mid, root + dv * ln * S_, 2.6, .5))
        fan("wings_finwing", 9, -.2, 1.5, [6.5, 6.2, 5.8, 5.4, 5.0, 4.6, 4.2, 3.8, 3.4], 1.3, .8)

    # ---- solid overlays stuck on the back and flanks, hashed by place so they hold still
    def hi(i, salt):
        return (math.sin(i * 12.9898 + salt * 78.233) * 43758.5453) % 1.0

    for i, z in enumerate(np.linspace(-15, 13, 15)):
        q = torso(v(0, 18.0, z))
        r = 6.0
        for sg in (1, -1):
            k = i * 2 + (sg > 0)
            a_ = sg * (.35 + 1.0 * hi(k, 1))
            out = turn @ v(math.sin(a_), math.cos(a_), 0)
            if k % 3 == 0:
                c = q + out * (r * .9)
                rr = 1.4 + 1.2 * hi(k, 2)
                prims["ovl_rocks"].append(E("ovl_rocks", c, v(rr * 1.2, rr * .8, rr), blend=.5))
            if k % 3 == 2 and hi(k, 3) > .35:
                prims["ovl_boils"].append(S("ovl_boils", q + out * (r * .95), .8 + .7 * hi(k, 5)))
            if k % 2 == 0 and hi(k, 6) > .3:
                top = q + turn @ v(sg * 5.0, -2.0, 0)
                ln = 3.0 + 3.5 * hi(k, 7)
                prims["ovl_icicles"].append(C("ovl_icicles", top, top + v(0, -ln, 0), 1.1, .15))
        if i % 2 == 1 and -12 < z < 10:
            ring = [q + turn @ v(math.sin(a_), math.cos(a_), 0) * 6.6 for a_ in (-1.7, -.9, 0, .9, 1.7)]
            for a0, a1 in zip(ring, ring[1:]):
                prims["ovl_ribs"].append(C("ovl_ribs", a0, a1, .6, .6, blend=.3))

    # ---- flames along the back, smoke rising off it, sparks jumping
    for j, z in enumerate(np.linspace(-13, 11, 7)):
        base = torso(v(0, 22.5, z))
        upf = unit(up * .45 + v(0, .55, 0))
        big = j % 2 == 0
        hgt = (12.0 if big else 8.0) * (.7 + .3 * math.sin(2 * ph + j * 2.4))
        sh = lambda p, n, li, b=base, u_=upf, hh=hgt: BM.flame_shade(p, n, li, b, u_, hh)
        prev, r0 = base, (3.0 if big else 2.2)
        for k in range(1, 6):
            t = k / 5
            wave = math.sin(ph + j * 1.3 - t * 3.6) * (2.2 if big else 1.5) * t
            pt = base + upf * (hgt * t) + side * wave + v(0, 0, -.9 * t * t)
            prims["flames"].append(C("flames", prev, pt, r0 * (1.08 - (k - 1) / 5), r0 * (1.08 - k / 5) + .08,
                                     blend=.8, shade=sh))
            prev = pt
        rise = (f / NF + j * .37) % 1.0
        wr = (.95 if big else .7) * (1.0 - rise)
        if wr > .3:
            prims["flames"].append(S("flames", prev + upf * (1.2 + rise * 5.5) + side * math.sin(ph + j), wr,
                                     fixed=4 if rise < .5 else 5))
    for j, z in enumerate(np.linspace(-12, 10, 5)):
        q = torso(v(0, 23.5, z))
        for w in range(2):
            rise = (f / NF + j * .29 + w * .5) % 1.0
            c = q + v(0, 1.5 + rise * 10.0, 0) + v(math.sin(ph + j + w) * 1.8, 0, math.cos(ph + j * 1.7))
            sh = lambda p, n, li, c0=c, rr=rise: BM.smoke_shade(p, n, li, c0, rr)
            prims["ovl_smoke"] += [S("ovl_smoke", c, 1.6 + 1.8 * rise, blend=.8, shade=sh),
                                   S("ovl_smoke", c + v(1.4, 1.2 + rise, .5), 1.0 + 1.4 * rise, blend=.8, shade=sh),
                                   S("ovl_smoke", c + v(-1.2, 2.2 + rise, -.3), .8 + 1.0 * rise, blend=.8, shade=sh)]
    for j, z in enumerate(np.linspace(-12, 10, 5)):
        if hi(j + f * 5, 8) < .4:
            continue
        p0 = torso(v(0, 23.0, z))
        for k in range(4):
            jit = v(hi(j, 9 + k + f) - .5, .7, hi(j, 13 + k + f) - .5) * 4.2
            p1 = p0 + jit + (turn @ v(0, 0, 1)) * (1.6 if k % 2 else -1.6)
            prims["ovl_sparks"].append(C("ovl_sparks", p0, p1, .6, .45, fixed=6))
            p0 = p1

    return prims, derive, eye_anchor


# ---------------------------------------------------------------- eyes

def eye_layers(cam, eye_anchor):
    """Stamp each eye as a pixel disc where it sits on the face this frame: dark rim, bright
    iris, a slit pupil and a one-pixel shine (the serpent's readable eyes). An eye turned
    away from the camera is left out, so the back view shows none."""
    view = -cam.fwd
    for head, (skull, hturn) in eye_anchor.items():
        for kind, spots in EYE_SPOTS.items():
            idx = np.zeros((cam.h, cam.w), np.uint8)
            normals = np.zeros((cam.h, cam.w, 3), np.float32)
            depth = np.full((cam.h, cam.w), np.inf)
            eyes = []
            for x, y, z, size in spots:
                for sx in ((1, -1) if x else (1,)):
                    local = v(sx * x, y, z) * HS
                    facing = hturn @ unit(local * v(.8, .3, 1) + v(0, 0, 1.2))
                    if facing @ view < .2:
                        continue
                    p = skull + hturn @ local
                    c = cam.to_cam(p)
                    px = np.floor(cam.pivot + v(c[0], -c[1], 0)[:2] * cam.scale).astype(int)
                    eyes.append((px[0], px[1], size, c[2], facing @ cam.right))
            profile_side = 0
            for cx, cy, size, cz, lean in sorted(eyes, key=lambda e: e[3]):
                dy, dx = np.mgrid[-size:size + 1, -size:size + 1]
                rr = (size + .4) ** 2
                d2 = dx * dx + dy * dy
                m = d2 <= rr
                dx, dy, d2 = dx[m], dy[m], d2[m]
                px, py = cx + dx, cy + dy
                ok = (px >= 0) & (px < cam.w) & (py >= 0) & (py < cam.h)
                nz = np.sqrt(rr - d2)
                inner = size - 1
                pupil = int(np.sign(lean)) if abs(lean) > .6 and inner >= 1 else 0
                slots = np.full(dx.shape, 8)
                slots[d2 > (inner + .5) ** 2] = 3
                slots[(abs(dx - pupil) == 1) & (abs(dy) <= inner // 2) & (slots == 8) & (inner >= 2)] = 12
                slots[(dx == pupil) & (abs(dy) <= inner)] = 9
                cand = slots == 8
                if cand.any():
                    cand &= dy == dy[cand].min()
                    slots[cand & (dx == dx[cand].min())] = 14
                idx[py[ok], px[ok]] = slots[ok]
                normals[py[ok], px[ok]] = (np.stack([dx, -dy, nz], 1) / np.sqrt(rr))[ok]
                depth[py[ok], px[ok]] = 400 - cz - (nz / cam.scale)[ok]
            yield f"{kind}__{head}", (idx, normals, depth)


# ---------------------------------------------------------------- rendering

def prim_points(p):
    """Rough world points and radii that bound one primitive, for the crop."""
    a = p.args
    if p.kind == "ellipsoid":
        c = np.asarray(a[0], float)
        if p.xform is not None:
            c = p.center + p.xform @ (c - p.center)
        return [(c, float(np.max(a[1])))]
    if p.kind == "sphere":
        return [(np.asarray(a[0], float), a[1])]
    return [(np.asarray(a[0], float), a[2]), (np.asarray(a[1], float), a[3])]


def render_frame(anim, facing, f, ss=2, layers=None):
    """Render one frame into full-size canvases. Marches only the crop around this frame's
    shapes (the Mantis trick) and fails loudly if anything would be clipped."""
    prims, derive, eye_anchor = model(anim, f)
    order = [L for L in ORDER if L not in EYES and (layers is None or L in layers
                                                     or (L in derive and derive[L][0] in layers))]
    yaw = FACINGS[facing]
    full = Camera(W, H, PIVOT, yaw=yaw, pitch=PITCH, scale=SCALE, ss=ss)
    pts = []
    for L in order:
        for pr in prims[L]:
            for c, r in prim_points(pr):
                xy = full.to_cam(c)[:2] * [SCALE, -SCALE] + PIVOT
                pad = SCALE * (r + 3)
                pts += [xy - pad, xy + pad]
    x0, y0 = np.floor(np.min(pts, axis=0)).astype(int)
    x1, y1 = np.ceil(np.max(pts, axis=0)).astype(int)
    x0, y0 = max(x0, 0), max(y0, 0)
    x1, y1 = min(x1, W), min(y1, H)
    cam = Camera(x1 - x0, y1 - y0, (PIVOT[0] - x0, PIVOT[1] - y0), yaw=yaw, pitch=PITCH, scale=SCALE, ss=ss)
    allp = sum((prims[L] for L in order), [])
    th = {L: 2 for L in order[1:]}
    th.update({L: 1 for L in order if L.startswith("mouth") or L == "claws"})
    res = render_layers(allp, cam, order, thresh=th, decals={L: 1 for L in PAINTED}, cut_by=CUT_BY, derive=derive)
    out = {}
    for L, (idx, n, d) in res.items():
        j, i = np.nonzero(idx)
        if len(i) and min((i + x0).min(), (j + y0).min(), W - 1 - (i + x0).max(), H - 1 - (j + y0).max()) < 1:
            raise ValueError(f"Clipped {L} in {anim} {facing} {f}")
        I = np.zeros((H, W), np.uint8)
        N = np.zeros((H, W, 3), np.float32)
        D = np.full((H, W), np.inf)
        I[y0:y1, x0:x1], N[y0:y1, x0:x1], D[y0:y1, x0:x1] = idx, n, d
        out[L] = (I, N, D)
    if layers is None or any(L.startswith("eyes") for L in layers):
        out.update(eye_layers(full, eye_anchor))
    return out


def _job(job):
    anim, facing, f = job
    res = render_frame(anim, facing, f)
    return {L: (idx, None if L in PAINTED else n) for L, (idx, n, d) in res.items()}


def palette_row(L):
    base = L.split("__")[0]
    if base.startswith("eyes_") or base.startswith("ovl_eyes"):
        return "eyes"
    if base.startswith("cracks_"):
        return "fill"
    if base == "ovl_sparks":
        return "belly"
    if base in ("ovl_veins", "mane"):
        return "stripes"
    if base.startswith(("head_", "surf_", "ovl_", "wings_", "tail_")) or base in ("body", "flames"):
        return "body"
    if base.startswith("belly"):
        return "belly"
    if base.startswith(("stripes", "spots")):
        return "stripes"
    if base.startswith(("spines", "horn")):
        return "horns"
    return "organics"


def build(verbose=True):
    from multiprocessing import Pool
    OUT.mkdir(parents=True, exist_ok=True)
    rows = [(a, d) for a in ANIMS for d in FACINGS]
    sheets = {L: (np.zeros((len(rows) * H, NF * W), np.uint8),
                  None if L in PAINTED else np.zeros((len(rows) * H, NF * W, 3), np.float32)) for L in ORDER}
    jobs = [(a, d, f) for a, d in rows for f in range(NF)]
    with Pool(min(4, os.cpu_count() or 1)) as pool:
        for (a, d, f), res in zip(jobs, pool.imap(_job, jobs)):
            r = rows.index((a, d))
            for L, (idx, n) in res.items():
                si, sn = sheets[L]
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = idx
                if sn is not None:
                    sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = n
            if verbose:
                print("cat", a, d, f, flush=True)
    for L, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(OUT / f"{L}.png")
        if sn is not None:
            Image.fromarray(normal_to_rgb(sn, si > 0)).save(OUT / f"{L}_n.png")
    keep = {f"{L}.png" for L in ORDER} | {f"{L}_n.png" for L in ORDER if L not in PAINTED} | {"sheet.json"}
    for old in os.listdir(OUT):
        if old.endswith(".png") and old not in keep:
            os.remove(OUT / old)
    layout = dict(cell=[W, H], pivot=list(PIVOT), cols=NF,
                  rows=[dict(anim=a, facing=d, frames=NF, fps=ANIMS[a]) for a, d in rows],
                  layers=ORDER, heads=list(HEADS), head_parts=list(HEAD_PARTS),
                  horn_styles=list(HORN_STYLES), spine_styles=list(SPINE_STYLES), wing_styles=list(WING_STYLES),
                  tail_styles=list(TAIL_STYLES), tail_looks=list(TAIL_LOOKS),
                  patterns={k: list(v_) for k, v_ in PATTERN_SETS.items()}, eyes=list(EYE_COUNTS),
                  palette_layer={L: palette_row(L) for L in ORDER},
                  surfaces=list(SURFACES), head_looks=list(HEAD_LOOKS), materials=MATERIALS,
                  organics_slots={"10": "mouth", "11": "fang and claw"},
                  eye_slots={"3": "lid", "8": "iris", "9": "slit", "12": "round pupil", "14": "shine"})
    (OUT / "sheet.json").write_text(json.dumps(layout, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    import sys
    import time
    t0 = time.time()
    if "--anatomy-study" in sys.argv:
        import cat_previews
        cat_previews.anatomy_study()
    else:
        build()
    print(round(time.time() - t0), "s")
