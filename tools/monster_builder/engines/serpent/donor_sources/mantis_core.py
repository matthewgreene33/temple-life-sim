"""Mantis pose and motion study. Run with Python to rebuild the review sheet.

All poses use the same skeleton. Axes are +Y up and +Z forward. Keep this
sheet separate from the static mantis_preview and the final playable base.
"""
import json
from math import sin, cos, tau
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

from sdf3d import C, E, Camera, index_to_grey, normal_to_rgb, render_layers, rot_x, rot_y, rot_z

OUT = Path(__file__).resolve().parents[1] / "generated/beasts/mantis_motion"
W, H = 240, 192
PIVOT = (120, 138)
SCALE = 1.4
FACINGS = {"down": 0, "left": -90, "right": 90, "up": 180}
ANIMS = {"idle": 5, "move": 10, "scythe": 10, "praying": 10}
NF = 6
LAYERS = ("body", "arm_left", "arm_right", "arm_left_front")
# Art-only anatomy study: keep the existing motion-sheet interface unchanged.
ANATOMY_LAYERS = ("body", "head", "eyes", "mandibles", "antennae", "arm_left", "arm_right")


def v(x, y, z):
    return np.array([x, y, z], dtype=float)


def pose(anim, frame):
    phase = tau * frame / NF
    sway, lift = sin(phase), sin(2 * phase)
    if anim == "idle":
        return v(0, .45 * lift, .5 * sway), 3 * sway, 3 * sway, 4 * lift
    if anim == "move":
        return v(1.4 * sway, -1 + cos(2 * phase), 0), 8 + 3 * lift, 6 * sway, 5 * sway
    # Gather, load, hold, strike, follow through, settle. The hooked sweep
    # twists the thorax. The paired strike drives straight ahead.
    pitch = (-5, -14, -12, 15, 10, 2)[frame]
    yaw = (6, 20, 26, -12, -24, -6)[frame] if anim == "scythe" else 0
    shift = (-1, -4, -4, 4, 3, 0)[frame]
    compress = (-1, -4, -5, -2.4, -3.5, -1)[frame]
    return v(0, compress, shift), pitch, yaw, (3, 9, 11, -12, -8, 1)[frame]


def leg(sign, rear, shift, anim, frame):
    # Opposite corners swing together. Three planted intervals travel back
    # the same distance each frame, then the foot lifts for its return.
    z = -7 if rear else 0
    rest = v(sign * 2, 17, z)
    stride = sign * (-3 if rear else 3)
    knee = v(sign * 19, 28, -16) if rear else v(sign * 15, 24, 7)
    foot = v(sign * 26, 1, -26) if rear else v(sign * 23, 1, 13)
    knee[2] += stride
    foot[2] += 1.6 * stride
    upper = np.linalg.norm(knee - rest)
    lower = np.linalg.norm(knee - foot)
    hip = rest + shift
    if anim == "move":
        i = (frame + (3 if stride < 0 else 0)) % NF
        foot[2] += (6, 2, -2, -6, -3, 3)[i] - 1.6 * stride
        foot[1] += (0, 0, 0, 0, 5, 4)[i]
    # Two-link inverse kinematics. Bend toward the resting knee.
    axis = foot - hip
    length = np.linalg.norm(axis)
    axis /= length
    along = (upper**2 - lower**2 + length**2) / (2 * length)
    bend = knee - hip
    bend -= axis * (bend @ axis)
    height = np.sqrt(max(0, upper**2 - along**2))
    joint = hip + along * axis + height * bend / np.linalg.norm(bend)
    return hip, joint, foot


def arm_angles(anim, frame, sign):
    # Absolute segment pitch and sweep in the local thorax frame.
    wave = sin(tau * frame / NF)
    if anim == "idle":
        return 0, -4*wave, 0, 4*wave, 0
    if anim == "move":
        return -8*sign*wave, 6*sign*wave, 0, 10*sign*wave, 0
    if anim == "praying":
        return [(-3, -3, -6, 0, 8), (7, -12, -13, 4, 20),
                (-4, -4, -13, -6, 14), (-56, 57, -10, -80, 15),
                (-25, 29, -8, -35, 14), (-6, 8, -2, -6, 3)][frame]
    if sign < 0:
        return 0, -10*wave, 0, 14*wave, 0
    return [(-6, 1, 8, -10, 0), (-16, 13, 34, -38, 16),
            (-32, 37, 40, -65, 24), (-53, 58, -5, -75, 5),
            (-31, 49, -23, -34, -8), (-7, 13, -11, -9, 0)][frame]


