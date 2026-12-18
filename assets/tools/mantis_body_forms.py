"""Approved Mantis body silhouettes, art-only pose adapters.

Use body_model(form, anim, frame) to obtain actual SDF anatomy layers.
All six shapes share the existing joint anchors and planted foot targets.
This does not change gameplay, trait generation or the runtime motion sheet.
"""
import numpy as np
from beast_mantis import model, pose, v
from sdf3d import C, E, rot_x, rot_y

# width, height, length, upward arch, thorax thickness, leg thickness
BODY_FORMS = {
    "classic": (1., 1., 1., 0., 1., 1.),
    "broad": (1.60, 1.24, .90, 0., 1., 1.),
    "tapered": (.77, .88, 1.45, 0., 1., 1.),
    "bruiser": (1.10, 1.26, .76, 0., 1.62, 1.70),
    "leaf": (1.92, .44, 1.16, 0., .92, .93),
    "arched": (.97, 1.06, 1.03, 12., 1.02, 1.12),
}

def body_model(form="classic", anim="idle", frame=0):
    width, height, length, arch, chest, legs = BODY_FORMS[form]
    parts = model(anim, frame, anatomy=True)
    if form == "classic":
        return parts
    _, pitch, yaw, _ = pose(anim, frame)
    tail = rot_y(-yaw*.45) @ rot_x(pitch*.36)
    root = parts["body"][0].args[0]
    for i in range(7):
        p = parts["body"][i]
        c, r = p.args
        q = (c-root) @ tail
        q[2] *= length
        taper = 1-.18*i/6 if length > 1 else 1.
        radius = (r[0]*width*taper, r[1]*height*taper, r[2]*length)
        center = root + tail @ q
        orient = tail
        if arch:
            t = i/6
            center = center + tail @ v(0, arch*t*t, 0)
            orient = tail @ rot_x(np.degrees(np.arctan2(2*arch*t, 24*length)))
        parts["body"][i] = E("body", center, radius, xform=orient, center=center)
    for i in range(7, len(parts["body"])):
        old = parts["body"][i]
        a, b, ra, rb = old.args
        scale = chest if i < 9 else legs
        if scale != 1.:
            parts["body"][i] = C("body", a, b, ra*scale, rb*scale, blend=old.blend)
    return parts
