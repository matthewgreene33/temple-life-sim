from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import base64, xml.etree.ElementTree as E
HERE=Path(__file__).parent;R=HERE/'renders';BG=(73,75,72);O=HERE/'previews';O.mkdir(exist_ok=True)
disc=Image.open(HERE/'Disciple_Battle_Ally_Native.png').convert('RGBA');disc=disc.crop(disc.getbbox());disc=disc.resize((disc.width*2,disc.height*2),Image.Resampling.NEAREST)
species=['lion','tiger','cheetah'];mats=[('','Natural'),('_ruby','Ruby'),('_silver','Silver')]
def preview(s,v,m,n,enc=False):
 img=Image.open(R/f'{s}_{v}{m}.png').convert('RGBA')
 bb=img.getbbox();bb=(bb[0]-4,bb[1]-4,bb[2]+4,bb[3]+4);img=img.crop(bb);img=img.resize((img.width*n,img.height*n),Image.Resampling.NEAREST)
 if enc:
  out=Image.new('RGB',(img.width+95,img.height+30),BG);out.paste(img,(88,5),img);out.paste(disc,(40,out.height-15-disc.height),disc)
 else:
  out=Image.new('RGB',img.size,BG);out.paste(img,(0,0),img)
 path=O/f'{s}_{v}{m}_{n}x.png';out.save(path);return path, out.width
def sub(parent,tag,attrib={},txt=None):
 x=E.SubElement(parent,tag,attrib);x.text=txt;return x
def img(parent,path,width,alt,native=False):
 b=base64.b64encode(path.read_bytes()).decode()
 assert base64.b64decode(b)==path.read_bytes()
 E.SubElement(parent,'img',{'alt':alt,'src':'data:image/png;base64,'+b,'style':f'display:block;width:{"100%" if not native else str(width)+"px"};max-width:{width}px;max-width:min(100%,{width}px);height:auto;image-rendering:pixelated'})
root=E.Element('div',{'id':'great-cat-material-review','style':'display:grid;gap:calc(var(--font-size-base) * 1)'})
tabs=sub(root,'div',{'class':'nav nav-pills','role':'tablist','aria-label':'View'})
views=[('battle','Battle — 3×','battle',3),('side','Side — 3×','side',3),('native','Native — 1×','battle',1)]
for i,(key,title,v,n) in enumerate(views):
 sub(tabs,'button',{'type':'button','id':f'catmat-tab-{key}','class':'nav-link'+(' active' if i==0 else ''),'role':'tab','aria-selected':'true' if i==0 else 'false','aria-controls':f'catmat-panel-{key}'},title)
for i,(key,title,v,n) in enumerate(views):
 at={'id':f'catmat-panel-{key}','role':'tabpanel','aria-labelledby':f'catmat-tab-{key}','style':'margin-top:0'}
 if i:at['hidden']='hidden'
 panel=sub(root,'div',at)
 for s in species:
  sec=sub(panel,'section',{'style':'margin-bottom:calc(var(--font-size-base) * 1)'})
  sub(sec,'h3',txt=s.title())
  grid=sub(sec,'div',{'style':f'display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,{180 if n==3 else 120}px),1fr));gap:calc(var(--font-size-base) * .5)'})
  for m,lab in mats:
   group=sub(grid,'div')
   sub(group,'div',{'class':'text-small'},lab)
   path,width=preview(s,v,m,n,key=='battle')
   img(group,path,width,f'{s.title()}, {lab} finish, {key} view',n==1)
sec=sub(root,'section')
sub(sec,'h3',txt='Cheetah — markings on / off')
grid=sub(sec,'div',{'style':'display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,180px),1fr));gap:calc(var(--font-size-base) * .5)'})
for m,title in [('_ruby','Ruby with spots and tear marks'),('_ruby_plain','Ruby with markings disabled')]:
 group=sub(grid,'div');sub(group,'div',{'class':'text-small'},title)
 path,width=preview('cheetah','battle',m,3,False);img(group,path,width,title)
# Use HTML serialisation for standards-compatible non-self-closing elements.
html=E.tostring(root,encoding='unicode',method='html')
p=Path('/workspace/great-cat-material-review.html');p.write_text(html)
assert p.stat().st_size<1000000
print('Preview verified:',p.stat().st_size)
# Export fixed 2x side comparison as a portable image for review zip.
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16)
rows=[]
for s in species:
 panels=[]
 for m,lab in mats:
  path,_=preview(s,'side',m,2)
  im=Image.open(path).convert('RGB');panel=Image.new('RGB',(im.width+8,im.height+24),BG);panel.paste(im,(4,22));ImageDraw.Draw(panel).text((4,1),s.title()+' — '+lab,font=font,fill='white');panels.append(panel)
 row=Image.new('RGB',(sum(x.width for x in panels),max(x.height for x in panels)),BG)
 x=0
 for panel in panels:row.paste(panel,(x,0));x+=panel.width
 rows.append(row)
out=Image.new('RGB',(max(r.width for r in rows),sum(r.height for r in rows)),BG);y=0
for row in rows:out.paste(row,(0,y));y+=row.height
out.save(HERE/'Great_Cat_Materials_Side_Comparison_2x.png')
