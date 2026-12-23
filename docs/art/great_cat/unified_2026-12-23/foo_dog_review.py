from pathlib import Path
exec(Path('mixed_cat.py').read_text().split('print(dict')[0])
from concurrent.futures import ProcessPoolExecutor
from foo_dog_mane import sculpt
from PIL import Image, ImageDraw, ImageFont
import copy
# Use exactly the cleaned face, body, legs, paws, and coat from the previous review.
base_model=T.make_model
def make_model(code):
 s,h,R,line=base_model(code);sculpt(s,h,R,q['head']);return s,h,R,line
T.make_model=make_model
T.POSES['mix']['mane']='none'
walk=copy.deepcopy(T.POSES['ambush'])
walk.update(ik=True,S=43,H=44,head=(0,39,34),pitch=2,yaw=0,gape=0,mane='none',tuft=False,
 front=[(-12.9,2.65,24),(12.9,2.65,19)],rear=[(-9.4,2.65,-27),(9.4,2.65,-31)],
 elbow=[(-12.5,21,12),(12.5,22,12)],knee=[(-9.6,22,-14),(9.6,23,-17)],hock=[(-10.2,9,-30),(10.2,10,-33)],tail=0)
T.POSES['directional']=walk
jobs=[('mix',25,18,'foo_battle'),('directional',0,24,'foo_front'),('directional',180,24,'foo_rear'),('directional',90,24,'foo_walk_side')]
with ProcessPoolExecutor(max_workers=4) as e:manifest=list(e.map(T.render,jobs))
views=[('Front · moving down','foo_front'),('Rear · moving up','foo_rear'),('Side · left / mirrored right','foo_walk_side'),('Battle pose · original angle','foo_battle')]
I=[Image.open('renders/'+stem+'.png').convert('RGBA') for _,stem in views];cropped=[a.crop(a.getbbox()) for a in I]
bg=(48,57,59);f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',18);f2=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
cw=max(max(a.width for a in cropped)*3+24,440);ch=max(a.height for a in cropped)*3+40
board=Image.new('RGB',(cw*2,ch*2+145),bg);d=ImageDraw.Draw(board)
for k,((title,_),a) in enumerate(zip(views,cropped)):
 x=(k%2)*cw;y=(k//2)*ch
 d.text((x+12,y+8),title+' · 3×',font=f,fill=(242,229,202))
 a=a.resize((a.width*3,a.height*3),Image.Resampling.NEAREST);board.paste(a,(x+(cw-a.width)//2,y+ch-8-a.height),a)
d.text((12,2*ch+8),'Native scale · 1×',font=f,fill=(242,229,202))
for k,a in enumerate(cropped):
 x=k*(cw*2//4);ww=cw*2//4;board.paste(a,(x+(ww-a.width)//2,2*ch+115-a.height),a);d.text((x+12,2*ch+119),['Front','Rear','Side','Battle'][k],font=f2,fill=(220,218,200))
board.save('Great_Cat_Foo_Dog_Mane_01.png')
# enlarged head comparison of original mane and new accessory.
front=[Image.open('renders/'+s+'.png').convert('RGBA') for s in ['mixed_front','foo_front']]
out=Image.new('RGB',(650,380),bg);dr=ImageDraw.Draw(out)
for j,(title,a) in enumerate(zip(['Cascading mane','Temple curls'],front)):
 crop=a.crop((116,54,180,136)).resize((256,328),Image.Resampling.NEAREST)
 dr.text((j*325+15,8),title,font=f,fill=(242,229,202));out.paste(crop,(j*325+34,36),crop)
out.save('Great_Cat_Foo_Dog_Mane_Closeup.png')
Path('foo_mane_manifest.json').write_text(json.dumps(manifest,indent=2))
