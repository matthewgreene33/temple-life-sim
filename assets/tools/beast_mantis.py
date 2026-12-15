"""Plain Mantis, idle frame zero. Run this file to rebuild all four views.

Keep the review sheet separate from mantis/ so BeastLook.has_art does not
replace live beasts with a single static frame before their layers exist.
"""
import json
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

from sdf3d import C, E, Camera, index_to_grey, normal_to_rgb, render_layers

OUT = Path(__file__).resolve().parents[1] / "generated/beasts/mantis_preview"
W, H = 128, 128
PIVOT = (64, 102)
FACINGS = {"down": 0, "left": -90, "right": 90, "up": 180}


def model():
    # +Y is up, +Z toward the viewer. Four walking legs and two grasping arms.
    body = []

    def link(a, b, r, tip, **kw):
        body.append(C("body", a, b, r, tip, **kw))

    def oval(center, radii, **kw):
        body.append(E("body", center, radii, **kw))

    # Overlapping abdominal plates narrow toward the raised tip.
    for i, radius in enumerate((5, 6, 6.6, 6.4, 5.6, 4.2, 2.6)):
        oval((0, 18 + i * 1.1, -5 - i * 4), (radius, radius * .86, 5))
    link((0, 18, -4), (0, 37, 9), 4.6, 3.4, blend=1)
    link((0, 34, 7), (0, 44, 13), 4.6, 2.7)
    oval((0, 46, 14), (8, 4.8, 5))
    link((0, 46, 15), (0, 41, 18), 5, 2, blend=1)

    for s in (-1, 1):
        # Broad eye lobes, pointed jaw and fine swept antennae.
        oval((s*7, 47, 16), (3.8, 4.3, 3.8))
        link((s*2, 42, 18), (s*.8, 39, 19), 1.4, .55)
        link((s*3, 49, 15), (s*10, 60, 17), 1, .8)
        link((s*10, 60, 17), (s*17, 65, 22), .8, .58)

        for z, knee, foot in ((0, (15, 24, 7), (23, 1, 13)),
                              (-7, (19, 28, -16), (26, 1, -26))):
            stride = s * (3 if z == 0 else -3)
            k = (s*knee[0], knee[1], knee[2] + stride)
            f = (s*foot[0], foot[1], foot[2] + 1.6*stride)
            link((s*2, 17, z), k, 2.6, 1.7)
            link(k, f, 1.55, .85)
            link(f, (f[0]+s*3, .6, f[2]+4), 1, .5)

        # Elbow, thick foreleg, then the folded serrated inner edge.
        elbow, wrist = (s*12, 19, 15), (s*18, 41, 25)
        link((s*3, 34, 8), elbow, 2.6, 1.9)
        link(elbow, (s*16, 30, 21), 2.1, 3.7)
        link((s*16, 30, 21), wrist, 3.7, 2)
        link(wrist, (s*10, 30, 32), 2.2, 1.6)
        link((s*10, 30, 32), (s*5, 20, 29), 1.6, .25)
        for i in range(3):
            link((s*(11-i*1.5), 32-i*2.8, 31), (s*(13-i*1.5), 29-i*2.8, 28), 1, .25)
    return body


def render_frame(facing):
    cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=24, scale=1.4, ss=2)
    idx, normals, _ = render_layers(model(), cam, ["body"])["body"]
    y, x = np.nonzero(idx)
    if min(x.min(), y.min(), W-1-x.max(), H-1-y.max()) < 1:
        raise ValueError(f"Clipped mantis facing {facing}")
    return idx, normals


def build():
    with Pool(len(FACINGS)) as pool:
        frames = pool.map(render_frame, FACINGS)
    indices, normals = (np.concatenate(items) for items in zip(*frames))
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(index_to_grey(indices)).save(OUT / "body.png")
    Image.fromarray(normal_to_rgb(normals, indices > 0)).save(OUT / "body_n.png")
    sheet = dict(cell=[W, H], pivot=PIVOT, cols=1, layers=["body"],
                 palette_layer={"body": "body"},
                 rows=[dict(anim="idle", facing=f, frames=1, fps=5) for f in FACINGS])
    (OUT / "sheet.json").write_text(json.dumps(sheet, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    build()
