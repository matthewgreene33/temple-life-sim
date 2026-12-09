"""Extra sprite part layers: held weapons, headwear, hair ornaments, earrings,
neckwear, hip/back gear, robe trim and face marks.

Same idea as disciple.py: every part is a few 3D shapes on the shared
skeleton, rendered in grey index form and recoloured by palette rows, so each
layer is independently swappable (steel / hilt metal / grip wrap / tassel silk
are four separate colour choices on one sword).

Palette slot conventions (16-slot rows, see palettes.py):
  main ramp 1..7 = the part's body colour; fixed slots 8.. are per-family.
Shade functions force a slot by returning 10 + slot.
"""
import math
import numpy as np
from sdf3d import Prim, E, S, C, K, B
import disciple as D

V = lambda *a: np.array(a, float)


def fx(slot):
    """shade fn: force palette slot `slot` on a prim."""
    return lambda p, n, li: np.full(len(li), 10.0 + slot)


# --------------------------------------------------------- local-frame helper

class Frame:
    """A local coordinate frame (x = width, y = along u, z = thickness) so
    parts can be modelled upright and then posed on the skeleton."""

    def __init__(self, O, u, w=None):
        self.O = np.asarray(O, float)
        u = np.asarray(u, float)
        u = u / np.linalg.norm(u)
        w = V(1, 0, 0) if w is None else np.asarray(w, float)
        w = w - (w @ u) * u
        w = w / np.linalg.norm(w)
        self.M = np.stack([w, u, np.cross(w, u)])

    def local(self, p):
        return (p - self.O) @ self.M.T

    def world(self, l):
        return self.O + np.asarray(l, float) @ self.M

    def _kw(self):
        return dict(xform=self.M.T, center=self.O)

    def E(self, layer, c, r, **kw):
        return E(layer, self.O + V(*c), r, **self._kw(), **kw)

    def S(self, layer, c, r, **kw):
        return S(layer, self.O + V(*c), r, **self._kw(), **kw)

    def C(self, layer, a, b, r1, r2=None, **kw):
        return C(layer, self.O + V(*a), self.O + V(*b), r1, r2, **self._kw(), **kw)

    def K(self, layer, a, b, r1, r2=None, rr=0.6, **kw):
        return K(layer, self.O + V(*a), self.O + V(*b), r1, r2, rr=rr, **self._kw(), **kw)

    def B(self, layer, c, half, r=0.0, **kw):
        return B(layer, self.O + V(*c), half, r, **self._kw(), **kw)


# ----------------------------------------------------------------- weapons

BLADES = ['jian', 'dao', 'liuye', 'dadao', 'dagger']
HILTS = ['disc', 'wing', 'cloud', 'ring']
TASSELS = ['short', 'long', 'bead']


def wield(b, J, side='R'):
    """Frame at the hand holding a weapon: blade points up and a little
    forward, following the forearm so it swings with the walk cycle."""
    el, wr = J['elbow' + side], J['wrist' + side]
    f = wr - el
    f = f / np.linalg.norm(f)
    ang = math.atan2(f[2], -f[1])
    tilt = math.radians(34) - ang
    out = -1.0 if side == 'R' else 1.0
    if 'blade_ang' in J:
        # Attack poses aim the blade directly and turn its flat to the side,
        # so a side-on swing shows the whole blade instead of its edge.
        tilt = math.radians(J['blade_ang'])
        u = V(0, math.cos(tilt), math.sin(tilt))
        return Frame(J['hand' + side] + u * 1.2, u, V(0, math.sin(tilt), -math.cos(tilt)))
    u = V(out * 0.2, math.cos(tilt), math.sin(tilt))
    return Frame(J['hand' + side] + V(out * 1.1, 1.0, 1.7), u)


