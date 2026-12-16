"""Compose review boards from untouched 004 raymarch outputs; no sprite painting.
Run from any directory: python build_review.py
"""
from pathlib import Path
import json
import hashlib
from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parent
SRC=ROOT/'experiments/004_compact_neck/renders'
OUT=ROOT/'review'
OUT.mkdir(exist_ok=True)
KEYS=['A_balanced','B_agile','C_powerful']
NAMES=['A / Balanced','B / Agile','C / Powerful']
DESCRIPTIONS=['Moderate chest, waist and limb mass','Longer waist, lighter limbs, longer tail','Deep chest, broad skull and heavy paws']
VIEWS=['front','rear','left','right','three_quarter']
BG='#202729'; PANEL='#303b3e'; INK='#eee8d6'; MUTED='#afbfba'; GOLD='#cfb079'
def font(size):
    for p in ('C:/Windows/Fonts/segoeui.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
        if Path(p).exists(): return ImageFont.truetype(p,size)
    return ImageFont.load_default()
def text(d,xy,s,size=18,color=INK): d.text(xy,s,font=font(size),fill=color)
def stamp(board,im,xy,scale=1,crop=False):
    if crop: im=im.crop((0,18,128,110))
    if scale!=1: im=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.NEAREST)
    board.paste(im,xy,im)
def sprite(k,v): return Image.open(SRC/k/(v+'.png')).convert('RGBA')

for key,name,desc in zip(KEYS,NAMES,DESCRIPTIONS):
    b=Image.new('RGB',(1208,1004),BG); d=ImageDraw.Draw(b)
    text(d,(24,17),'GREAT CAT  /  '+name,30)
    text(d,(24,60),desc,18,MUTED)
    text(d,(24,90),'ANATOMY REVIEW 004  ·  Not yet approved  ·  Same coat, lighting and camera scale',16,GOLD)
    for i,v in enumerate(VIEWS):
        col=i%3; row=i//3; x=16+col*400; y=132+row*328
        d.rounded_rectangle((x,y,x+384,y+312),radius=8,fill=PANEL)
        text(d,(x+12,y+10),v.replace('_',' ').title()+'  /  3×',18)
        stamp(b,sprite(key,v),(x,y+36),3,True)
    x,y=816,460
    text(d,(x+18,y+25),'FORM STUDY',22,GOLD)
    for j,line in enumerate(['128 × 128 native sprite cells','Independent 3D raymarch per view','18° camera pitch / 38° review yaw','Five stepped coat shades','No markings, mane or effects','No gameplay integration']):
        text(d,(x+18,y+76+j*30),line,17,MUTED)
    text(d,(24,805),'NATIVE 1×  /  source pixels before the game’s size multiplier',17,GOLD)
    for i,v in enumerate(VIEWS):
        x=55+i*235
        stamp(b,sprite(key,v),(x,839))
        text(d,(x,972),v.replace('_',' ').title(),14,MUTED)
    b.save(OUT/(key+'_board.png'))

b=Image.new('RGB',(1208,760),BG);d=ImageDraw.Draw(b)
text(d,(24,17),'GREAT CAT / THREE FOUNDATIONS',30)
text(d,(24,61),'Anatomy review 004  ·  Equal scale and surface treatment  ·  Awaiting art direction',17,MUTED)
for i,(key,name,desc) in enumerate(zip(KEYS,NAMES,DESCRIPTIONS)):
    x=16+i*400
    d.rounded_rectangle((x,105,x+384,737),radius=8,fill=PANEL)
    text(d,(x+16,119),name,25)
    stamp(b,sprite(key,'three_quarter'),(x,161),3,True)
    stamp(b,sprite(key,'left'),(x,399),3,True)
    text(d,(x+16,696),'38° review + side  /  3× pixels',16,MUTED)
b.save(OUT/'comparison.png')

b=Image.new('RGB',(1208,1020),BG);d=ImageDraw.Draw(b)
text(d,(24,17),'GREAT CAT / GAME-SCALE PREVIEWS',30)
text(d,(24,60),'Existing beast size factors, nearest-neighbor display at default 1× viewport zoom',17,MUTED)
text(d,(24,88),'Art-only sizing preview; these sprites have not been installed in the game.',16,GOLD)
for col,name in enumerate(NAMES): text(d,(165+col*355,134),name,23)
for row,(label,scale) in enumerate([('Huge',1.35),('Colossal',1.8),('Giant',2.4)]):
    y=180+row*275
    text(d,(24,y+40),label,20,GOLD); text(d,(24,y+68),str(scale)+'×',17,MUTED)
    for col,key in enumerate(KEYS):
        im=sprite(key,'three_quarter')
        stamp(b,im,(145+col*355,y-30),scale)
b.save(OUT/'game_scale.png')

# A directly inspectable single-row strip for native-scale comparison.
b=Image.new('RGBA',(128*5,128*3))
for row,key in enumerate(KEYS):
    for col,v in enumerate(VIEWS): b.paste(sprite(key,v),(col*128,row*128))
b.save(OUT/'native_contact_sheet.png')
manifest={'status':'UNAPPROVED','experiment':'004_compact_neck','source':'../experiments/004_compact_neck',
          'layout_source':'../build_review.py','facings':VIEWS,'candidates':KEYS,
          'native_cell':[128,128],'camera':{'pitch':18,'scale':1.15,'pivot':[64,91],'ss':2},
          'game_size_factors':{'huge':1.35,'colossal':1.8,'giant':2.4},
          'note':'Size factors from scripts/beast_data.gd; no runtime integration or screenshot claim.',
          'sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(ROOT.rglob('*')) if p.is_file() and p.suffix in ('.py','.json','.png','.npz') and '__pycache__' not in str(p) and 'review' not in p.parts[len(ROOT.parts):len(ROOT.parts)+1]}}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
