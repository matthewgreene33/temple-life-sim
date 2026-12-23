from concurrent.futures import ProcessPoolExecutor,as_completed
from dataclasses import replace
from catalog import Cat
from cat_builder import render_job
jobs=[]
for field,values in {'accessories':['horns','crown','dorsal_spines','ankle_guards','guardian_set','foo_face','guardian_collar','guardian_bell','limb_scrolls'],'mane':['short_crest','royal_bib','windswept','cascading','temple_curls'],'cheek':['tiger_ruff','long_cheek','split_ruff','beard']}.items():
 for val in values:jobs.append((replace(Cat(),**{field:val}),'idle',0,'profile',f'partside_{field}_{val}'))
with ProcessPoolExecutor(max_workers=6) as p:
 fs={p.submit(render_job,j):j for j in jobs}
 for f in as_completed(fs):
  try:f.result()
  except Exception as e:print('ERROR',fs[f][-1],repr(e),flush=True)
