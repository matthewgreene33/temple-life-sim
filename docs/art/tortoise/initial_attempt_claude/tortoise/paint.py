"""Pixel colouring from geometry buffers: light band -> palette ramp, chosen by what the surface IS.

Three things stay separate: relief (real geometry, arrives in the light), pigment (which ramp, decided by
scute identity / part coordinates) and ink (outline, seams). No pixel is drawn by hand or copied."""
import numpy as np
from . import engine as N
from .anatomy import SKIN, CLAW, EYE, PLASTRON
def ramp(s): return np.array([tuple(bytes.fromhex(c)) for c in s.split()], np.uint8)
# outline, five tones dark to light, sheen
PAL = dict(
  shell  = ramp('1b1413 2f2220 47332b 634836 836243 a68353 ccac76'),
  areola = ramp('211713 453329 634931 866a3d ab8b4e cdb16c e8d29c'),
  skin   = ramp('1e1b1a 383531 524d42 706a56 918a6f b1a986 cfc8a6'),
  horn   = ramp('261e1a 55463a 78664f 9b876a bca984 d8c9a4 efe5c8'),
  plast  = ramp('2a2018 54432d 7a6642 a08a5b c1ad79 d9ca98 ebe0b8'))
BG = np.array([49,57,63], np.uint8)
EYEC = dict(lid=(33,26,24), iris=(176,104,34), iris2=(222,158,62), pupil=(24,16,18), shine=(255,244,214))

def edges(a, ok):
    """One-pixel line wherever a model-space identity changes to the right or below."""
    e = np.zeros(a.shape, bool); e[:, :-1] |= (a[:, :-1] != a[:, 1:]) & ok[:, :-1] & ok[:, 1:]; e[:-1] |= (a[:-1] != a[1:]) & ok[:-1] & ok[1:]; return e

def tones(light): return np.clip(np.floor(light*5), 0, 4).astype(int)+1

def paint(c, model, pal=PAL):
    h, w = c['cov'].shape; rgb = np.zeros((h, w, 3), np.uint8); g = c['grp']; t = tones(np.select([g == 99, g == SKIN], [(c['light']-.5)*1.22+.445, (c['light']-.5)*1.12+.46-.12*c['ao']], c['light'])); cov = c['cov']
    which = np.full((h, w), 'skin', object); sh4 = np.pad(g == 99, 1, constant_values=True); allsh = sh4[:-2,1:-1]&sh4[2:,1:-1]&sh4[1:-1,:-2]&sh4[1:-1,2:]
    ink = c['border'] | (c['crease'] & ~((g == 99) & allsh)); own = np.full((h, w), '', object)
    names = np.array(model['owner']+['']); own = np.where(g == 99, 'shell', names[np.clip(c['pid'], -1, len(names)-1)])
    # ---- shell
    m = cov & (g == 99); which[m] = 'shell'; inside = m & (c['yl'] < -.2)
    inner = m & (c['scute'] < 13); marg = m & (c['scute'] >= 13)
    which[inner & (c['cen'] > .64)] = 'areola'
    which[marg & (c['rim'] < 2.2) & ~inside] = 'areola'
    seam = m & ~inside & edges(c['scute'], m & ~inside); tt = t.copy()
    groove = inner & (c['cen'] < .55) & (c['cen'] > .1) & (np.cos(2*np.pi*c['ring']) < -.5); tt[groove] -= 1
    tt[seam] = np.minimum(tt[seam]-2, 2); which[seam] = 'shell'
    tt[inside] = np.minimum(tt[inside], 1)
    # ---- skin: scale seams sink one tone
    k = cov & (g == SKIN); pat = np.array([p['pat'] for p in model['prims']]+[0])[np.clip(c['pid'], -1, len(names)-1)]
    tt[edges(c['cen'], k & (pat == 3)) & (c['normal'][..., 2] > .25)] -= 1
    tt[edges(c['cen'], k & (pat == 4)) & (c['loc'][..., 1] > 0)] -= 1
    # head: horn-coloured beak and a mouth line, in head coordinates
    D = model['D']; q = c['loc']/D; hd = k & np.isin(own, ('head','beak','jaw'))
    y, z, x = q[..., 1], q[..., 2], q[..., 0]; ym = -1.55+.035*(z-4)**2*(z > 4)*-1+.05*np.maximum(0, 2.5-z)**1.5
    which[hd & (z > 7.3) & (y > ym-1.9) & (y < .4)] = 'horn'
    mouth = hd & (z > -1.2) & (np.abs(y-ym) < .42*1.15/model['spec'].head_scale)
    nostril = hd & (z > 9.2) & (np.abs(np.abs(x)-.95) < .5) & (np.abs(y-.75) < .5)
    which[cov & (g == CLAW)] = 'horn'; which[cov & (g == PLASTRON)] = 'plast'
    tt = np.clip(tt, 1, 5)
    for n, r in pal.items():
        s = cov & (which == n); rgb[s] = r[tt[s]]; s &= ink; rgb[s] = r[0]
    rgb[mouth | nostril] = pal['skin'][0]
    rgb[cov & (g == CLAW) & c['crease']] = pal['horn'][1]
    # ---- eyes: pupil and rim from the eyeball's own coordinates
    e = cov & (g == EYE)
    if e.any():
        C, R = np.array([4.05,1.25,4.2]), np.array([2.1,2.0,2.6]); sg = np.sign(x); gaze = np.array([.74,-.02,.67]); gaze /= np.linalg.norm(gaze)
        u = np.stack([sg*(q[..., 0]-sg*C[0])/R[0], (y-C[1])/R[1], (z-C[2])/R[2]], -1); u /= np.maximum(np.linalg.norm(u, axis=-1, keepdims=True), 1e-6)
        f = u@gaze
        up = np.zeros_like(e); up[1:] = e[1:] & ~e[:-1]                       # heavy upper lid: first row of the eyeball under the brow
        rgb[e] = EYEC['iris']; rgb[e & (u[..., 1] < -.12)] = EYEC['iris2']; rgb[e & (f > .86)] = EYEC['pupil']; rgb[e & ((f < .35) | up)] = EYEC['lid']
    alpha = np.where(cov, 255, 0).astype(np.uint8)
    return dict(rgb=rgb, alpha=alpha, owner=own, which=which, tone=tt)

def render(model, yaw, **kw):
    c = N.capture(model, yaw, **kw); p = paint(c, model); p['cap'] = c; p['rgba'] = np.dstack([p['rgb'], p['alpha']]); return p
def on_bg(p, bg=BG): a = p['alpha'][..., None] > 0; return np.where(a, p['rgb'], bg).astype(np.uint8)
