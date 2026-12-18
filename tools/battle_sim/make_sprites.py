"""Builds the sprite atlases for the browser battle simulator (tools/battle_sim/) from the game's
own generated art:
  disciples.png  - 32 random disciples from assets/tools/generator.py: per row, 4 idle frames
                   seen from behind (allies) then 4 facing us (enemies), 32x48 cells.
  portraits.png  - their 96x96 portraits in one row.
  monster_<id>.png - each Monster Builder beast: row 0 idle facing us, row 1 its attack.
  sprites.js     - layout (window.SPRITES).
Run from the repo root: python3 tools/battle_sim/make_sprites.py
"""
import json, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, 'assets', 'tools'))
import generator as G  # noqa: E402

OUT = os.path.join(ROOT, 'tools', 'battle_sim', 'sprites')
os.makedirs(OUT, exist_ok=True)
N = 32
meta = {'disciples': [], 'monsters': {}}

sheet = np.zeros((N * 48, 8 * 32, 4), np.uint8)
ports = np.zeros((96, N * 96, 4), np.uint8)
for i in range(N):
    c = G.random_disciple(2000 + i * 13)
    for k, (row, col0) in enumerate(((3, 0), (0, 4))):   # idle from behind (allies), idle facing us (enemies)
        for f in range(4):
            fr, _ = G.sprite(c, row, f)
            sheet[i * 48:(i + 1) * 48, (col0 + f) * 32:(col0 + f + 1) * 32] = fr
    p, _ = G.portrait(c)
    ports[:, i * 96:(i + 1) * 96] = p
    meta['disciples'].append({'rank': c['rank'], 'build': c['build'], 'blade': bool(c.get('blade'))})
Image.fromarray(sheet).save(os.path.join(OUT, 'disciples.png'))
Image.fromarray(ports).save(os.path.join(OUT, 'portraits.png'))

MON = os.path.join(ROOT, 'assets', 'generated', 'monsters')
for mid in sorted(os.listdir(MON)):
    info = json.load(open(os.path.join(MON, mid, 'sheet.json')))
    img = Image.open(os.path.join(MON, mid, 'sheet.png')).convert('RGBA')
    W, H = info['cell']
    rows = info['rows']
    anims = [r['anim'] for r in rows]
    attack = next((a for a in ('scythe', 'praying') if a in anims), 'move')
    out_rows = []
    for anim in ('idle', attack):
        ri = next(i for i, r in enumerate(rows) if r['anim'] == anim and r['facing'] == 'down')
        out_rows.append((ri, rows[ri]['frames'], rows[ri].get('fps', 8)))
    frames = max(r[1] for r in out_rows)
    strip = Image.new('RGBA', (frames * W, 2 * H))
    for k, (ri, n, fps) in enumerate(out_rows):
        strip.paste(img.crop((0, ri * H, n * W, (ri + 1) * H)), (0, k * H))
    strip.save(os.path.join(OUT, f'monster_{mid}.png'))
    meta['monsters'][mid] = {'cell': [W, H], 'pivot': info['pivot'], 'idle': [out_rows[0][1], out_rows[0][2]],
                             'attack': [out_rows[1][1], out_rows[1][2]]}
open(os.path.join(OUT, 'sprites.js'), 'w').write('window.SPRITES = ' + json.dumps(meta) + ';\n')
print('ok', len(meta['disciples']), list(meta['monsters']))
