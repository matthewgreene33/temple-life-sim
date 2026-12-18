"""Battle-view frames of a bundled tortoise with depth sprites, for the battle camera prototype
(tools/battle_camera_preview.gd): idle and the walk cycle at the battle camera's pitch.
  python3 battle_depth_frames.py MONSTER_ID OUT_DIR PITCH"""
import json, os, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', '..', 'assets', 'tools'))
import animals as AN
from battle_view_preview import save_depth

mid, out, pitch = sys.argv[1], sys.argv[2], float(sys.argv[3])
os.makedirs(out, exist_ok=True)
m = json.load(open(os.path.join(HERE, '..', '..', 'assets', 'generated', 'monsters', mid, 'monster.json')))['builder']
T = AN.animals()['tortoise']
rest = T.model(m['spec'])
factor = T.W.fit_gait(rest['spec'])
models = [('idle', 0, rest)] + [('move', i, T.W.model_at(rest, i / 8, factor)) for i in range(8)]
for anim, i, model in models:
    r = T.P.render(model, AN.BATTLE_YAW, pitch=pitch)
    cap = r['cap']
    d = np.where(np.isfinite(cap['depth']), (cap['depth'] - 400.0) * cap['cam'].scale, np.inf)
    Image.fromarray(r['rgba']).save(os.path.join(out, '%s_%s_%d.png' % (mid, anim, i)))
    save_depth(os.path.join(out, '%s_%s_%d_d.png' % (mid, anim, i)), d, r['rgba'][..., 3])
    print(anim, i, flush=True)