def model(anim="idle", frame=0, *, anatomy=False):
    """Use the same skeleton for the motion sheet and the separate art study."""
    shift, pitch, yaw, flick = pose(anim, frame)
    base = v(0, 18, -4)
    turn = rot_y(yaw) @ rot_x(pitch)
    parts = {name: [] for name in (ANATOMY_LAYERS if anatomy else LAYERS[:3])}
    body = parts["body"]

    def chest(point):
        return base + shift + turn @ (point - base)

    def layer(name):
        return name if anatomy else "body"

    def oval(center, radii, name="body"):
        key = layer(name)
        parts[key].append(E(key, center, radii))

    def cone(name, a, b, ra, rb, **kwargs):
        key = layer(name)
        parts[key].append(C(key, a, b, ra, rb, **kwargs))

    # Abdomen counterbalances the raised thorax.
    tail = rot_y(-yaw * .45) @ rot_x(pitch * .36)
    for i, radius in enumerate((5, 6, 6.6, 6.4, 5.6, 4.2, 2.6)):
        oval(base + shift + tail @ v(0, i*1.1, -1-i*4), (radius, radius*.86, 5))
    body.append(C("body", base+shift, chest(v(0, 37, 9)), 4.6, 3.4, blend=1))
    body.append(C("body", chest(v(0, 34, 7)), chest(v(0, 44, 13)), 4.6, 2.7))
    skull = chest(v(0, 46, 14))
    gaze = rot_y(yaw*.4) @ rot_x(pitch*.3) @ rot_z(flick*.55)

    def head(x, y, z):
        return skull + gaze @ v(x, y, z)

    oval(skull, (8, 4.8, 5), "head")
    cone("head", head(0, 0, 1), head(0, -5, 4), 5, 2, blend=1)
    for s in (-1, 1):
        oval(head(s*7, 1, 2), (3.8, 4.3, 3.8), "eyes")
        cone("mandibles", head(s*2, -4, 4), head(s*.8, -7, 5), 1.4, .55)
        root = head(s*3, 3, 1)
        mid = root + gaze @ rot_z(flick*s) @ v(s*7, 11, 2)
        tip = mid + gaze @ rot_x(2*flick) @ rot_z(flick*s) @ v(s*7, 5, 5)
        cone("antennae", root, mid, 1, .8)
        cone("antennae", mid, tip, .8, .58)
        for rear in (False, True):
            hip, knee, foot = leg(s, rear, shift, anim, frame)
            body.extend([C("body", hip, knee, 2.6, 1.7), C("body", knee, foot, 1.55, .85),
                         C("body", foot, foot+v(s*3, -.4, 4), 1, .5)])

        name = "arm_left" if s > 0 else "arm_right"
        arm = parts[name]
        a, b, sweep, c, hook = arm_angles(anim, frame, s)
        shoulder = chest(v(s*3, 34, 8))
        elbow = shoulder + turn @ rot_x(a) @ v(s*9, -15, 7)
        fore = turn @ rot_y(s*sweep) @ rot_x(b)
        bulge = elbow + fore @ v(s*4, 11, 6)
        wrist = elbow + fore @ v(s*6, 22, 10)
        blade = turn @ rot_y(s*hook) @ rot_x(c)
        joint = wrist + blade @ v(-s*8, -11, 7)
        claw = wrist + blade @ v(-s*13, -21, 4)
        arm.extend([C(name, shoulder, elbow, 2.6, 1.9), C(name, elbow, bulge, 2.1, 3.7),
                    C(name, bulge, wrist, 3.7, 2), C(name, wrist, joint, 2.2, 1.6),
                    C(name, joint, claw, 1.6, .25)])
        for i in range(3):
            tooth = wrist + blade @ v(-s*(7+i*1.5), -9-i*2.8, 6)
            arm.append(C(name, tooth, tooth + blade @ v(s*2, -3, -3), 1, .25))
    return parts


def render_part(name, prims, yaw):
    # March only the projected bounds of this layer. The full canvas needs
    # space for outstretched arms even when they are folded against the body.
    cam = Camera(W, H, PIVOT, yaw=yaw, pitch=24, scale=SCALE, ss=2)
    bounds = []
    for p in prims:
        if p.kind == "ellipsoid":
            points = [(p.args[0], max(p.args[1]))]
        else:
            a, b, r, t = p.args
            points = [(a, r), (b, t)]
        for point, radius in points:
            xy = cam.to_cam(point)[:2] * [SCALE, -SCALE] + PIVOT
            pad = SCALE * radius + 3
            bounds.extend([xy-pad, xy+pad])
    x, y = np.floor(np.min(bounds, axis=0)).astype(int)
    x2, y2 = np.ceil(np.max(bounds, axis=0)).astype(int)
    cam = Camera(x2-x, y2-y, (PIVOT[0]-x, PIVOT[1]-y), yaw=yaw, pitch=24, scale=SCALE, ss=2)
    tile, normal, depth = render_layers(prims, cam, [name])[name]
    j, i = np.nonzero(tile)
    if min((i+x).min(), (j+y).min(), W-1-(i+x).max(), H-1-(j+y).max()) < 1:
        raise ValueError(f"Clipped {name} facing {yaw}")
    idx = np.zeros((H, W), np.uint8)
    n = np.zeros((H, W, 3), np.float32)
    d = np.full((H, W), np.inf)
    idx[y+j, x+i], n[y+j, x+i], d[y+j, x+i] = tile[j, i], normal[j, i], depth[j, i]
    return idx, n, d


