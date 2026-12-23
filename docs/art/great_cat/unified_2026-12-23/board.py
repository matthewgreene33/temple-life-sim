from PIL import Image,ImageFont,ImageDraw
from pathlib import Path
I=Image.new('RGB',(1140,1530),'#20212d')
d=ImageDraw.Draw(I)
def text(x,y,t,size=17,col='#ffdfac'):
 d.text((x,y),t,anchor='mm',font=ImageFont.truetype('C:/Windows/Fonts/segoeuib.ttf',size),fill=col)
def put(k,x,y,r):
 p=Path('renders/'+k+'.png')
 if not p.exists():return
 a=Image.open(p).convert('RGBA');a=a.crop(a.getbbox())
 a=a.resize((a.width*r,a.height*r),0)
 I.paste(a,(x-a.width//2,y-a.height//2),a)
text(570,29,'REVIEW 13    /    BASE CAT',20)
put('base_battle',310,175,3)
put('base_walk_side',805,175,3)
for i,key in enumerate(['dot','codex']):
 x=285+i*570
 text(x,345,key.upper(),27)
 put(key+'_battle',x,518,3)
 put(key+'_walk_side',x,832,3)
 put(key+'_front',x-123,1170,3)
 put(key+'_rear',x+123,1170,3)
 for j,(name,dx) in enumerate(zip(['battle','walk_side','front','rear'],[-188,-20,125,208])):
    put(key+'_'+name,x+dx,1450,1)
for y,title in [(377,'BATTLE'),(680,'SIDE'),(974,'DOWN   /   UP'),(1370,'NATIVE SIZE')]:
 text(570,y,title,15,'#bdc5dd')
I.save('Great_Cat_13_Comparison.png')


