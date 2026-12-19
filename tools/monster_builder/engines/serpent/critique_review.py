from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import math
ROOT=Path(__file__).resolve().parent;RAW=ROOT/'catalog_review/raw';NEW=ROOT/'critique_raw';OUT=ROOT.parent/'critique';OUT.mkdir(exist_ok=True)
BG='#30383e';FG='#ebeadf';SUB='#c1cac9'
def f(n,b=False):return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if b else '')+'.ttf',n)
def get(p):return Image.open(p).convert('RGBA')
def group_bounds(paths,margin=5):
 bs=[get(p).getbbox() for p in paths];return (min(a[0] for a in bs)-margin,min(a[1] for a in bs)-margin,max(a[2] for a in bs)+margin,max(a[3] for a in bs)+margin)
def render_into(im,p,box,pos,scale):
 a=get(p).crop(box);a=a.resize((a.width*scale,a.height*scale),Image.Resampling.NEAREST) if scale!=1 else a
 im.paste(a,pos,a)
def grid(title,pairs,name,z=2):
 # Constant per-view crop across rows; fixed nearest-neighbor scale.
 paths=[(RAW/(id+'_battle.png'),RAW/(id+'_left.png')) for title,id in pairs]
 boxes=[group_bounds([ps[i] for ps in paths]) for i in (0,1)]
 widths=[(b[2]-b[0])*z for b in boxes];heights=[(b[3]-b[1])*z for b in boxes]
 width=sum(widths)+38;h=max(heights)+50
 im=Image.new('RGB',(width,74+h*len(paths)),BG);d=ImageDraw.Draw(im)
 d.text((12,8),title,font=f(22,True),fill=FG)
 d.text((12,39),'BATTLE -25°',font=f(16,True),fill=SUB);d.text((widths[0]+26,39),'SIDE -90°',font=f(16,True),fill=SUB)
 for i,((label,id),ps) in enumerate(zip(pairs,paths)):
  y=74+i*h;d.text((12,y),label,font=f(17,True),fill=FG)
  for j,p in enumerate(ps):render_into(im,p,boxes[j],(12 if j==0 else widths[0]+26,y+27),z)
 im.save(OUT/name)
def tile_draw(title,tiles,name,z,cols=2):
 boxes=[group_bounds([p]) for _,p in tiles];w=max((b[2]-b[0])*z for b in boxes)+24;h=max((b[3]-b[1])*z for b in boxes)+46
 im=Image.new('RGB',(w*cols,45+math.ceil(len(tiles)/cols)*h),BG);d=ImageDraw.Draw(im);d.text((12,9),title,font=f(22,True),fill=FG)
 for i,((label,p),b) in enumerate(zip(tiles,boxes)):
  x=i%cols*w;y=45+i//cols*h;d.text((x+12,y+4),label,font=f(17,True),fill=FG)
  render_into(im,p,b,(x+(w-(b[2]-b[0])*z)//2,y+29),z)
 im.save(OUT/name)
def native(title,pairs,name):
 tile_draw(title,[(label,RAW/(id+'_battle.png')) for label,id in pairs],name,1,3)
cobra=[('Battle -25°',RAW/'heads_02_battle.png'),('Side -90°',RAW/'heads_02_left.png'),('Front 0°',NEW/'idle_down_00.png'),('Stone + Frost (battle)',RAW/'mixtures_01_battle.png')]
tile_draw('COBRA  /  CURRENT HOOD, 3×',cobra,'Cobra_Hood_Review.png',3,2)
tile_draw('COBRA IN MOTION  /  1× NATIVE', [('Battle -25°',NEW/'move_battle_05.png'),('Side -90°',NEW/'move_left_05.png')],'Cobra_Moving_Review.png',1,1)
rough=[('Mist — isolated smoke puffs','materials_16'),('Thunder — weak lightning','materials_17'),('Ink + Thousand Eye — unclear eyes','mixtures_04'),('Golden + Jade — noisy highlights','mixtures_02')]
proud=[('Stone + Burning','mixtures_00'),('Bone + Plague','mixtures_03'),('Natural + Natural Red','mixtures_06'),('Stone','materials_13')]
grid('NEEDS MORE WORK  /  2×',rough,'Serpent_Rough_Selections.png')
grid('STRONGEST RESULTS  /  2×',proud,'Serpent_Strong_Selections.png')
native('NATIVE SCALE  /  1×', [('Cobra','heads_02'),('Mist','materials_16'),('Thunder','materials_17'),('Ink + Eye','mixtures_04'),('Gold + Jade','mixtures_02'),('Stone + Fire','mixtures_00'),('Bone + Plague','mixtures_03'),('Natural + Red','mixtures_06'),('Stone','materials_13')],'Serpent_Critique_Native.png')
