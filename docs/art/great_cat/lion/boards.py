"""Compose the lion study plates from the native RGBA sprites."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import argparse

HERE = Path(__file__).resolve().parent
PAPER = '#293635'
GOLD = '#e0b67a'
MUTED = '#afc0b8'
INK = '#f2ebd9'
RULE = '#52645f'
NN = Image.Resampling.NEAREST


def typeface(size,serif=False):
    candidates = ('georgia.ttf','DejaVuSerif.ttf') if serif else ('segoeui.ttf','DejaVuSans.ttf')
    for path in candidates:
        try:
            return ImageFont.truetype(path,size)
        except OSError:
            pass
    return ImageFont.load_default(size)


class Sheet:
    def __init__(self, folder, w, h, title, note):
        self.source = folder
        self.page = Image.new('RGB',(w,h),PAPER)
        self.draw = ImageDraw.Draw(self.page)
        self.w = w
        self.type(38,26,title,34,INK,'lt',True)
        self.type(w-38,35,note,16,GOLD,'rt')
        self.rule(83)

    def rule(self,y):
        self.draw.line((38,y,self.w-38,y),fill=RULE,width=1)

    def type(self,x,y,msg,size=16,col=MUTED,anchor='mt',title=False):
        self.draw.text((x,y),msg,font=typeface(size,title),fill=col,anchor=anchor)

    def place(self,name,x,bottom,k,mask=None,mode='bottom'):
        sprite = Image.open(self.source/(name+'.png')).convert('RGBA')
        if mask:
            tone = Image.new('RGBA',sprite.size,mask)
            tone.putalpha(sprite.getchannel('A'))
            sprite = tone
        sprite = sprite.resize(tuple(round(s*k) for s in sprite.size),NN)
        sprite = sprite.crop(sprite.getbbox())
        y = bottom - (sprite.height if mode=='bottom' else sprite.height//2)
        box = (x-sprite.width//2,y)
        assert min(box)>0 and box[0]+sprite.width<self.w and y+sprite.height<self.page.height
        self.page.paste(sprite,box,sprite)

    def save(self,path):
        self.page.save(path)


def plates(src,dest):
    dest.mkdir(exist_ok=True,parents=True)
    a=Sheet(src,1136,982,'Lion   /   Body study','11     •     ANATOMY REVIEW     /     6×')
    a.place('walk',430,466,6)
    a.place('head_on',953,466,6)
    a.type(430,492,'Stride',18)
    a.type(953,492,'Front',18)
    a.rule(536)
    a.place('low_quarter',430,933,6)
    a.place('back_level',953,933,6)
    a.type(430,950,'Three-quarter',18)
    a.type(953,950,'Rear',18)
    a.save(dest/'Lion.png')

    b=Sheet(src,1216,980,'Lion   /   Game camera','24° ELEVATION     /     4× AND NATIVE')
    for x,name in [(309,'left'),(907,'right')]:
        b.place(name,x,357,4)
        b.type(x,376,name.capitalize(),18)
    b.rule(420)
    for x,name,label in [(149,'front','Front'),(615,'quarter','Three-quarter'),(1067,'rear','Rear')]:
        b.place(name,x,610,4,mode='middle')
        b.type(x,785,label,18)
    b.rule(814)
    b.type(39,854,'Native  1×',18,GOLD,'lt')
    for x,v in zip((238,435,654,865,1050),('left','right','front','quarter','rear')):
        b.place(v,x,888,1,mode='middle')
    b.save(dest/'Facings.png')

    c=Sheet(src,1100,736,'Lion   /   Shape and scale','LEVEL PROFILE     /     7×')
    c.place('profile',550,496,7,INK)
    c.rule(531)
    for place,factor,label in [(140,1,'Native  1×'),(364,1.35,'Huge  1.35×'),
                               (594,1.8,'Colossal  1.8×'),(889,2.4,'Giant  2.4×')]:
        c.place('profile',place,686,factor,INK)
        c.type(place,704,label,15)
    c.save(dest/'Silhouette.png')

    d=Sheet(src,1116,922,'Lion   /   Size preview','24° ELEVATION     /     NEAREST PIXEL')
    for x,label in [(245,'Left'),(525,'Quarter'),(761,'Front'),(970,'Rear')]:
        d.type(x,111,label,17)
    for row,(factor,name,y) in enumerate([(1,'Native',203),(1.35,'Huge',348),
                                         (1.8,'Colossal',539),(2.4,'Giant',776)]):
        d.type(35,y-22,name,18,GOLD,'lt')
        d.type(35,y+6,str(factor)+'×',15,MUTED,'lt')
        for x,v in zip((245,525,761,970),('left','quarter','front','rear')):
            d.place(v,x,y,factor,mode='middle')
        if row<3:
            d.rule([267,435,645][row])
    d.save(dest/'Sizes.png')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--src',type=Path,default=HERE/'11_ear_rim')
    p.add_argument('--out',type=Path,default=HERE/'review')
    args=p.parse_args()
    plates(args.src,args.out)
