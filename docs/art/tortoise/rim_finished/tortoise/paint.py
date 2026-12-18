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
  beak  = ramp('1c1b18 3b3a32 5c5a49 5c5a49 7f7c62 7f7c62 7f7c62'),     # the skin's own darker tones: no new colours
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
    key = np.where(g == 99, 100+c['scute'], part_of[np.clip(c['pid'], -1, len(nm)-1)]); raw_light=c['light']; c = dict(c, light=flatten(raw_light, key, c['cov']))
    t = tones(np.select([(g == 99) & (c['scute'] == 90), g == 99, g == SKIN], [(c['light']-.5)*1.7+.26, (c['light']-.5)*2.1+.27, (c['light']-.5)*1.35+.43-.14*c['ao']], c['light'])); cov = c['cov']
    which = np.full((h, w), 'skin', object); sh4 = np.pad(g == 99, 1, constant_values=True); allsh = sh4[:-2,1:-1]&sh4[2:,1:-1]&sh4[1:-1,:-2]&sh4[1:-1,2:]
    ink = c['border'] | (c['crease'] & ~((g == 99) & allsh)); own = np.full((h, w), '', object)
    names = np.array(model['owner']+['']); own = np.where(g == 99, 'shell', names[np.clip(c['pid'], -1, len(names)-1)])
    # ---- shell
    m = cov & (g == 99); which[m] = 'shell'; inside = m & (c['yl'] < -.2)
    inner = m & (c['scute'] < model['shell'].ni); smooth = m & (c['scute'] == 90); marg = m & ~inner & ~smooth
    seam = m & ~inside & edges(c['scute'], m & ~inside); tt = t.copy()
    lift = inner & (c['cen'] > .52); tt[lift] += 1; tt[inner & ~lift] = np.minimum(tt[inner & ~lift], 4)
    tt[marg] = np.minimum(tt[marg], 4)
    tt[seam & (inner | smooth)] = 1; tt[seam & marg] = np.maximum(tt[seam & marg]-1, 1); which[seam] = 'shell'
    tt[inside] = np.minimum(tt[inside], 1)
    # Resolve the broad physical bevel directly from its surface lighting.
    blade = m & (c['rim'] < 0) & (model['shell'].blade_bevel > 3.5)  # legacy natural-material treatment
    tt[blade] = tones(np.clip((raw_light[blade]-.45)*1.4+.35,0,1))
    bevel = blade & (c['rim'] > -1.92)
    tt[bevel] = np.where(raw_light[bevel]>.64,5,3)
    # ---- skin: scale seams sink one tone
    k = cov & (g == SKIN); pat = np.array([p['pat'] for p in model['prims']]+[0])[np.clip(c['pid'], -1, len(names)-1)]
    # Keep geometric fold lighting visible despite broad tone smoothing.
    legacy=k & (own=='neck') & (pat==5)
    tt[legacy]=tones((.68*raw_light[legacy]+.32*c['light'][legacy]-.5)*1.35+.43-.14*c['ao'][legacy])
    folds=k & (pat>=6) & (pat<=10)
    tt[folds]=tones((.86*raw_light[folds]+.14*c['light'][folds]-.5)*1.45+.43-.14*c['ao'][folds])
    # head: horn-coloured beak and a mouth line, in head coordinates
    D = model['D']; q = c['loc']/D; hd = k & np.isin(own, ('head','beak','jaw'))
    y, z, x = q[..., 1], q[..., 2], q[..., 0]; ym = -1.55+.035*(z-4)**2*(z > 4)*-1+.05*np.maximum(0, 2.5-z)**1.5
    F = model['face']
    mouth = hd & (z > -1.2) & (np.abs(y-ym) < .42*1.15/model['spec'].head_scale)
    nostril = hd & (z > 9.2) & (np.abs(np.abs(x)-.95) < .5) & (np.abs(y-.75) < .5)
    if F:
        my = F['mouth']-.10*np.maximum(0, 1.-z)                                      # mouth line, easing down at the corner
        beak = hd & (z > F['edge']+np.where(y > my, .45*(y-my), .9)) & (y < F['nostril'][1]+1.2); which[beak] = 'beak'
        nx, ny, nz = F['nostril']; mouth = hd & (z > -1.2) & (np.abs(y-my) < .36)
        nostril = hd & (z > nz-1.6) & (np.abs(np.abs(x)-nx) < .5) & (np.abs(y-ny) < .5)
        by, sl = F['browline']; ez = F['eye'][0][2]                                  # shadow line under the brow, falling toward the beak
        tt[hd & (not F.get('natural',False)) & (np.abs(x) > 2.7) & (z > ez-2.0) & (z < ez+2.0) & (np.abs(y-(by-sl*(z-ez))) < .42)] = 1
    which[cov & (g == CLAW)] = 'horn'; tt[cov & (g == PLASTRON)] = np.minimum(tt[cov & (g == PLASTRON)], 2)
    tt = np.clip(tt, 1, 5)
    for n, r in pal.items():
        s = cov & (which == n); rgb[s] = r[tt[s]]; s &= ink; rgb[s] = r[0]
    if model.get('jaw_open',0)>2: mouth &= own!='jaw'
    rgb[mouth | nostril] = pal['skin'][0]
    rgb[cov & (g == CLAW) & c['crease']] = pal['horn'][1]
    # ---- eyes: pupil and rim from the eyeball's own coordinates
    e = cov & (g == EYE)
    if e.any() and model['spec'].eye_style is not None:
        from .eyes import shade
        shade(rgb,c,model,pal,tt,model['spec'].eye_style,e)
    elif e.any() and F and F.get('natural'):
        C,R=np.array(F['eye'][0]),np.array(F['eye'][1]); sg=np.sign(x); gaze=np.array([.65,.08,.76]); gaze/=np.linalg.norm(gaze)
        u=np.stack([sg*(x-sg*C[0])/R[0],(y-C[1])/R[1],(z-C[2])/R[2]],-1); u/=np.maximum(np.linalg.norm(u,axis=-1,keepdims=True),1e-6)
        f=u@gaze; lid=F['lid']-.12*np.maximum(0,u[...,2]); aperture=e&(u[...,0]>-.05)&(u[...,1]<lid)&(u[...,1]>-.82)&(u[...,2]>-.72)
        rgb[e]=pal['skin'][tt[e]]; rgb[aperture]=EYEC['lid']; iris=aperture&(f>.21)&(u[...,1]<lid-.07)&(u[...,1]>-.69); rgb[iris]=EYEC['iris']; rgb[iris&(f>.88)]=EYEC['pupil']
    elif e.any() and F:
        C, R = np.array(F['eye'][0]), np.array(F['eye'][1]); sg = np.sign(x); gaze = np.array([.74,-.14,.66]); gaze /= np.linalg.norm(gaze)
        u = np.stack([sg*(q[..., 0]-sg*C[0])/R[0], (y-C[1])/R[1], (z-C[2])/R[2]], -1); u /= np.maximum(np.linalg.norm(u, axis=-1, keepdims=True), 1e-6); f = u@gaze
        # flat, half-lowered upper lid cut in eyeball coordinates: skin above, one dark lash line, iris below
        # Lid edge is a plane through the eyeball, lower at the inner corner. Above it one lash band, then lid skin.
        lid = .46-.50*np.maximum(0, u[..., 2]-.35); op = e & (u[..., 2] > -.38) & (u[..., 1] < lid); lash = e & (u[..., 1] >= lid) & (u[..., 1] < lid+.30) & (u[..., 2] > -.38)
        rgb[e] = pal['skin'][3]; rgb[op] = EYEC['iris']; rgb[op & (f > .935)] = EYEC['pupil']; rgb[lash] = EYEC['lid']
        rgb[e & (c['normal'][..., 2] < .36)] = pal['skin'][2]                        # eyeball turning edge-on reads as lid, like every other outline
    elif e.any():
        C, R = np.array([4.05,1.25,4.2]), np.array([2.2,2.35,2.75]); sg = np.sign(x); gaze = np.array([.74,-.02,.67]); gaze /= np.linalg.norm(gaze)
        u = np.stack([sg*(q[..., 0]-sg*C[0])/R[0], (y-C[1])/R[1], (z-C[2])/R[2]], -1); u /= np.maximum(np.linalg.norm(u, axis=-1, keepdims=True), 1e-6)
        f = u@gaze
        up = np.zeros_like(e); up[1:] = e[1:] & ~e[:-1]                       # heavy upper lid: first row of the eyeball under the brow
        rgb[e] = EYEC['iris']; rgb[e & (f > .80)] = EYEC['pupil']; rgb[e & ((f < .35) | up)] = EYEC['lid']
        low = np.zeros_like(e); low[:-1] = e[:-1] & ~e[1:]; rgb[low & (f < .62)] = EYEC['lid']
    alpha = np.where(cov, 255, 0).astype(np.uint8)
    return dict(rgb=rgb, alpha=alpha, owner=own, which=which, tone=tt)