class Blade(Prim):
    """Flat blade built from a width profile, a spine curve and a thickness
    profile (all functions of s in 0..1 along the blade)."""

    def __init__(self, layer, F, y0, length, hw, curve=0.0, t0=0.34, tip=0.1,
                 belly=0.0, leaf=0.0, taper=0.5, clip=False, spine=False, shade=None):
        super().__init__('blade', layer)
        self.F, self.y0, self.L, self.hw = F, y0, length, hw
        self.curve, self.t0, self.tip, self.belly, self.leaf = curve, t0, tip, belly, leaf
        self.taper, self.clip, self.spine = taper, clip, spine
        self.shade = shade

    def profile(self, s):
        hw = self.hw * (1 - self.taper * s)
        hw = hw * (1 + self.belly * np.sin(np.pi * np.clip(s * 0.9, 0, 1)))
        if self.leaf:
            hw = hw * (0.6 + self.leaf * np.sin(np.pi * np.clip(s, 0, 1) ** 0.8))
        tipf = np.clip((1 - s) / self.tip, 0, 1) ** (1.0 if self.clip else 0.8)
        return hw * tipf

    def sdf(self, p):
        q = self.F.local(p)
        y = q[:, 1]
        s = np.clip((y - self.y0) / self.L, 0, 1)
        cx = self.curve * self.L * s ** 2
        hw = self.profile(s)
        x = q[:, 0] - cx
        d2 = np.abs(x) - hw
        dy = np.maximum(self.y0 - y, y - (self.y0 + self.L))
        xn = np.clip(x / np.maximum(hw, 0.05), -1, 1)
        if self.spine:    # single edge: thick spine on +x, thin edge on -x
            th = self.t0 * (0.35 + 0.65 * (xn + 1) / 2)
        else:             # double edge: raised central ridge
            th = self.t0 * (1 - 0.62 * np.abs(xn))
        dz = np.abs(q[:, 2]) - np.maximum(th, 0.1)
        return np.maximum(np.maximum(d2, dy), dz)


def _blade_shade(F, hw, edge_side=-1, fuller=True):
    def f(p, n, li):
        q = F.local(p)
        out = li.copy()
        if fuller:
            out = np.where(np.abs(q[:, 0]) < 0.25, out * 0.8, out)
        hot = (q[:, 0] * edge_side > hw * 0.55)
        return np.where(hot, 17.0, out)       # slot 7: bright edge
    return f


def part_blade(b, J, kind):
    L = 'blade'
    F = wield(b, J)
    y0 = 2.5
    if kind == 'jian':
        return [Blade(L, F, y0, 16.5, 1.3, taper=0.45, tip=0.1, shade=_blade_shade(F, 1.3))]
    if kind == 'dao':
        return [Blade(L, F, y0, 15.5, 1.35, curve=0.075, taper=0.1, belly=0.3, tip=0.14, spine=True,
                      shade=_blade_shade(F, 1.35, edge_side=-1, fuller=False))]
    if kind == 'liuye':
        return [Blade(L, F, y0, 14.5, 1.25, curve=0.03, taper=0.0, leaf=0.7, tip=0.22, spine=True,
                      shade=_blade_shade(F, 1.3, fuller=False))]
    if kind == 'dadao':
        pr = [Blade(L, F, y0, 13.5, 1.75, curve=0.02, taper=0.0, tip=0.2, clip=True, t0=0.55, spine=True,
                    shade=_blade_shade(F, 1.75, fuller=False))]
        for k, yy in enumerate((5.0, 8.0, 11.0)):     # nine-ring dao: rings on the spine
            pr.append(F.S(L, (2.0, yy, 0), 0.55, shade=fx(7)))
        return pr
    if kind == 'dagger':
        return [Blade(L, F, y0, 7.5, 1.15, taper=0.4, tip=0.2, shade=_blade_shade(F, 1.15))]
    raise ValueError(kind)


def _wrap_shade(F, y_lo, y_hi, band=1.15):
    """Cord-wrapped grip: 3-step wrap ramp (slots 8..10), diagonal bands."""
    def f(p, n, li):
        q = F.local(p)
        ang = np.arctan2(q[:, 2], q[:, 0])
        stripe = np.sin((q[:, 1] + ang * 0.9) * (2 * math.pi / band)) > 0.1
        s = 8 + (li > 0.36).astype(int) + (li > 0.64).astype(int) - stripe.astype(int)
        return 10.0 + np.clip(s, 8, 10)
    return f


