"""Append the battle-view rows (animals.BATTLE_YAW) to monster sheets that were built before the
battle view existed, leaving every row already there byte-for-byte the same.

  python3 add_battle_view.py                       # the monsters that ship with the game
  python3 add_battle_view.py path/to/monsters/<id> ...
"""
import json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import animals as AN
import monster_builder as MB

BUNDLED = os.path.join(HERE, '..', '..', 'assets', 'generated', 'monsters')


def add_battle(folder):
    meta = json.load(open(os.path.join(folder, 'monster.json')))
    info = json.load(open(os.path.join(folder, 'sheet.json')))
    if any(r['facing'] == 'battle' for r in info['rows']):
        print('  has a battle view already:', folder)
        return False
    m = meta['builder']
    a = AN.animals().get(m.get('animal'))
    if not m.get('chimera') and (a is None or 'battle' not in getattr(a, 'yaw', {})):
        print('  no battle view for this animal (side view is used):', folder)
        return False
    saved = AN.FACINGS
    AN.FACINGS = ('battle',)
    try:
        sheet, cell, pivot = MB.build_sheet(m, None)
    finally:
        AN.FACINGS = saved
    w, h = info['cell']
    atlas = np.array(Image.open(os.path.join(folder, 'sheet.png')).convert('RGBA'))
    anims = [r['anim'] for r in info['rows']]
    anims = list(dict.fromkeys(anims))
    cols = max(info['cols'], max(len(sheet['anims'][an]['battle']) for an in anims if an in sheet['anims']))
    if cols * w > atlas.shape[1]:
        atlas = np.concatenate([atlas, np.zeros((atlas.shape[0], cols * w - atlas.shape[1], 4), np.uint8)], 1)
    extra = []
    for an in anims:
        frames = sheet['anims'].get(an, {}).get('battle')
        if not frames:
            continue
        row = np.zeros((h, atlas.shape[1], 4), np.uint8)
        for ci, fr in enumerate(frames):
            fh, fw = fr.shape[:2]
            row[:min(h, fh), ci * w:ci * w + min(w, fw)] = fr[:h, :w]
        extra.append(row)
        info['rows'].append({'anim': an, 'facing': 'battle', 'frames': len(frames), 'fps': float(sheet['fps'].get(an, 6))})
    atlas = np.concatenate([atlas] + extra, 0)
    info['cols'] = cols
    Image.fromarray(atlas).save(os.path.join(folder, 'sheet.png'))
    json.dump(info, open(os.path.join(folder, 'sheet.json'), 'w'), indent=1)
    print('  added %d battle rows: %s' % (len(extra), folder))
    return True


if __name__ == '__main__':
    targets = sys.argv[1:] or sorted(os.path.join(BUNDLED, d) for d in os.listdir(BUNDLED)
                                     if os.path.exists(os.path.join(BUNDLED, d, 'monster.json')))
    for t in targets:
        add_battle(t)
