"""Full eight-frame materialized slither with a fixed world pivot."""
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from PIL import Image
import serpent_catalog as S
import catalog_review as R
ROOT=Path(__file__).parent;OUT=ROOT/'catalog_review';RAW=OUT/'raw'
def job(x):
    i,v=x;spec=replace(R.examples()['mixtures'][0][1],anim='move',frame=i,facing=v)
    im,em,m,c=S.render(spec,RAW/f'full_move_{i:02d}_{v}.png')
    b=im.getbbox(); assert b and b[0]>0 and b[1]>0 and b[2]<S.CANVAS[0] and b[3]<S.CANVAS[1],b
    return i,v,b
if __name__=='__main__':
    with ProcessPoolExecutor(max_workers=6) as x:
        for r in x.map(job,[(i,v) for i in range(8) for v in ('battle','left')]):print(r,flush=True)
    for v in ('battle','left'):
        ids=[f'full_move_{i:02d}_{v}' for i in range(8)];box=R.bounds(ids,8);w=(box[2]-box[0])*2;h=(box[3]-box[1])*2;fr=[]
        for id in ids:
            a=Image.new('RGB',(w,h),S.F.BG);R.paste(a,R.read(id),0,0,box,2);fr.append(a)
        full=Image.new('RGB',(w,h*8))
        for i,p in enumerate(fr):full.paste(p,(0,i*h))
        pal=full.quantize(256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE);fr=[a.quantize(palette=pal,dither=Image.Dither.NONE) for a in fr]
        fr[0].save(OUT/f'material_move_{v}.gif',save_all=True,append_images=fr[1:],duration=100,loop=0,disposal=2,optimize=False)
