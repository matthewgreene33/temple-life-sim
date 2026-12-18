"""Great Serpent slither (move) on the approved Colossus (foundation E).

The body keeps E's own arc length, taper and head size, laid flat on the ground. A narrow
lateral wave starts behind the neck and travels to the tail while the head stays steady
("reduced sway"). Loop: --n frames at 10 fps.

  python slither.py out_dir --n 8 --amp 36 --lam 165 --sway 0.6 --ramp 70 --w 288 --h 216 --py 124 --views battle [--head viper]
  python slither.py out_dir --n 8 --amp 36 --lam 165 --sway 0.6 --ramp 70 --w 464 --h 176 --py 130 --views side [--head viper]
"""
import sys, math, json, argparse
from pathlib import Path
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parent))
import foundations as F
import colossus as K

# Serpent E, the Ancient Colossus: its own body length, thickness along the body and
# head size, taken from its rest spine, laid out flat on the ground and set moving.
BASE = 'E'
_, HEAD_SCALE, _data = F.PROFILES[BASE]
_q, _r, _arc, _, _ = F.make_spine(_data)
L = float(_arc[-1])            # body arc length, tail tip to neck socket
HEAD_Z = 126.0                 # neck socket stays here; the body trails back along -z
LIFT = 9.0                     # neck raised a little off the ground, head carried low
LIFT_LEN = 34.0

def radius(u):
    # u: 0 tail tip .. 1 neck socket, the Colossus's own taper
    return float(np.interp(u * L, _arc, _r))

def spine_points(phase, amp=17.0, lam=95.0, head_sway=0.0, ramp=60.0, n_ctrl=48):
    d = np.linspace(0, L * 1.6, 4000)            # distance back from the neck along z
    # amplitude: zero at the neck, ramps in behind it, full through the trunk and tail
    a = amp * np.clip(d / ramp, 0, 1) ** 1.5
    x = a * np.sin(2 * math.pi * d / lam - phase) + head_sway * np.sin(phase) * np.clip(1 - d / ramp, 0, 1)
    z = HEAD_Z - d
    arc = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(z)))]
    s = np.linspace(0, L, n_ctrl)                # arc from the neck
    cx = np.interp(s, arc, x); cz = np.interp(s, arc, z)
    out = []
    for si, xi, zi in zip(s, cx, cz):
        u = 1 - si / L
        r = radius(u)
        lift = LIFT * max(0.0, 1 - si / LIFT_LEN) ** 2
        out.append((xi, .86 * r + .12 + lift, zi, r))
    return out[::-1]                              # tail -> neck

def frames(n=8, head='lantern', **kw):
    # the tongue tastes the air once per loop, like the legacy move row
    flick = {n // 2: .6, n // 2 + 1: 1.0, n // 2 + 2: .5} if n >= 6 else {}
    return [K.model(spine_points(2 * math.pi * f / n, **kw), head=head, tongue=flick.get(f, 0))
            for f in range(n)]

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('out'); ap.add_argument('--n', type=int, default=8)
    ap.add_argument('--amp', type=float, default=17.0); ap.add_argument('--lam', type=float, default=95.0)
    ap.add_argument('--sway', type=float, default=0.0); ap.add_argument('--ramp', type=float, default=60.0)
    ap.add_argument('--views', default='battle,side'); ap.add_argument('--head', default='lantern', choices=list(K.HEADSPEC)); ap.add_argument('--w', type=int, default=0); ap.add_argument('--h', type=int, default=0); ap.add_argument('--py', type=int, default=0)
    a = ap.parse_args(); out = Path(a.out); out.mkdir(parents=True, exist_ok=True)
    if a.w:
        F.W = a.w; F.PIVOT = (a.w // 2, F.PIVOT[1])
    if a.h:
        F.H = a.h
    if a.py:
        F.PIVOT = (F.PIVOT[0], a.py)
    ms = frames(a.n, head=a.head, amp=a.amp, lam=a.lam, head_sway=a.sway, ramp=a.ramp)
    for view in a.views.split(','):
        yaw = F.VIEWS[view]
        for i, m in enumerate(ms):
            im = K.paint(m, F.capture(m, yaw)); im.save(out / f'{view}_{i}.png'); print(view, i, im.getbbox(), flush=True)
