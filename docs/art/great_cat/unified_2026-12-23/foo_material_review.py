"""Material-only SDF review: common canonical Ruby on the Temple Curls mane;
original Mantis Silver on the body, separate spots retained as dark silver.
Existing exact SDF ray-hit caches are used (not screen-space recoloring).
"""
from pathlib import Path
exec(Path('foo_dog_review.py').read_text().split('with ProcessPoolExecutor')[0])
from identity_materials import SILVER,silver_slots
import shared_ruby as ruby
assert Path('shared_ruby.py').read_text().strip()==Path('../turtle_pose_impl/tools/monster_builder/shared_materials/ruby.py').read_text().strip()
from PIL import Image, ImageDraw, ImageFont
from great_cat import unit
import numpy as np
MASK_SKIN=['head','jaw','muzzle','ear','hide','neck','foreleg','hindleg','paw','toe','tail','cheek_ruff']
MASK_MANE=['mane','mane_lock','mane_highlight']
results=[]
def paint(job):
 code,yaw,pitch,stem=job
 s,h,R,line=T.make_model(code);A,n=s.packed();raw=np.load('renders/'+stem+'.npz')
 assert np.array_equal(A,raw['primitives']),'geometry mismatch'
 hit=raw['hit'].reshape(-1).astype(bool);depth=raw['depth'].reshape(-1);norm=raw['normal'].reshape(-1,3);ii=np.flatnonzero(hit)
 W,H=T.W,T.H;xx=ii//4%W;yy=ii//4//W;sub=ii%4;right,up,fwd=T.camera(yaw,pitch)
 P=((xx+((sub&1)+.5)/2-T.PIVOT[0])/T.SCALE)[:,None]*right+((T.PIVOT[1]-yy-((sub>>1)+.5)/2)/T.SCALE)[:,None]*up+(depth[ii]-400)[:,None]*fwd
 own=np.array(s.owner)[raw['owner'].reshape(-1)[ii]];N=norm[ii]
 idx,fur=T.materials(P,N,own,s,h,R,line,code)
 nc=np.stack([N@right,N@up,-N@fwd],axis=1)
 light=np.clip(.43+.53*(nc@unit(np.array([-.42,.80,.46])))+.06*N[:,1],0,.999)
 shade=np.floor(np.clip(light+fur,0,.999)*6).astype(int);shade[idx==5]=np.maximum(shade[idx==5],3);shade[idx==4]=np.maximum(shade[idx==4],3)
 colors=T.PALETTES[idx,shade].copy()
 skin=np.isin(own,MASK_SKIN);mane=np.isin(own,MASK_MANE)
 marks=np.isin(idx,[2,11])&skin
 # Head-mounted materials use rigid rest-space transform; same optical field as Mantis.
 local=P.copy();headpart=np.isin(own,['head','jaw','muzzle','ear','cheek_ruff']+MASK_MANE)
 local[headpart]=(P[headpart]-h)@R+np.asarray(T.POSES['ambush']['head'])
 base=np.clip(1+np.floor(light*5).astype(int),1,5)
 slots=silver_slots(local[skin],base[skin])
 colors[skin]=SILVER[slots]
 # Separate pattern material: darkened silver, not a loss of the spots.
 colors[marks]=np.clip(colors[marks].astype(float)*.29+np.array([7,8,12]),0,255).astype(np.uint8)
 # The full canonical Ruby field (not a palette-only substitute).
 rs=ruby.tone_slots(local[mane],light[mane],base[mane])
 colors[mane]=ruby.PALETTE[rs]
 vals=np.zeros(len(hit),np.int64);vals[ii]=1+(colors[:,0].astype(int)<<16)+(colors[:,1].astype(int)<<8)+colors[:,2]
 samples=vals.reshape(H,W,4);best=np.zeros((H,W),np.int64);votes=np.zeros((H,W),int);bd=np.full((H,W),np.inf);d=depth.reshape(H,W,4)
 for j in range(4):
  a=samples[:,:,j];count=(samples==a[:,:,None]).sum(axis=2);take=(a>0)&((count>votes)|((count==votes)&(d[:,:,j]<bd)));best[take]=a[take];votes[take]=count[take];bd[take]=d[:,:,j][take]
 natural=np.array(Image.open('renders/'+stem+'.png').convert('RGBA'));mask=raw['hit'].sum(axis=2)>=2
 assert np.array_equal(natural[:,:,3]>0,mask)
 rgba=np.zeros_like(natural);c=best[mask]-1;rgba[mask,:3]=np.column_stack((c>>16,(c>>8)&255,c&255));rgba[mask,3]=255
 pm=np.pad(mask,1);edge=mask&~(pm[:-2,1:-1]&pm[2:,1:-1]&pm[1:-1,:-2]&pm[1:-1,2:])
 rgba[edge,:3]=natural[edge,:3] # original native silhouette contour / enamel
 assert np.array_equal(rgba[:,:,3],natural[:,:,3])
 out=stem+'_ruby_silver';Image.fromarray(rgba).save('renders/'+out+'.png')
 results.append(dict(view=stem,ruby_samples=int(mane.sum()),silver_samples=int(skin.sum()),pattern_samples=int(marks.sum()),unchanged_alpha=True,identical_sdf=True))
 print(results[-1],flush=True)
for job in jobs:paint(job)
views=[('Front · moving down','foo_front'),('Rear · moving up','foo_rear'),('Side · left / mirrored right','foo_walk_side'),('Battle pose · original angle','foo_battle')]
I=[Image.open('renders/'+stem+'_ruby_silver.png').convert('RGBA') for _,stem in views];cropped=[a.crop(a.getbbox()) for a in I]
bg=(48,57,59);f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',18);f2=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
cw=max(max(a.width for a in cropped)*3+24,440);ch=max(a.height for a in cropped)*3+40
board=Image.new('RGB',(cw*2,ch*2+145),bg);d=ImageDraw.Draw(board)
for k,((title,_),a) in enumerate(zip(views,cropped)):
 x=(k%2)*cw;y=(k//2)*ch;d.text((x+12,y+8),title+' · 3×',font=f,fill=(242,229,202))
 a=a.resize((a.width*3,a.height*3),Image.Resampling.NEAREST);board.paste(a,(x+(cw-a.width)//2,y+ch-8-a.height),a)
d.text((12,2*ch+8),'Native scale · 1×',font=f,fill=(242,229,202))
for k,a in enumerate(cropped):
 x=k*(cw*2//4);ww=cw*2//4;board.paste(a,(x+(ww-a.width)//2,2*ch+115-a.height),a);d.text((x+12,2*ch+119),['Front','Rear','Side','Battle'][k],font=f2,fill=(220,218,200))
board.save('Great_Cat_Ruby_Curls_Silver_01.png')
Path('foo_ruby_silver_validation.json').write_text(json.dumps(results,indent=2))