def render(model, yaw, **kw):
    from .materials import paint_selected,paint_tail_material
    c = N.capture(model, yaw, **kw); p = paint_selected(c, model);
    if getattr(model['spec'],'tail_profile',None):
        from .wild_tails import paint_wild_tail
        p=paint_wild_tail(c,p,model)
    p=paint_tail_material(c,p,model)
    if (model.get("face") or {}).get("fantasy"):
        from .fantasy_heads import paint_fantasy_head
        p=paint_fantasy_head(c,p,model)
    if model['spec'].face_accessory not in (None,'none'):
        from .face_accessories import paint_face_accessory
        p=paint_face_accessory(c,p,model)
    if model.get('shell_center_accessory'):
        from .plants import paint_plants
        from .accessories import paint_accessory
        p=paint_plants(p,c,model)
        p=paint_accessory(c,p,model)
    if model.get('minor_shell_accessory'):
        from .minor_shell import paint_minor
        p=paint_minor(c,p,model)
    if model.get('jaw_open',0)>2 and model.get('face',{}).get('natural'):
        F=model['face']; q=c['loc']/model['D']; jc,jr=map(np.asarray,F['jaw_shape'])
        inner=c['cov']&(p['owner']=='jaw')&(q[...,1]>jc[1]+jr[1]*.42)&(q[...,2]>0)&~c['border']
        shades=ramp('261a1e 48262b 68383c 8b5153 a66b65 c08179 c08179')
        p['rgb'][inner]=shades[tones(c['light'])[inner]]
    p['cap'] = c; p['rgba'] = np.dstack([p['rgb'], p['alpha']]); return p
def on_bg(p, bg=BG): a = p['alpha'][..., None] > 0; return np.where(a, p['rgb'], bg).astype(np.uint8)
