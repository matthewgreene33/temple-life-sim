"""Pixel colouring from geometry buffers: light band -> palette ramp, chosen by what the surface IS.

Three things stay separate: relief (real geometry, arrives in the light), pigment (which ramp, decided by
scute identity / part coordinates) and ink (outline, seams). No pixel is drawn by hand or copied."""
import numpy as np
from . import engine as N
from .anatomy import SKIN, CLAW, EYE, PLASTRON
def ramp(s): return np.array([tuple(bytes.fromhex(c)) for c in s.split()], np.uint8)
# outline, five tones dark to light, sheen
PAL = dict(
  shell = ramp('1c1412 3d271e 5e3f2a 825b36 a87e45 d0a85c d0a85c'),
  skin  = ramp('1c1b18 3b3a32 5c5a49 7f7c62 a09b7a bdb691 bdb691'),
  horn  = ramp('1c1b18 7f7c62 bdb691 ece0b8 ece0b8 ece0b8 ece0b8'))
BG = np.array([49,57,63], np.uint8)
EYEC = dict(lid=(30,28,25), iris=(226,160,52), iris2=(226,160,52), pupil=(30,28,25), shine=(255,244,214))

def edges(a, ok):
    """One-pixel line wherever a model-space identity changes to the right or below."""
    e = np.zeros(a.shape, bool); e[:, :-1] |= (a[:, :-1] != a[:, 1:]) & ok[:, :-1] & ok[:, 1:]; e[:-1] |= (a[:-1] != a[1:]) & ok[:-1] & ok[1:]; return e

def tones(light): return np.clip(np.floor(light*5), 0, 4).astype(int)+1

def flatten(light, key, cov):
    """Average light over each pixel's 3x3 neighbours that lie on the SAME model part (plate or limb), twice.
    Gives broad clean tone bands without ever bleeding across a plate seam."""
    for _ in range(2):
        L = np.pad(light, 1); K = np.pad(np.where(cov, key, -9), 1, constant_values=-9); tot = np.zeros_like(light); n = np.zeros_like(light); h, w = light.shape
        for i in range(3):
            for j in range(3):
                k = K[i:i+h, j:j+w] == key; tot += np.where(k, L[i:i+h, j:j+w], 0); n += k
        light = np.where(cov, tot/np.maximum(n, 1), light)
    return light

def paint(c, model, pal=PAL):
    h, w = c['cov'].shape; rgb = np.zeros((h, w, 3), np.uint8); g = c['grp']; nm = model['owner']; part = {o: i for i, o in enumerate(dict.fromkeys(nm))}; part_of = np.array([part[o] for o in nm]+[0])
    for a_, b_ in (('beak','head'),('jaw','head')): part_of[:-1][np.array(nm) == a_] = part[b_]
    key = np.where(g == 99, 100+c['scute'], part_of[np.clip(c['pid'], -1, len(nm)-1)]); c = dict(c, light=flatten(c['light'], key, c['cov']))
    t = tones(np.select([g == 99, g == SKIN], [(c['light']-.5)*2.1+.27, (c['light']-.5)*1.35+.43-.14*c['ao']], c['light'])); cov = c['cov']
    which = np.full((h, w), 'skin', object); sh4 = np.pad(g == 99, 1, constant_values=True); allsh = sh4[:-2,1:-1]&sh4[2:,1:-1]&sh4[1:-1,:-2]&sh4[1:-1,2:]
    ink = c['border'] | (c['crease'] & ~((g == 99) & allsh)); own = np.full((h, w), '', object)
    names = np.array(model['owner']+['']); own = np.where(g == 99, 'shell', names[np.clip(c['pid'], -1, len(names)-1)])
    # ---- shell
    m = cov & (g == 99); which[m] = 'shell'; inside = m & (c['yl'] < -.2)
    inner = m & (c['scute'] < 13); marg = m & (c['scute'] >= 13)
    seam = m & ~inside & edges(c['scute'], m & ~inside); tt = t.copy()
    lift = inner & (c['cen'] > .52); tt[lift] += 1; tt[inner & ~lift] = np.minimum(tt[inner & ~lift], 4)
    tt[marg] = np.minimum(tt[marg], 4)
    tt[seam & inner] = 1; tt[seam & marg] = np.maximum(tt[seam & marg]-1, 1); which[seam] = 'shell'
    tt[inside] = np.minimum(tt[inside], 1)
    # ---- skin: scale seams sink one tone
    k = cov & (g == SKIN); pat = np.array([p['pat'] for p in model['prims']]+[0])[np.clip(c['pid'], -1, len(names)-1)]
    # head: horn-coloured beak and a mouth line, in head coordinates
    D = model['D']; q = c['loc']/D; hd = k & np.isin(own, ('head','beak','jaw'))
    y, z, x = q[..., 1], q[..., 2], q[..., 0]; ym = -1.55+.035*(z-4)**2*(z > 4)*-1+.05*np.maximum(0, 2.5-z)**1.5
    mouth = hd & (z > -1.2) & (np.abs(y-ym) < .42*1.15/model['spec'].head_scale)
    nostril = hd & (z > 9.2) & (np.abs(np.abs(x)-.95) < .5) & (np.abs(y-.75) < .5)
    which[cov & (g == CLAW)] = 'horn'; tt[cov & (g == PLASTRON)] = np.minimum(tt[cov & (g == PLASTRON)], 2)
    tt = np.clip(tt, 1, 5)
    for n, r in pal.items():
        s = cov & (which == n); rgb[s] = r[tt[s]]; s &= ink; rgb[s] = r[0]
    rgb[mouth | nostril] = pal['skin'][0]
    rgb[cov & (g == CLAW) & c['crease']] = pal['horn'][1]
    # ---- eyes: pupil and rim from the eyeball's own coordinates
    e = cov & (g == EYE)
    if e.any():
        C, R = np.array([4.05,1.25,4.2]), np.array([2.2,2.35,2.75]); sg = np.sign(x); gaze = np.array([.74,-.02,.67]); gaze /= np.linalg.norm(gaze)
        u = np.stack([sg*(q[..., 0]-sg*C[0])/R[0], (y-C[1])/R[1], (z-C[2])/R[2]], -1); u /= np.maximum(np.linalg.norm(u, axis=-1, keepdims=True), 1e-6)
        f = u@gaze
        up = np.zeros_like(e); up[1:] = e[1:] & ~e[:-1]                       # heavy upper lid: first row of the eyeball under the brow
        rgb[e] = EYEC['iris']; rgb[e & (f > .80)] = EYEC['pupil']; rgb[e & ((f < .35) | up)] = EYEC['lid']
        low = np.zeros_like(e); low[:-1] = e[:-1] & ~e[1:]; rgb[low & (f < .62)] = EYEC['lid']
    alpha = np.where(cov, 255, 0).astype(np.uint8)
    return dict(rgb=rgb, alpha=alpha, owner=own, which=which, tone=tt)

def render(model, yaw, **kw):
    c = N.capture(model, yaw, **kw); p = paint(c, model); p['cap'] = c; p['rgba'] = np.dstack([p['rgb'], p['alpha']]); return p
def on_bg(p, bg=BG): a = p['alpha'][..., None] > 0; return np.where(a, p['rgb'], bg).astype(np.uint8)
