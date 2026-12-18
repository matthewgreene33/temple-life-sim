"""Ten candidate supernatural eye styles, rendered on a common loggerhead anatomy."""
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import json
import eye_review22 as review
from tortoise.eyes import FANTASY_EYES
review.OUT=Path('eye_review23');review.OUT.mkdir(exist_ok=True)
if __name__=='__main__':
    jobs=[('loggerhead',eye,view) for eye in FANTASY_EYES for view in ('battle','side')]
    with ProcessPoolExecutor(max_workers=4) as pool:
        results=list(pool.map(review.run,jobs))
    (review.OUT/'metrics.json').write_text(json.dumps(results,indent=2))
    rows=[('loggerhead',e,f'{i+1}. {s.title}') for i,(e,s) in enumerate(FANTASY_EYES.items())]
    for view in ('battle','side'):
        review.sheet(rows,[view],'head',5,f'Supernatural_Eyes_{view.title()}.png',f'SUPERNATURAL EYES · {view.upper()} · 5×')
    review.sheet(rows,['battle'],'full',1,'Supernatural_Eyes_Native.png','SUPERNATURAL EYES · NATIVE SCALE · 1×')
    print('Rendered',len(results),'SDF views',flush=True)
