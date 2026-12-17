import sys, json, collections
from pathlib import Path
from dataclasses import asdict, replace
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0,str(Path(__file__).parent/'engine'))
from mantis import generator as G, rules as R
from generate import roll
out=Path(__file__).parent
s=G.Spec(body='leaf',material='sapphire',antenna='feather',scythe='scimitar',blade='sapphire',hilt='brass',accessories=('Forked tail','Serrated spine'))
views=[('Front',0),('Left',-90),('Rear',180),('25° left',-25)]
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',20)
sub=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
frames=[]
for name,yaw in views:
    f=G.render(replace(s,yaw=yaw)); im=Image.fromarray(f.rgb); im.save(out/f'sapphire_{yaw}.png'); frames.append(im)
    print(name, im.size, flush=True)
w,h=frames[0].size; scale=3; pad=12; cw=w*scale; ch=h*scale
sheet=Image.new('RGB',(2*cw+3*pad,2*ch+3*pad+80),(30,37,39)); d=ImageDraw.Draw(sheet); d.text((pad,10),'Sapphire • Scimitar variation',font=font,fill='#f3eddc');d.text((pad,40),'Leaf abdomen / Forked tail / Serrated spine / Feather antennae',font=sub,fill='#c5d0cc')
for i,((name,yaw),im) in enumerate(zip(views,frames)):
    x=pad+(i%2)*(cw+pad); y=70+(i//2)*(ch+pad); sheet.paste(im.resize((cw,ch),Image.Resampling.NEAREST),(x,y));d.text((x+8,y+8),name,font=font,fill='#f3eddc')
sheet.save(out/'sapphire_scimitar_showcase.png')
# Original Hollow Night renderer, unchanged, on base anatomy.
f=G.render(G.Spec(material='hollow_night',yaw=-25)); im=Image.fromarray(f.rgb); im.resize((w*3,h*3),Image.Resampling.NEAREST).save(out/'hollow_night_preview.png')
counts=collections.Counter(roll(i).material for i in range(20000)); assert 'hollow_night' in G.PRIMARY and 'hollow_night' in R.APPROVED_MATERIALS and counts['hollow_night']>0 and not any(x in counts for x in R.RETIRED_MATERIALS)
assert not R.compatible('hollow_night','darkness') and not R.compatible('hollow_night','ink')
print('Approved material count:',len(R.APPROVED_MATERIALS),'Hollow Night sample:',counts['hollow_night'],'/ 20000',flush=True)
(out/'sapphire_spec.json').write_text(json.dumps(asdict(s),indent=2))
(out/'verification.json').write_text(json.dumps({'pool_size':len(R.APPROVED_MATERIALS),'rolls':20000,'counts':counts},indent=2))
