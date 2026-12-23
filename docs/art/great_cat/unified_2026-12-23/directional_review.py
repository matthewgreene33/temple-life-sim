from pathlib import Path
exec(Path('mixed_cat.py').read_text().split('print(dict')[0])
from concurrent.futures import ProcessPoolExecutor
# Same cat in a more upright walk-ready pose with forward head, no battle snarl.
walk=copy.deepcopy(T.POSES['ambush'])
walk.update(ik=True,S=43,H=44,head=(0,39,34),pitch=2,yaw=0,gape=0,mane='cascading',tuft=False,
 front=[(-12.9,2.65,24),(12.9,2.65,19)],rear=[(-9.4,2.65,-27),(9.4,2.65,-31)],
 elbow=[(-12.5,21,12),(12.5,22,12)],knee=[(-9.6,22,-14),(9.6,23,-17)],hock=[(-10.2,9,-30),(10.2,10,-33)],tail=0)
T.POSES['directional']=walk
jobs=[('mix',25,18,'mixed_battle'),('directional',0,24,'mixed_front'),('directional',180,24,'mixed_rear'),('directional',90,24,'mixed_walk_side')]
with ProcessPoolExecutor(max_workers=3) as e:list(e.map(T.render,jobs))
# Fixed equal view boxes and one common native pixel density, nearest-neighbor only.
views=[('Front • moving down','mixed_front'),('Rear • moving up','mixed_rear'),('Side • left / mirrored right','mixed_walk_side'),('Battle pose • original angle','mixed_battle')]
im=[Image.open('renders/'+v+'.png').convert('RGBA') for _,v in views]
cropped=[a.crop(a.getbbox()) for a in im]
bg=(48,57,59)
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',18)
font2=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
cw=max(max(a.width for a in cropped)*3+24,440);ch=max(a.height for a in cropped)*3+40
board=Image.new('RGB',(cw*2,ch*2+145),bg);d=ImageDraw.Draw(board)
for k,((title,_),a) in enumerate(zip(views,cropped)):
 x=(k%2)*cw;y=(k//2)*ch
 d.text((x+12,y+8),title+' · 3×',font=font,fill=(242,229,202))
 a=a.resize((a.width*3,a.height*3),Image.Resampling.NEAREST)
 board.paste(a,(x+(cw-a.width)//2,y+ch-8-a.height),a)
d.text((12,2*ch+8),'Native scale · 1×',font=font,fill=(242,229,202))
for k,((title,_),a) in enumerate(zip(views,cropped)):
 x=k*(cw*2//4);ww=cw*2//4
 board.paste(a,(x+(ww-a.width)//2,2*ch+115-a.height),a)
 d.text((x+12,2*ch+119),['Front','Rear','Side','Battle'][k],font=font2,fill=(220,218,200))
board.save('Great_Cat_Mixed_Head_Cleanup.png')
