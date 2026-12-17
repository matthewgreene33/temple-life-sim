#!/usr/bin/env python3
"""python tests/run_tests.py [--write-golden]   Everything runs without any reference image."""
import sys, os, json, hashlib, dataclasses, subprocess, builtins, time
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path[:0]=[ROOT]
opened=set()
def hook(ev,args):
    if ev=='open' and isinstance(args[0],str): opened.add(os.path.abspath(args[0]))
    if ev.startswith('socket.connect'): raise RuntimeError('network access during rendering')
sys.addaudithook(hook)
import numpy as np, mantis
from mantis import generator as G, anatomy as A, rules as R
from mantis.presets import PRESETS
import generate
rep=dataclasses.replace; GOLD=os.path.join(ROOT,'tests','golden.json'); res=[]
def check(n,ok,note=''): res.append((n,bool(ok))); print('PASS' if ok else 'FAIL',n,note,flush=True)
h=lambda f: hashlib.sha256(f.rgb.tobytes()+np.round(f.alpha*255).astype(np.uint8).tobytes()).hexdigest()[:20]
def cases():
    C={}
    for k,s in PRESETS.items():
        for y in G.FACINGS.values(): C[f'preset/{k}/{y}']=rep(s,yaw=y)
    for m in G.PRIMARY: C['material/'+m]=G.Spec(material=m,yaw=90)
    for o in G.OVERLAYS: C['overlay/stone+'+o]=G.Spec(material='stone',overlays=(o,),yaw=90)
    for f,v in (('body',A.BODIES),('head',A.HEADS),('jaw',A.JAWS),('antenna',A.ANTENNAE),('scythe',A.SCYTHES),('eyes',G.EYE_STYLES)):
        for x in v: C[f'{f}/{x}']=rep(G.Spec(),**{f:x})
    for a in A.BODY_ACCESSORIES+A.SCYTHE_ACCESSORIES: C['accessory/'+a]=G.Spec(accessories=(a,),yaw=90)
    # Historical golden seed fixtures are fixed specifications, not current roll outcomes.
    seeds=json.load(open(os.path.join(ROOT,'tests','archival_seed_specs.json')))
    for s, spec in seeds.items(): C[f'seed/{s}']=G.Spec(**spec)
    for a in ('idle','move','scythe','praying'): C['anim/'+a]=rep(PRESETS['ruby_duelist'],anim=a,frame=3,yaw=90)
    return C
t=time.time(); H={k:h(G.render(s)) for k,s in cases().items()}
if '--write-golden' in sys.argv: json.dump(H,open(GOLD,'w'),indent=1); print('wrote',len(H))
g=json.load(open(GOLD)); bad=[k for k in g if H.get(k)!=g[k]]; check('golden renders reproduce',not bad and len(g)==len(H),f'{len(g)-len(bad)}/{len(g)} {bad[:4]} in {time.time()-t:.0f}s')
check('deterministic',h(G.render(PRESETS['ruby_duelist']))==H['preset/ruby_duelist/0'])
img=[p for p in opened if p.lower().endswith(('.png','.jpg','.jpeg','.webp','.gif','.npz','.npy'))]; check('no image or pixel buffer is read at runtime',not img,str(img[:3]))
a=G.render(G.Spec(material='ruby',yaw=90)).rgb; b=G.render(G.Spec(material='ruby',yaw=-90)).rgb; check('left facing is not a mirrored right facing',(a[:,1:]!=b[:,:0:-1]).any())
for k,s in (('ruby_duelist',PRESETS['ruby_duelist']),('thousand_eyed',G.Spec(material='thousand_eyed',accessories=('Blade fin',))),('blossom',G.Spec(material='blossoming_thicket'))):
    for part in ('head','arm_left','arm_right','body'):
        f=G.render(rep(s,remove=(part,))); left={f.names[i] for i in np.unique(f.own if hasattr(f,'own') else f.owner) if i>=0}; check(f'removal {k} -{part}',not any(x==part or x.startswith(part+'_') for x in left))
def raises(**k):
    try: G.render(G.Spec(**k)); return False
    except ValueError: return True
check('rejected crescent scythe cannot be built',raises(scythe='crescent')); check('rejected jaws cannot be built',all(raises(jaw=j) for j in ('trident','axe','corkscrew','scorpion','cage','sickles'))); check('bone cannot be secondary',raises(overlays=('bone',)))
P=[generate.roll(s,False) for s in range(400)]; check('pending Amber Mosaic eye never rolls',all(p.eyes!='amber_mosaic' for p in P)); check('experimental viper head never rolls',all(p.head!='viper' for p in P)); check('Living Bone never rolls with fire',all(not(p.material=='living_bone' and 'fire' in p.overlays) for p in P))
check('retired Thousand-Eyed never rolls (both pools)',all(p.material not in R.RETIRED_MATERIALS and not set(p.overlays)&set(R.RETIRED_OVERLAYS) for approved in (True,False) for p in (generate.roll(s,approved) for s in range(2000))))
code="import sys;sys.path.insert(0,%r);import mantis,hashlib;from mantis import generator as G;from mantis.presets import PRESETS;print([hashlib.sha256(G.render(s).rgb.tobytes()).hexdigest() for s in (PRESETS['ruby_duelist'],G.Spec(material='jade',yaw=180))])"%ROOT
o=[subprocess.run([sys.executable,'-c',code],env={**os.environ,'MANTIS_NUMPY':v},capture_output=True,text=True).stdout for v in ('','1')]; check('C raymarcher and NumPy raymarcher agree pixel for pixel',o[0]==o[1] and o[0])
jaw_test=subprocess.run([sys.executable,os.path.join(ROOT,'tests','test_jaw_attachment.py')],capture_output=True,text=True); check('head/jaw attachment regression',jaw_test.returncode==0,jaw_test.stdout.strip() or jaw_test.stderr.strip())
n=sum(not k for _,k in res); print(f'{len(res)-n} passed, {n} failed'); sys.exit(bool(n))