def part_hilt(b, J, kind):
    L = 'hilt'
    F = wield(b, J)
    pr = [F.C(L, (0, -2.6, 0), (0, 2.1, 0), 0.62, 0.62, shade=_wrap_shade(F, -2.6, 2.1))]
    if kind == 'disc':
        pr += [F.E(L, (0, 2.35, 0), (2.7, 0.5, 2.7)), F.E(L, (0, 1.95, 0), (0.95, 0.5, 0.95)),
               F.S(L, (0, -2.9, 0), 1.0)]
    elif kind == 'wing':
        pr += [F.B(L, (0, 2.4, 0), (3.1, 0.4, 0.8), 0.35),
               F.C(L, (2.7, 2.5, 0), (3.5, 3.9, 0), 0.55, 0.25),
               F.C(L, (-2.7, 2.5, 0), (-3.5, 3.9, 0), 0.55, 0.25),
               F.S(L, (0, 2.4, 0.7), 0.75, shade=fx(11)),
               F.S(L, (0, -3.0, 0), 1.05, shade=fx(11))]
    elif kind == 'cloud':
        pr += [F.E(L, (0, 2.5, 0), (1.5, 0.9, 1.5)),
               F.E(L, (2.0, 2.2, 0), (1.3, 0.8, 0.9), blend=0.4), F.E(L, (-2.0, 2.2, 0), (1.3, 0.8, 0.9), blend=0.4),
               F.E(L, (3.3, 2.5, 0), (0.7, 0.6, 0.6), blend=0.3), F.E(L, (-3.3, 2.5, 0), (0.7, 0.6, 0.6), blend=0.3),
               F.S(L, (0, 2.6, 0.9), 0.6, shade=fx(11)),
               F.C(L, (0, -2.6, 0), (0, -4.0, 0), 0.9, 0.35)]
    elif kind == 'ring':
        pr += [F.B(L, (0, 2.3, 0), (2.1, 0.4, 0.7), 0.3)]

        def hole(p, n, li, F=F):
            q = F.local(p)
            r = np.hypot(q[:, 0], q[:, 1] + 3.7)
            return np.where(r < 0.85, -1.0, li)
        pr.append(F.E(L, (0, -3.7, 0), (1.9, 1.9, 0.45), shade=hole))
    return pr


def part_tassel(b, J, kind):
    L = 'tassel'
    F = wield(b, J)
    top = F.world((0, -3.1, 0))
    ph = J['phase']
    swing = (J['sway'] * 2.2 if J['anim'] == 'walk' else 0.45 * math.sin(ph)) + 0.5
    P = lambda dx, dy, dz=0.0: top + V(dx + swing * (-dy) * 0.18, dy, dz)
    pr = [S(L, P(0, -0.9), 0.75, shade=fx(9)),
          C(L, P(0, -1.0), P(0, -3.4), 0.32, 0.32, shade=fx(9))]
    if kind == 'short':
        pr += [C(L, P(0, -3.2), P(0, -6.6), 0.45, 0.9, blend=0.3)]
    elif kind == 'long':
        pr += [S(L, P(0, -3.6), 0.7), C(L, P(-0.3, -3.6), P(-0.9, -10.5), 0.5, 0.6),
               C(L, P(0.3, -3.6), P(0.9, -9.6), 0.5, 0.6)]
    elif kind == 'bead':
        pr += [S(L, P(0, -3.4), 0.75, shade=fx(8)), S(L, P(0, -5.0), 0.65, shade=fx(8)),
               C(L, P(0, -5.5), P(0, -8.6), 0.4, 0.85, blend=0.3)]
    return pr


# ---------------------------------------------------------------- headwear

HEADWEAR = ['headband', 'scholar_cap', 'guan', 'douli']


def _shell(L, b, J, y_lo, y_hi, grow=0.5, **kw):
    """Head-shaped shell between two heights (relative to head centre)."""
    hc, hr = J['head'], b['hr']
    kx, ky, kz = D.head_k(b)[:3]
    cuts = [B('x', hc + V(0, y_hi + 6, 0), V(30, 6, 30)), B('x', hc + V(0, y_lo - 6, 0), V(30, 6, 30))]
    return E(L, hc + V(0, 0.4, -0.3), V(hr * 0.93 * kx + grow, hr * ky + grow, hr * 0.95 * kz + grow), cut=cuts, **kw)


