"""Battle-camera frames with depth for Monster Builder beasts (the in-game battle view,
docs/battle-presentation-notes.md). Every animation of the monster, turned to the battle angle
(animals.BATTLE_YAW) and rendered at the battle camera's pitch, written beside its sheet as
battle3d.png (colour), battle3d_d.png (depth, see assets/tools/battle_view_preview.save_depth)
and battle3d.json. The game stands the beast up as a depth sprite from these, so its feet meet
the temple floor. Monsters without them still fight, as a flat sprite.

  python3 add_battle_depth.py                       # the monsters that ship with the game
  python3 add_battle_depth.py path/to/monsters/<id> ...
"""
import json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import animals as AN

BUNDLED = os.path.join(HERE, '..', '..', 'assets', 'generated', 'monsters')
PITCH = 18          # diorama_view.gd battle_pitch


def save_depth(path, d, alpha):
    """A pixel's depth (sprite pixels, + = away from the camera) as a 16-bit number in red (high
    byte) and green (low byte), 1/16 px steps around 1024; alpha = covered. The same format as
    assets/tools/battle_view_preview.save_depth; shaders/hd2d/battle_sprite.gdshader reads it."""
    ok = (alpha > 0) & np.isfinite(d)
    v = np.clip(np.round((np.where(ok, d, 0) + 1024.0) * 16.0), 0, 65535).astype(np.uint16)
    img = np.zeros(d.shape + (4,), np.uint8)
    img[..., 0] = v >> 8
    img[..., 1] = v & 255
    img[..., 3] = np.where(ok, 255, 0)
    Image.fromarray(img).save(path)


def tortoise_frames(a, spec):
    cached = AN.cached_battle_frames('tortoise', spec)
    if cached is not None:
        return cached
    rest = a.model(spec)
    factor = a.W.fit_gait(rest['spec'])
    out = {}
    for anim, models, fps in (('idle', [rest], 1.0), ('move', [a.W.model_at(rest, i / 8, factor) for i in range(8)], 8 / 2.24)):
        frames = []
        for model in models:
            r = a.P.render(model, AN.BATTLE_YAW, pitch=PITCH)
            cap = r['cap']
            frames.append((r['rgba'], np.where(np.isfinite(cap['depth']), (cap['depth'] - 400.0) * cap['cam'].scale, np.inf)))
        out[anim] = (frames, fps)
    return out


def mantis_frames(a, spec):
    cached = AN.cached_battle_frames('mantis', spec)
    if cached is not None:
        return cached
    N = sys.modules['mantis.engine']
    saved, N.PITCH = N.PITCH, PITCH
    try:
        out = {}
        for anim, fps in (('idle', 5.0), ('move', 10.0), ('scythe', 10.0), ('praying', 10.0)):
            frames = []
            for i in range(6):
                fr = a.frame(spec, 'battle', anim, i)
                frames.append((a.G.rgba(fr), np.where(np.isfinite(fr.depth), (fr.depth - 400.0) * N.SCALE, np.inf)))
            out[anim] = (frames, fps)
        return out
    finally:
        N.PITCH = saved


def add_depth(folder):
    m = json.load(open(os.path.join(folder, 'monster.json')))['builder']
    kind = m.get('animal')
    if m.get('chimera'):
        import chimera as CH
        anims, (w, h), pivot = CH.battle_frames(m)
    elif kind in ('tortoise', 'mantis', 'serpent', 'cat', 'ape', 'crane'):
        a = AN.animals()[kind]
        anims = a.battle_frames(m.get('spec', {})) if kind in ('serpent', 'cat', 'ape', 'crane') else (tortoise_frames if kind == 'tortoise' else mantis_frames)(a, m.get('spec', {}))
        (w, h), pivot = a.cell, a.pivot
    else:
        print('  no battle depth for this kind (it fights as a flat sprite):', folder)
        return False
    cols = max(len(f) for f, _ in anims.values())
    col = np.zeros((h * len(anims), w * cols, 4), np.uint8)
    dep = np.full((h * len(anims), w * cols), np.inf)
    rows = []
    for r, (anim, (frames, fps)) in enumerate(anims.items()):
        for c, (rgba, d) in enumerate(frames):
            fh, fw = min(h, rgba.shape[0]), min(w, rgba.shape[1])
            col[r * h:r * h + fh, c * w:c * w + fw] = rgba[:fh, :fw]
            dep[r * h:r * h + fh, c * w:c * w + fw] = d[:fh, :fw]
        rows.append({'anim': anim, 'frames': len(frames), 'fps': fps})
    Image.fromarray(col).save(os.path.join(folder, 'battle3d.png'))
    save_depth(os.path.join(folder, 'battle3d_d.png'), dep, col[..., 3])
    json.dump({'cell': [w, h], 'pivot': list(pivot), 'cols': cols, 'pitch': PITCH, 'rows': rows},
              open(os.path.join(folder, 'battle3d.json'), 'w'), indent=1)
    print('  battle depth: %s (%s)' % (folder, ', '.join(anims)))
    return True


if __name__ == '__main__':
    targets = sys.argv[1:] or sorted(os.path.join(BUNDLED, d) for d in os.listdir(BUNDLED)
                                     if os.path.exists(os.path.join(BUNDLED, d, 'monster.json')))
    for t in targets:
        add_depth(t)

