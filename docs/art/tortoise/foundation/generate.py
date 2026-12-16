"""Foundation study: shell switches and head options on A, Mountain Elder.
python generate.py [--out renders]                              every combination shown for review
python generate.py --one --head sage --no-scutes --no-rim       a single combination (add --candidate B/C/D)"""
import argparse, hashlib, json, os
from dataclasses import replace
import numpy as np
from PIL import Image
from tortoise import anatomy as A, engine as N, paint as P
def spec(c='A', head='current', scutes=True, rim=True):
    T = A.CANDIDATES[c](); return replace(T, head=head, shell=replace(T.shell, scutes=scutes, rimseg=rim))
SHELL = {'scutes_on_rim_on':(1,1), 'scutes_on_rim_off':(1,0), 'scutes_off_rim_on':(0,1), 'smooth':(0,0)}
def jobs():
    for n, (s, r) in SHELL.items(): yield 'shell/'+n, spec(scutes=bool(s), rim=bool(r))
    for c in 'BCD': yield f'underlying/{c}_smooth', spec(c, scutes=False, rim=False)
    for h in A.HEADS:
        if h != 'current': yield 'head/'+h, spec(head=h)
def write(T, d, out, man):
    m = A.build(T); os.makedirs(os.path.join(out, d), exist_ok=True)
    for v, y in N.FACINGS.items(): r = P.render(m, y)['rgba']; Image.fromarray(r).save(os.path.join(out, d, v+'.png')); man[f'{d}/{v}'] = hashlib.sha256(r.tobytes()).hexdigest()
if __name__ == '__main__':
    p = argparse.ArgumentParser(); p.add_argument('--out', default='renders'); p.add_argument('--one', action='store_true'); p.add_argument('--candidate', default='A', choices='ABCD'); p.add_argument('--head', default='current', choices=list(A.HEADS))
    p.add_argument('--no-scutes', action='store_true'); p.add_argument('--no-rim', action='store_true'); a = p.parse_args(); man = {}
    for d, T in ([('one', spec(a.candidate, a.head, not a.no_scutes, not a.no_rim))] if a.one else jobs()): write(T, d, a.out, man); print(d)
    json.dump(man, open(os.path.join(a.out, 'sha256.json'), 'w'), indent=1)
