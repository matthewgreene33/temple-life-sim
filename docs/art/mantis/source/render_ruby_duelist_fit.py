from concurrent.futures import ProcessPoolExecutor
from threadpoolctl import threadpool_limits
from PIL import Image,ImageDraw,ImageFont
import numpy as np
from pathlib import Path
from mantis_ruby_duelist_fit import render,BG
Y=(0,90,-90,180)
def run(y):
 with threadpool_limits(limits=1):return render(y)
if __name__=='__main__':
 with ProcessPoolExecutor(max_workers=4) as ex: rows=list(ex.map(run,Y))
 dest=Path('../review/ruby_fit');dest.mkdir(exist_ok=True)
 np.savez_compressed(dest/'native.npz',rows=rows)
 refs=[np.load('/tmp/ruby_target_'+str(y)+'.npy') for y in Y]
 # Identically registered and scaled crops, side by side.
 im=Image.new('RGB',(780,1260),(32,38,42));d=ImageDraw.Draw(im);f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',17);b=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',24)
 d.text((14,10),'RUBY DUELIST / RECONSTRUCTION',font=b,fill=(242,240,223));d.text((14,40),'Original (left) / new procedural fit (right) • 2x native',font=f,fill=(180,193,188))
 for j,(a,c) in enumerate(zip(refs,rows)):
  # Each panel 2.25x for full four rows while preserving same pixel alignment.
  masks=[np.any(t!=BG,axis=-1) for t in (a,c)];m=masks[0]|masks[1];yy,xx=np.where(m);box=(xx.min()-2,yy.min()-2,xx.max()+3,yy.max()+3)
  # restrict to 2x if needed; 3x will fit row height if crop <88px, else 2x.
  scale=2
  x0,y0,x1,y1=box;w=(x1-x0)*scale;h=(y1-y0)*scale
  y=66+j*298;d.text((14,y),('Front','Right','Left','Rear')[j],font=f,fill=(242,240,223))
  for k,t in enumerate((a,c)):
   x=10+390*k;d.rounded_rectangle((x,y+26,x+380,y+291),7,fill=BG);tile=Image.fromarray(t.astype(np.uint8)).crop(box).resize((w,h),Image.Resampling.NEAREST);im.paste(tile,(x+(380-w)//2,y+26+(265-h)//2))
 im.save(dest/'comparison.png')
