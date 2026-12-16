from dataclasses import replace
from pathlib import Path
from itertools import product
import hashlib,json
import numpy as np
from PIL import Image
from tortoise import anatomy as A, engine as E, paint as P, materials as M
from reproduce import model_for
root=Path(__file__).resolve().parent
model=model_for('A','1')
# Capture is geometry-only and reused for material choices.
checks=0
for view in ('battle','left'):
    c=E.capture(model,E.FACINGS[view]); old=P.paint(c,model)
    assert np.array_equal(old['rgb'],M.paint_selected(c,model)['rgb'])
    shell=c['cov']&(c['grp']==99); body=~shell
    images={}
    for skin,sh in product(M.skins,M.shells):
        m=dict(model,spec=replace(model['spec'],skin_material=skin,shell_material=sh))
        p=M.paint_selected(c,m); images[skin,sh]=p['rgb']; checks+=1
        assert np.array_equal(p['alpha'],old['alpha'])
    for skin,sh in images:
        assert np.array_equal(images[skin,sh][body],images[skin,'reeves'][body])
        assert np.array_equal(images[skin,sh][shell],images['reeves',sh][shell])
    for ident,_,skin,sh in M.combos:
        actual=np.dstack([images[skin,sh],old['alpha']]); expected=json.loads((root/'material_rgba_sha256.json').read_text())[f'{ident}/{view}']
        assert hashlib.sha256(actual.tobytes()).hexdigest()==expected, (ident,view)
# Try across body types, wild shell, scute-free, rim override; verify ordinary render path.
for body in ('A','B','C','D'):
    spec=replace(A.CANDIDATES[body](),skin_material='terrapin',shell_material='coin',scute_material='box',rim_material='spotted')
    model=A.build(spec); p=P.render(model,E.FACINGS['battle']); assert p['alpha'].any()
    assert np.isfinite(p['cap']['normal'][p['cap']['cov']]).all()
for sh,sc in [('G','8'),('H','10'),('I','0'),('J','7')]:
    m=model_for(sh,sc); m=dict(m,spec=replace(m['spec'],skin_material='coin',shell_material='radiated'))
    assert P.render(m,E.FACINGS['left'])['alpha'].any()
print(f'PASS: {checks} material/view combinations; slot isolation, legacy palette, historical material parity; 4 body types and 4 shell/scute spot checks')
