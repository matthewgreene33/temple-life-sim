"""All layer options geometry-validated and a repeatable random cat gallery."""
import os, json, dataclasses, time
from pathlib import Path
import numpy as np
from concurrent.futures import ProcessPoolExecutor,as_completed
from catalog import Cat, layers, random_cat, affinity
import cat_builder as B
from PIL import Image,ImageDraw,ImageFont
OUT=Path('review');OUT.mkdir(exist_ok=True)
def validate():
 # Every selector compiled, animated at different phases and every mouth tested.
 combos=[]
 for field,opts in layers().items():
  for opt in opts:
   combos.append((field,opt,dataclasses.replace(Cat(),**{field:opt})))
 # Also cross skulls with all jaws and all ears on genuine donor models.
 for head in layers()['head']:
  for jaw in layers()['jaw']:
   combos.append(('head/jaw',head+'/'+jaw,dataclasses.replace(Cat(),head=head,jaw=jaw)))
  for ear in layers()['ears']:
   combos.append(('head/ears',head+'/'+ear,dataclasses.replace(Cat(),head=head,ears=ear)))
 records=[]
 for field,opt,c in combos:
  for kind,t,gape in [('idle',0,0),('walk',.42,0),('battle',0,36)]:
   p=B.pose(c,kind,t);p['gape']=gape;s,*_=B.assemble(c,p);a,n=s.packed()
   assert len(s.sockets)==51 and np.isfinite(a['a']).all() and np.isfinite(a['b']).all()
   for j in a[:n]:
    if j['kind']==1:assert np.linalg.norm(j['a']-j['b'])>abs(j['r1']-j['r2'])
   records.append((field,opt,kind,n))
 # Preserve approved tiger source model at the exact recovered idle pose.
 s,*_=B.assemble(Cat(),B.pose(Cat()));a,n=s.packed();b=np.load('renders/recover_test.npz')['primitives']
 assert a.shape==b.shape and all(np.allclose(a[k],b[k],atol=1e-12) for k in a.dtype.names)
 info={'layer_count':len(layers()),'options':{k:len(v) for k,v in layers().items()},'tests':len(records),'exact_tiger_geometry_within_float_roundoff':True,'cross_skull_checks':True,'records':records}
 (OUT/'validation.json').write_text(json.dumps(info,indent=2));print('Validated',len(records),'model constructions',flush=True)

def gallery():
 # Natural and fantasy batches reproducible from PRNG seeds. No variant hand sculpting.
 configs=[('N01',random_cat(0,True)),('N02',random_cat(2,True)),('N03',random_cat(4,True)),('N04',random_cat(7,True)),('F01',random_cat(14)),('F02',random_cat(20)),('F03',random_cat(21)),('F04',random_cat(22))]
 # Include exact approved Tiger control and a natural lion, for preservation QA.
 configs=[('Tiger',Cat())]+configs
 if (OUT/'random_configs.json').exists():configs=[(k,Cat(**v)) for k,v in json.loads((OUT/'random_configs.json').read_text()).items()]
 else:(OUT/'random_configs.json').write_text(json.dumps({k:c.as_dict() for k,c in configs},indent=2))
 jobs=[(c,'battle' if v=='battle' else 'idle',0,v,'review_'+k+'_'+v) for k,c in configs for v in ('battle','profile','down','up')]
 res=[];errors=[]
 with ProcessPoolExecutor(max_workers=6) as pool:
  futures={pool.submit(B.render_job,j):j for j in jobs}
  for fut in as_completed(futures):
   try:res.append(fut.result())
   except Exception as e:errors.append((futures[fut][-1],repr(e)));print('ERROR',errors[-1],flush=True)
 (OUT/'render_validation.json').write_text(json.dumps({'rendered':res,'errors':errors},indent=2))
 return configs,errors
if __name__=='__main__':
 import sys
 if 'test' in sys.argv:validate()
 if 'render' in sys.argv:gallery()
