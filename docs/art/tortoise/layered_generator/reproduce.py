"""Recreate historical raw RGBA renders; compare with archived review hashes."""
from dataclasses import replace
from pathlib import Path
import hashlib, json
import numpy as np
from PIL import Image
from tortoise import anatomy as A, shell as SH, engine as E, paint as P

root = Path(__file__).resolve().parent
catalog = json.loads((root / 'catalog.json').read_text())
expected = json.loads((root / 'rgba_sha256.json').read_text())
base = A.CANDIDATES['A']()
base = replace(base, shell=replace(base.shell, scutes=False, rimseg=False))
body = A.build(base)
body_bytes = E.pack(body['prims']).tobytes()

def model_for(shell_id, scute_id='0', historical_wild=False):
    sp = replace(base.shell, **catalog['shells'][shell_id]['overrides'])
    sp = replace(sp, **catalog['scutes'][scute_id]['overrides'])
    spec = replace(base, shell=sp)
    if historical_wild:
        # Original wild-combo study rebuilt torso/plastron from shell dimensions.
        # Preserve those exact images. For future comparisons use the locked body.
        return A.build(spec)
    model = dict(body, spec=spec, shell=SH.build(sp, E.lib(), body['frames']['body'].R, body['frames']['body'].c))
    assert E.pack(model['prims']).tobytes() == body_bytes
    return model

if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=root / 'reproduced')
    args = parser.parse_args()
    models = [('shell', s, s, '0') for s in catalog['shells']]
    models += [('scute', s, 'A', s) for s in catalog['scutes']]
    models += [('wild', c, c[0], c[1:]) for c in catalog['wild_combos']]
    checked = 0
    for kind, ident, s, c in models:
        model = model_for(s, c, historical_wild=(kind == 'wild'))
        for view in ('battle', 'left'):
            key = f'{kind}/{ident}/{view}'
            p = P.render(model, E.FACINGS[view]); arr = p['rgba']
            digest = hashlib.sha256(arr.tobytes()).hexdigest()
            assert digest == expected[key], (key, digest, expected[key])
            mask = p['cap']['cov']; ys, xs = np.where(mask)
            assert xs.min() > 0 and ys.min() > 0 and xs.max() < E.W-1 and ys.max() < E.H-1
            assert np.isfinite(p['cap']['normal'][mask & (p['cap']['grp']==99)]).all()
            out = args.out / (key + '.png'); out.parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(arr).save(out); checked += 1
            print(key, digest, flush=True)
    assert checked == len(expected)
    print(f'Verified {checked} original raw RGBA hashes.')
