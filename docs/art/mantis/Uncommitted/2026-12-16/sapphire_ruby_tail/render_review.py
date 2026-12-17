import sys,json
from pathlib import Path
from dataclasses import replace,asdict
from PIL import Image,ImageDraw,ImageFont
import numpy as np
out=Path(__file__).parent
sys.path.insert(0,str(out/'engine'))
from mantis import generator as G
s=G.Spec(**json.loads((out/'original_spec.json').read_text()))
s=replace(s,accessories=tuple(s.accessories),overlays=tuple(s.overlays),remove=tuple(s.remove))
s1=replace(s,accessory_materials={'Forked tail':'ruby'})
views=[('Front',0),('Left',-90),('Rear',180),('25° left',-25)]
frames=[]; checks=[]
for label,yaw in views:
    a=G.render(replace(s,yaw=yaw),keep_layers=True); b=G.render(replace(s1,yaw=yaw),keep_layers=True)
    assert np.array_equal(a.depth,b.depth) and np.array_equal(a.owner,b.owner) and np.array_equal(a.alpha,b.alpha)
    assert a.layers.keys()==b.layers.keys()
    for layer in a.layers:
        if layer!='Forked tail':
            assert all(np.array_equal(x,y) for aa,bb in zip(a.layers[layer],b.layers[layer]) for x,y in zip(aa,bb)),layer
    old=Image.open(out/f'original_{yaw}.png').convert('RGB'); assert np.array_equal(a.rgb,np.asarray(old))
    changed=np.any(a.rgb!=b.rgb,axis=-1); checks.append({'yaw':yaw,'changed_pixels':int(changed.sum())}); im=Image.fromarray(b.rgb); im.save(out/f'ruby_tail_{yaw}.png');frames.append(im); print(label,checks[-1],flush=True)
w,h=frames[0].size; scale=3; pad=12; cw=w*scale; ch=h*scale
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',20); sub=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',15)
sheet=Image.new('RGB',(2*cw+3*pad,2*ch+3*pad+80),(30,37,39));d=ImageDraw.Draw(sheet);d.text((pad,10),'Sapphire • Ruby Forked Tail',font=font,fill='#f3eddc');d.text((pad,40),'Sapphire scimitars / natural serrated spine / ruby tail',font=sub,fill='#c5d0cc')
for i,((label,yaw),im) in enumerate(zip(views,frames)):
    x=pad+(i%2)*(cw+pad);y=70+(i//2)*(ch+pad);sheet.paste(im.resize((cw,ch),Image.Resampling.NEAREST),(x,y));d.text((x+8,y+8),label,font=font,fill='#f3eddc')
sheet.save(out/'showcase.png'); (out/'spec.json').write_text(json.dumps(asdict(s1),indent=2));(out/'verification.json').write_text(json.dumps(checks,indent=2))