def part_headwear(b, J, kind):
    L = 'headwear'
    hc, hr = J['head'], b['hr']
    sway = J['sway']
    if kind == 'headband':
        def band(p, n, li):
            q = p - hc
            gem = (np.abs(q[:, 0]) < 0.9) & (q[:, 2] > 2.0)
            return np.where(gem, 19.0, li)
        pr = [_shell(L, b, J, 1.7, 3.7, grow=0.5, shade=band)]
        for sx in (-1, 1):
            pr.append(C(L, hc + V(sx * 0.7, 2.7, -hr * 0.92), hc + V(sx * 1.6 + sway * 0.8, -2.8, -hr * 0.98 - 1.1), 0.55, 0.38))
        return pr
    if kind == 'scholar_cap':
        def cap(p, n, li):
            q = p - hc
            return np.where(q[:, 1] < 2.9, 18.0, li)       # trim band along the rim
        pr = [_shell(L, b, J, 1.6, hr * 1.12, grow=0.75, shade=cap)]
        for sx in (-1, 1):   # the two "wings" at the back
            pr.append(E(L, hc + V(sx * (hr + 1.6), hr * 0.42, -hr * 0.75), V(2.6, 0.55, 1.5), shade=fx(8)))
        return pr
    if kind == 'guan':
        top = hc + V(0, hr * 0.98, -0.7)
        return [K(L, top + V(0, -0.5, 0), top + V(0, 1.9, 0), 2.7, 1.9, rr=0.5),
                C(L, top + V(-3.9, 1.0, 0), top + V(3.9, 1.3, 0), 0.45, 0.45, shade=fx(9)),
                S(L, top + V(0, 2.1, 0), 0.8, shade=fx(8))]
    if kind == 'douli':
        def weave(p, n, li):
            q = p - hc
            ang = np.arctan2(q[:, 0], q[:, 2])
            r = np.hypot(q[:, 0], q[:, 2])
            line = (np.sin(ang * 16) > 0.55) | (np.sin(r * 2.1) > 0.8)
            out = np.where(line, li * 0.78, li)
            return np.where(q[:, 1] < hr * 0.56, 18.0, out)   # rim binding
        return [K(L, hc + V(0, hr + 3.4, -0.2), hc + V(0, hr * 0.5, -0.2), 0.9, hr * 1.75, rr=0.55, shade=weave)]
    raise ValueError(kind)


# ---------------------------------------------------- hair ornaments / ears

ORNAMENTS = ['hairpin', 'flower', 'dangle', 'bow']
EARRINGS = ['stud', 'drop', 'long']


def part_ornament(b, J, kind):
    L = 'ornament'
    hc, hr = J['head'], b['hr']
    sway = J['sway']
    if kind == 'hairpin':
        y = hr * 0.62
        return [C(L, hc + V(-hr * 1.18, y, -hr * 0.58), hc + V(hr * 1.18, y + 0.5, -hr * 0.58), 0.42, 0.42),
                S(L, hc + V(-hr * 1.18, y, -hr * 0.58), 0.7, shade=fx(8)),
                S(L, hc + V(hr * 1.18, y + 0.5, -hr * 0.58), 0.7, shade=fx(8))]
    if kind == 'flower':
        c = hc + V(-hr * 0.82, hr * 0.38, 1.0)
        pr = [S(L, c + V(0, 0, 0.35), 0.85, shade=fx(8))]
        for k in range(5):
            a = 2 * math.pi * k / 5 + 0.3
            pr.append(S(L, c + V(math.cos(a) * 1.6, math.sin(a) * 1.6, 0.0), 1.15))
        return pr
    if kind == 'dangle':
        t = hc + V(hr * 0.78, hr * 0.62, 0.8)
        pr = [C(L, t + V(-2.6, 1.8, -0.6), t + V(1.0, -0.8, 0.5), 0.4, 0.4)]
        for k in range(3):
            pr.append(S(L, t + V(1.3 + sway * 0.4, -1.8 - k * 1.45, 0.6), 0.55 if k < 2 else 0.7, shade=fx(8) if k == 2 else None))
        return pr
    if kind == 'bow':
        c = hc + V(0, hr * 0.78, -hr * 0.62)
        return [S(L, c, 0.95, shade=fx(8)),
                E(L, c + V(2.4, 0.5, 0), V(2.4, 1.5, 0.9), blend=0.3), E(L, c + V(-2.4, 0.5, 0), V(2.4, 1.5, 0.9), blend=0.3),
                C(L, c + V(0.3, -0.4, -0.2), c + V(1.0 + sway, -4.2, -0.5), 0.6, 0.45),
                C(L, c + V(-0.3, -0.4, -0.2), c + V(-1.0 + sway, -3.4, -0.4), 0.6, 0.45)]
    raise ValueError(kind)


