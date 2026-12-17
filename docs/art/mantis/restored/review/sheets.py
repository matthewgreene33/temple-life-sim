"""Board drawing: labelled rows of native sprites at an exact integer scale, nearest neighbour."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
BG=(48,57,61); PAGE=(31,38,41); INK=(242,240,223); DIM=(180,192,193)
def font(z,b=False):
    import PIL,os
    for p in ('/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf'%('-Bold' if b else ''),):
        if os.path.exists(p): return ImageFont.truetype(p,z)
    return ImageFont.load_default(z)
def crop(groups,pad=3):
    m=np.zeros((192,240),bool)
    for a in groups:
        if a is not None: m|=(a!=np.array(BG)).any(-1)
    y,x=np.nonzero(m); return max(0,y.min()-pad),min(192,y.max()+pad+1),max(0,x.min()-pad),min(240,x.max()+pad+1)
def sheet(path,title,sub,rows,cols,scale=3,columns=1,fit=True):
    """rows: [(label, note, [sprite or None, ...])]. Shared crop so scale, pose and pivot stay identical."""
    box=crop([a for _,_,r in rows for a in r]); boxes=[box]*len(rows)
    w=(box[3]-box[2])*scale; h=(box[1]-box[0])*scale; cw=w+8; rh=h+58; n=len(cols); pw=cw*n+20; nr=(len(rows)+columns-1)//columns
    im=Image.new('RGB',(pw*columns+10,84+nr*rh+8),PAGE); d=ImageDraw.Draw(im); d.text((14,10),title,font=font(24,True),fill=INK); d.text((14,44),sub,font=font(15),fill=DIM)
    for i,(lab,note,r) in enumerate(rows):
        x0=12+(i%columns)*pw; y0=78+(i//columns)*rh; d.text((x0,y0),lab,font=font(17,True),fill=INK)
        if note: d.text((x0+d.textlength(lab,font=font(17,True))+12,y0+3),note,font=font(13),fill=DIM)
        for j,a in enumerate(r):
            x=x0+j*cw; d.rounded_rectangle((x,y0+24,x+w+3,y0+rh-8),6,fill=BG); d.text((x+6,y0+27),cols[j],font=font(12),fill=DIM)
            if a is None: d.text((x+w//2-40,y0+24+h//2),'no original view',font=font(12),fill=DIM); continue
            im.paste(Image.fromarray(a[box[0]:box[1],box[2]:box[3]]).resize((w,h),Image.Resampling.NEAREST),(x+2,y0+44))
    im.save(path); return im.size