def render_frame(job):
    anim, facing, frame = job
    parts = model(anim, frame)
    layers = {k: render_part(k, ps, FACINGS[facing]) for k, ps in parts.items()}
    # Both arms are removable. Keep every pixel behind the other arm, and
    # split the left arm at crossings so either can disappear without holes.
    for key in ("arm_left", "arm_right"):
        idx, _, depth = layers[key]
        idx[depth > layers["body"][2]] = 0
    left, normals, dl = layers["arm_left"]
    right, _, dr = layers["arm_right"]
    front = (right > 0) & (dl < dr)
    layers["arm_left_front"] = (np.where(front, left, 0), normals, dl)
    left[front] = 0
    return {k: (index_to_grey(i), normal_to_rgb(n, i > 0)) for k, (i, n, _) in layers.items()}


def build():
    rows = [(a, d) for a in ANIMS for d in FACINGS]
    size = (W*NF, H*len(rows))
    sheets = {k: (Image.new("RGBA", size), Image.new("RGBA", size)) for k in LAYERS}
    jobs = [(a, d, f) for d in ("right", "down", "left", "up") for a in ANIMS for f in range(NF)]
    with Pool(4) as pool:
        for job, layers in zip(jobs, pool.imap(render_frame, jobs)):
            a, d, f = job
            origin = (f*W, rows.index((a, d))*H)
            for key, images in layers.items():
                for sheet, pixels in zip(sheets[key], images):
                    sheet.paste(Image.fromarray(pixels), origin)
            print(a, d, f, flush=True)
    OUT.mkdir(parents=True, exist_ok=True)
    for key, (sheet, normal) in sheets.items():
        sheet.save(OUT / f"{key}.png")
        normal.save(OUT / f"{key}_n.png")
    layout = dict(cell=[W, H], pivot=PIVOT, cols=NF, layers=LAYERS,
                  palette_layer={k: "body" for k in LAYERS},
                  rows=[dict(anim=a, facing=d, frames=NF, fps=ANIMS[a]) for a, d in rows])
    (OUT / "sheet.json").write_text(json.dumps(layout, indent=1) + "\n", encoding="utf-8")


def anatomy_study(anim="idle", frame=0):
    """Render a four-facing art review; does not replace any game assets.

    Raw removable parts retain pixels hidden by other parts. Compose with
    depth rather than a fixed painter order, so turning or removing an arm
    never punches a hole in the head, eyes or another arm.
    """
    from PIL import ImageDraw
    dest = OUT.with_name("mantis_anatomy_study")
    dest.mkdir(parents=True, exist_ok=True)
    # Deliberately neutral grey-index ramps for shape review.
    shades = np.array([0, 31, 66, 96, 134, 177, 217, 245] + [180]*8,
                      dtype=np.uint8)
    cell_h = H + 22
    board = Image.new("RGB", (W*len(FACINGS), cell_h*(len(ANATOMY_LAYERS)+1)),
                      (38, 40, 43))
    draw = ImageDraw.Draw(board)

    def tile(idx):
        rgba = np.repeat(shades[idx][..., None], 4, axis=-1)
        rgba[..., 3] = np.where(idx > 0, 255, 0)
        return Image.fromarray(rgba)

    def show(idx, col, row, label):
        im = tile(idx)
        origin = (col*W, row*cell_h)
        board.paste(im, origin, im)
        draw.text((origin[0]+8, origin[1]+H+3), label, fill=(225, 225, 225))

    for col, (facing, yaw) in enumerate(FACINGS.items()):
        parts = model(anim, frame, anatomy=True)
        best = np.full((H, W), np.inf)
        composite = np.zeros((H, W), np.uint8)
        for row, name in enumerate(ANATOMY_LAYERS, 1):
            idx, n, depth = render_part(name, parts[name], yaw)
            visible = (idx > 0) & (depth < best)
            composite[visible] = idx[visible]
            best[visible] = depth[visible]
            show(idx, col, row, name)
            # Keep raw parts and depth alongside the contact sheet for the
            # next art pass; none of these are runtime sprite sheets.
            stem = dest / f"{anim}_{frame}_{facing}_{name}"
            Image.fromarray(index_to_grey(idx)).save(stem.with_suffix(".png"))
            Image.fromarray(normal_to_rgb(n, idx > 0)).save(
                stem.with_name(stem.name + "_n.png"))
            np.save(stem.with_suffix(".npy"), depth)
        show(composite, col, 0, facing)
    board.save(dest / f"{anim}_{frame}_review.png")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--anatomy-study", action="store_true")
    parser.add_argument("--anim", choices=ANIMS, default="idle")
    parser.add_argument("--frame", type=int, choices=range(NF), default=0)
    args = parser.parse_args()
    if args.anatomy_study:
        anatomy_study(args.anim, args.frame)
    else:
        build()