def part_earring(b, J, kind):
    L = 'earring'
    hc, hr = J['head'], b['hr']
    kx = D.head_k(b)[0]
    sway = J['sway']
    pr = []
    for sx in (1, -1):
        e = hc + V(sx * (hr * 0.93 * kx + 0.55), -1.9, -0.2)
        pr.append(S(L, e, 0.62))
        if kind == 'drop':
            pr.append(S(L, e + V(0, -1.6 + sway * 0.1, 0), 0.62, shade=fx(8)))
        elif kind == 'long':
            pr.append(C(L, e, e + V(sway * 0.3, -3.0, 0), 0.25, 0.25, shade=fx(9)))
            pr.append(S(L, e + V(sway * 0.3, -3.6, 0), 0.75, shade=fx(8)))
    return pr


# --------------------------------------------------------------- neckwear

NECKWEAR = ['mala', 'mala_long', 'scarf']


def _front_z(b, J, x, y):
    """Front surface depth of torso/shoulders at (x, y) in model space."""
    g = b['g']
    ch = J['chest']
    dy = y - ch[1]
    torso = np.where(dy <= 0.3, 4.0 * g * np.sqrt(np.clip(1 - (x / (5.2 * g)) ** 2, 0, 1)), 0.0)
    shoulder = np.sqrt(np.clip((2.75 * g) ** 2 - (dy + 0.6) ** 2, 0, None)) * (np.abs(x) < b['sw'] + 2)
    return np.maximum(torso, shoulder)


def part_neck(b, J, kind):
    L = 'neck'
    g = b['g']
    ch = J['chest']
    ny = ch[1] + 2.9
    if kind == 'scarf':
        sway = J['sway']
        pr = [K(L, V(0, ny - 1.0, 0) + V(ch[0], 0, ch[2]), V(0, ny + 0.9, 0) + V(ch[0], 0, ch[2]), 2.75 * g, 2.55 * g, rr=0.6)]
        for k, (dx, ln) in enumerate(((1.5, 7.5), (2.3, 5.2))):
            a = V(dx, ny - 1.0, 2.5 * g)
            pr.append(C(L, a, V(dx + 0.5 + sway * 0.4, ny - 1.0 - ln * 0.6 * b['hs'], 3.9 * g + 0.5), 0.9, 1.0))
            pr.append(C(L, V(dx + 0.5 + sway * 0.4, ny - 1.0 - ln * 0.6 * b['hs'], 3.9 * g + 0.5),
                        V(dx + 0.6 + sway * 0.7, ny - 1.0 - ln * b['hs'], 3.9 * g + 0.6), 1.0, 0.9))
        return pr
    long = kind == 'mala_long'
    D = 9.0 if long else 7.2
    n = 19 if long else 14
    pr = []
    Rn = 2.0 * g + 0.6
    for th in np.linspace(math.pi * 0.52, math.pi * 1.48, 5):     # behind the neck
        pr.append(S(L, V(ch[0] + Rn * math.sin(th), ny, ch[2] + Rn * math.cos(th)), 0.62))
    for i, t in enumerate(np.linspace(-1, 1, n)):
        x = (2.55 + (0.5 if long else 0)) * t
        y = ny - D * (1 - abs(t) ** 1.7) * b['hs'] ** 0.5
        z = float(_front_z(b, J, x, y)) + 0.52
        big = abs(t) < 1e-6
        pr.append(S(L, V(x, y, z), 0.85 if big else 0.66, shade=fx(8) if big else None))
    if long:
        y0 = ny - D * b['hs'] ** 0.5
        z0 = float(_front_z(b, J, 0, y0)) + 0.5
        pr.append(C(L, V(0, y0 - 0.7, z0), V(J['sway'] * 0.4, y0 - 3.4, z0 + 0.2), 0.3, 0.3, shade=fx(9)))
        pr.append(C(L, V(J['sway'] * 0.4, y0 - 3.2, z0 + 0.2), V(J['sway'] * 0.6, y0 - 6.2, z0 + 0.3), 0.5, 0.9))
    return pr


