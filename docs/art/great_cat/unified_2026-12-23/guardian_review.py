from pathlib import Path
exec(Path('foo_dog_review.py').read_text().split('with ProcessPoolExecutor')[0])
from guardian_accessories import temple_curls,collar,limb_scrolls
from concurrent.futures import ProcessPoolExecutor
from PIL import Image,ImageDraw,ImageFont
import os
# preserve exact existing pose definitions and cleaned face. Rebuild only accessories.
base=base_model
OPTIONS=dict(mane=True,collar=True,bell=True,scrolls=True,face=False)
if os.environ.get('FACE')=='1':
 import foo_dog_face
 OPTIONS['face']=True
def assemble(code):
 s,h,R,line=base(code)
 if OPTIONS['mane']:temple_curls(s,h,R,q['head'])
 if OPTIONS['collar'] or OPTIONS['bell']:collar(s,OPTIONS['collar'],OPTIONS['bell'])
 if OPTIONS['scrolls']:limb_scrolls(s)
 if OPTIONS['face']:foo_dog_face.sculpt(s,h,R,q['head'])
 return s,h,R,line
T.make_model=assemble
# Rich, warm bronze and darker bas-relief. Independent material choices.
newpal=np.array([
 [[50,36,26],[81,57,32],[123,87,42],[164,119,58],[200,151,76],[224,181,111]],
 [[53,41,31],[97,73,42],[154,116,61],[205,163,91],[240,201,127],[255,223,170]],
 [[45,21,24],[81,29,34],[126,39,40],[176,56,44],[221,83,59],[247,125,89]],
 [[40,25,20],[70,44,24],[108,68,30],[155,101,46],[193,145,73],[225,174,96]],
 [[61,38,27],[102,63,36],[141,88,43],[176,119,60],[210,155,85],[232,180,116]],
 [[43,30,24],[83,51,26],[126,80,37],[175,117,51],[214,156,79],[245,189,111]],
 ],np.uint8)
offset=len(T.PALETTES);T.PALETTES=np.concatenate([T.PALETTES,newpal])
orig=T.materials
def mat(P,n,own,s,h,R,line,code):
 idx,fur=orig(P,n,own,s,h,R,line,code)
 for i,k in enumerate(['guardian_collar','guardian_trim','guardian_bead','guardian_bell','guardian_scroll','guardian_scroll_ridge']):
  idx[own==k]=offset+i;fur[own==k]=0.
 # Deliberate carve shading rather than fur noise on temple mane.
 lock=np.isin(own,['mane','mane_highlight','mane_lock']);fur[lock]=0.
 if OPTIONS['face']:idx=foo_dog_face.pigment(idx,own)
 return idx,fur
T.materials=mat
jobs=[('mix',25,18,'guardian_battle'),('directional',0,24,'guardian_front'),('directional',180,24,'guardian_rear'),('directional',90,24,'guardian_walk_side')]
with ProcessPoolExecutor(max_workers=4) as e:manifest=list(e.map(T.render,jobs))
views=[('Front · moving down','guardian_front'),('Rear · moving up','guardian_rear'),('Side · left / mirrored right','guardian_walk_side'),('Battle pose · original angle','guardian_battle')]
I=[Image.open('renders/'+stem+'.png').convert('RGBA') for _,stem in views];cropped=[a.crop(a.getbbox()) for a in I]
bg=(48,57,59);f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',18);f2=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
cw=max(max(a.width for a in cropped)*3+24,440);ch=max(a.height for a in cropped)*3+40
board=Image.new('RGB',(cw*2,ch*2+145),bg);d=ImageDraw.Draw(board)
for k,((title,_),a) in enumerate(zip(views,cropped)):
 x=(k%2)*cw;y=(k//2)*ch;d.text((x+12,y+8),title+' · 3×',font=f,fill=(242,229,202))
 a=a.resize((a.width*3,a.height*3),Image.Resampling.NEAREST);board.paste(a,(x+(cw-a.width)//2,y+ch-8-a.height),a)
d.text((12,2*ch+8),'Native scale · 1×',font=f,fill=(242,229,202))
for k,a in enumerate(cropped):
 x=k*(cw*2//4);ww=cw*2//4;board.paste(a,(x+(ww-a.width)//2,2*ch+115-a.height),a);d.text((x+12,2*ch+119),['Front','Rear','Side','Battle'][k],font=f2,fill=(220,218,200))
board.save('Great_Cat_Guardian_Set_01.png')
Path('guardian_set_manifest.json').write_text(json.dumps(manifest,indent=2))
