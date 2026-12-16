"""Generate Great Tortoise art with independently selected anatomy and materials."""
import argparse
from dataclasses import replace
from pathlib import Path
import json
from PIL import Image
from tortoise import anatomy as A, shell as SH, engine as E, paint as P, materials as M

ROOT=Path(__file__).resolve().parent
CAT=json.loads((ROOT/'catalog.json').read_text())

def build(body='A', shell='A', scutes='1', skin_material=None, shell_material=None,
          scute_material=None, rim_material=None, rim=False):
    if shell not in CAT['active_shells'] or scutes not in CAT['active_scutes']:
        raise ValueError('Choose an approved shell and scute ID')
    base=A.CANDIDATES[body]()
    # Anatomy is built first. Shell profile changes cannot silently resize torso/plastron.
    model=A.build(base)
    sh=replace(A.CANDIDATES['A']().shell,scutes=False,rimseg=rim)
    sh=replace(sh,**CAT['shells'][shell]['overrides']); sh=replace(sh,**CAT['scutes'][scutes]['overrides'])
    spec=replace(base,shell=sh,skin_material=skin_material,shell_material=shell_material,
                 scute_material=scute_material,rim_material=rim_material)
    frame=model['frames']['body']
    return dict(model,spec=spec,shell=SH.build(sh,E.lib(),frame.R,frame.c))

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--body',choices=list(A.CANDIDATES),default='A')
    p.add_argument('--shell',choices=CAT['active_shells'],default='A')
    p.add_argument('--scutes',choices=CAT['active_scutes'],default='1')
    p.add_argument('--skin-material',choices=M.skins)
    for slot in ('shell','scute','rim'): p.add_argument(f'--{slot}-material',choices=M.shells)
    p.add_argument('--rim',action='store_true'); p.add_argument('--out',type=Path,default=ROOT/'out')
    p.add_argument('--views',nargs='+',choices=E.FACINGS,default=['battle','left'])
    a=p.parse_args(); m=build(a.body,a.shell,a.scutes,a.skin_material,a.shell_material,a.scute_material,a.rim_material,a.rim)
    a.out.mkdir(parents=True,exist_ok=True)
    for v in a.views: Image.fromarray(P.render(m,E.FACINGS[v])['rgba']).save(a.out/(v+'.png'))