# ------------------------------------------------------------------- gear

GEAR = ['gourd', 'satchel', 'scroll_case']


def part_gear(b, J, kind):
    L = 'gear'
    g = b['g']
    w = J['waist']
    r = 5.1 * g + b['belly']
    sway = J['sway']
    if kind == 'gourd':
        gc = w + V(3.4 * g + sway * 0.4, -3.4, 4.4 * g + 0.9)
        return [E(L, gc + V(0, -1.2, 0), V(1.95, 2.05, 1.95)),
                E(L, gc + V(0, 1.4, 0), V(1.3, 1.45, 1.3), blend=0.9),
                C(L, gc + V(0, 2.5, 0), gc + V(0, 3.7, 0), 0.65, 0.65, shade=fx(8)),
                C(L, w + V(3.2 * g, 0.4, 4.1 * g + 0.2), gc + V(0, 3.0, 0), 0.3, 0.3, shade=fx(9))]
    if kind == 'satchel':
        R = V(-(b['sw'] - 0.6), J['chest'][1] + 2.1, 0)
        Lh = V(4.6 * g, w[1] - 2.4, 0)
        mid, h = (R + Lh) / 2, (R - Lh) / 2
        pts = []
        for ph in np.linspace(0.0, 2 * math.pi, 36):
            z = (4.5 * g + 0.1 if math.sin(ph) > 0 else 4.1 * g + 0.2) * math.sin(ph)
            pts.append(mid + h * math.cos(ph) + V(0, 0, z))
        pr = [C(L, pts[i], pts[i + 1], 0.58, 0.58, shade=fx(8)) for i in range(len(pts) - 1)]
        pr.append(S(L, mid + V(0, 0, 4.6 * g + 0.2), 0.85, shade=fx(9)))      # buckle
        bc = V(4.4 * g + sway * 0.4, w[1] - 3.6, 4.0 * g + 0.3)
        pr += [E(L, bc, V(2.6, 2.4, 1.5)), E(L, bc + V(0, 1.2, 0.15), V(2.65, 1.25, 1.55), shade=fx(8))]
        return pr
    if kind == 'scroll_case':
        zb = -(3.9 * g + 1.7)
        a = J['pelvis'] + V(-4.4 * g, 1.2, zb)
        c = J['chest'] + V(4.5 * g, 3.5, zb + 0.3)
        d = (c - a) / np.linalg.norm(c - a)
        return [C(L, a, c, 1.3, 1.3), C(L, a - d * 0.3, a + d * 1.0, 1.55, 1.55, shade=fx(8)),
                C(L, c - d * 1.0, c + d * 0.3, 1.55, 1.55, shade=fx(8)),
                C(L, a + d * 5, a + d * 6, 1.4, 1.4, shade=fx(9))]
    raise ValueError(kind)


# ------------------------------------------------------------------- trim

def part_trim(b, J, robe_kind):
    """Cuff + hem bands matched to a robe cut (mirrors part_robe geometry)."""
    L = 'trim'
    R = D.ROBES[robe_kind]
    g, hs = b['g'], b['hs']
    pr = []
    for s in 'LR':
        el, wr = J['elbow' + s], J['wrist' + s]
        ax = (wr - el) / np.linalg.norm(wr - el)
        end = wr - ax * 0.4
        rad = R['cuff'] * (0.9 + 0.1 * g)
        pr.append(K(L, end - ax * 1.5, end, rad * 0.93 + 0.25, rad * 0.97 + 0.25, rr=0.4))
    kz = (J['kneeL'][2] + J['kneeR'][2]) * 0.35
    az = (J['ankleL'][2] + J['ankleR'][2]) * 0.3
    spread = abs(J['ankleL'][2] - J['ankleR'][2])
    hem_y = R['hem'] * (0.75 + 0.25 * hs) + (J['pelvis'][1] - (1.9 + 15 * hs + 1))
    top = J['waist']
    hem_r = 5.0 * g + b['belly'] * 0.6 + R['skirt_flare'] + spread * 0.12
    hem_c = V(J['sway'] * 0.5, hem_y, kz * 0.5 + az * 0.5 + b['stoop'] * 0.05)
    r_top = 5.1 * g + b['belly']
    f = 0.86
    a = top + (hem_c - top) * f
    pr.append(K(L, a, hem_c, r_top + (hem_r - r_top) * f + 0.2, hem_r + 0.2, rr=0.5, zscale=1.25))
    return pr


# --------------------------------------------------------------- face marks

MARKS = ['scar', 'eyepatch', 'plaster', 'dot', 'stripes']


def mark_stamps(b, J, cam, mark):
    """(px, py, slot) stamps on the sprite face. Slots: 8 paint/scar, 9 dark
    cloth, 10 bandage."""
    hc, hr = J['head'], b['hr']
    out = []
    F = D.FACES['plain']

    def proj(p):
        return cam.pivot[0] + (p @ cam.right) * cam.scale, cam.pivot[1] - (p @ cam.up) * cam.scale

    def facing(local):
        return cam.to_cam(local / np.linalg.norm(local))[2]

    def on_head(x, y):
        z = math.sqrt(max(0.1, (hr * 0.95) ** 2 * (1 - (x / (hr * 0.93)) ** 2 - (y / hr) ** 2)))
        return V(x, y, z)

    for sx in (1, -1):
        if mark in ('scar', 'eyepatch', 'plaster') and sx != 1:
            continue
        loc = on_head(sx * F['eye_dx'], -0.9)
        if facing(loc) < 0.28:
            continue
        px, py = proj(hc + loc)
        ex, ey = int(math.floor(px)), int(math.floor(py))
        m = (lambda dx: dx) if sx < 0 else (lambda dx: -dx)
        if mark == 'scar':
            pat = [(-1, -3, 8), (-1, -2, 8), (0, -1, 8), (0, 0, 8), (1, 1, 8), (1, 2, 8)]
        elif mark == 'eyepatch':
            pat = [(-1, 0, 9), (0, 0, 9), (1, 0, 9), (-1, 1, 9), (0, 1, 9), (1, 1, 9),
                   (1, -1, 9), (2, -2, 9), (2, -3, 9), (3, -4, 9)]
        elif mark == 'plaster':
            pat = [(-1, 2, 10), (0, 2, 10), (1, 2, 10), (-1, 3, 10), (0, 3, 9), (1, 3, 10)]
        elif mark == 'stripes':
            pat = [(0, 2, 8), (1, 2, 8), (-1, 3, 8), (0, 3, 8)]
        else:
            pat = []
        for dx, dy, slot in pat:
            out.append((ex + m(dx), ey + dy, slot))
    if mark == 'dot':
        loc = on_head(0.0, 2.3)
        if facing(loc) > 0.3:
            px, py = proj(hc + loc)
            x, y = int(math.floor(px)), int(math.floor(py))
            out += [(x, y, 8), (x, y + 1, 8)]
    return out


# ------------------------------------------------------------- dispatcher

PARTS = {'blade': part_blade, 'hilt': part_hilt, 'tassel': part_tassel, 'headwear': part_headwear,
         'ornament': part_ornament, 'earring': part_earring, 'neck': part_neck, 'gear': part_gear,
         'trim': part_trim}

VARIANTS = {'blade': BLADES, 'hilt': HILTS, 'tassel': TASSELS, 'headwear': HEADWEAR, 'ornament': ORNAMENTS,
            'earring': EARRINGS, 'neck': NECKWEAR, 'gear': GEAR}


def part(layer, b, J, variant):
    return PARTS[layer](b, J, variant)
