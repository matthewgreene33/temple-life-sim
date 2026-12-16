"""Render construction stages with the original saved engine/pose for each specimen.
Isolated components are composited from the renderer's independently raymarched layer buffers.
No reference-image pixels used to generate any creature.
"""
import os, sys, json, math
from pathlib import Path
from dataclasses import replace, asdict
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from threadpoolctl import threadpool_limits
os.environ['OPENBLAS_NUM_THREADS']='1';os.environ['OMP_NUM_THREADS']='1'
ROOT=Path('/mnt/data'); D=Path(__file__).resolve().parent
kind=sys.argv[1]
if kind=='orchid':
    sys.path.insert(0,str(ROOT/'orchid_full_display'))
    import groom_shadow as test
    G=test.G; F=test.F
    target=replace(test.base.SPEC,yaw=-25,anim=test.groom.ANIM,frame=0)
    F.Both.shadows=test.shadows
    orig_eye=G.eye_tile
    def eye(c,p,s):return test.base.spiral_tile(c,p,s,0,True) if s=='spiral' else orig_eye(c,p,s)
    title='Orchid / Darkness'; sub='Leaf · Conehead · Stag · Fork · Saw · Orchid Spiral'; src=ROOT/'orchid_groom_shadow_5fps/frame_00.png'
else:
    sys.path.insert(0,str(ROOT/'mantis_accessory_dev/mantis_restored'));sys.path.insert(0,str(ROOT))
    from mantis import generator as G
    if kind=='ink':
        import mantis_grooming_preview as groom
        target=G.Spec(**json.loads((ROOT/'new_mantis_groom_4fps/roll.json').read_text())['spec']); target=replace(target,frame=0,yaw=-25)
        title='Living Ink / Thousand-Eyed';sub='Arched · Domed · Hooked · Classic antennae · Thorn · Opal';src=ROOT/'new_mantis_groom_4fps/00.png'
    else:
        target=G.Spec(body='classic',head='crowned',jaw='classic',antenna='feather',scythe='classic',eyes='jade',material='living_wood',accessories=('Spread wings',),inherit_accessory_materials=True,yaw=-25,anim='idle',frame=0)
        title='Living Wood';sub='Classic body · Crowned · Feather · Jade · Spread wings';src=None
# Start from the standard neutral creature, with all optional materials/effects/accessories disabled.
base=G.Spec(yaw=target.yaw,anim=target.anim,frame=target.frame,effects=(),volume=(0.,0.))
stages=[]
def add(label,note,component,spec):
    stages.append((label,note,component,spec));return spec
s=add('Base Mantis','Classic anatomy / neutral chitin','base',base)
for key,label,component in [('body','Body form','body'),('head','Head shape','head'),('jaw','Mandibles','mandibles'),('antenna','Antennae','antennae'),('scythe','Scythe shape','arms')]:
    value=getattr(target,key)
    if value!=getattr(s,key):s=add(label,value.replace('_',' ').title(),component,replace(s,**{key:value}))
# Eye styling first, with the standard spiral palette if Orchid; recolor with the primary hide in next stage.
if s.eyes!=target.eyes:s=add('Eye style',target.eyes.replace('_',' ').title(),'eyes',replace(s,eyes=target.eyes))
s=add('Primary material',target.material.replace('_',' ').title(),'material',replace(s,material=target.material,arm_material=target.arm_material,jaw_material=target.jaw_material,blade=target.blade,hilt=target.hilt))
# Add innate geometry separately, so the role of the living material remains visible.
if G.INNATE.get(target.material):
    s=add('Living material effect',{'living_ink':'Attached ink drips and pools','living_wood':'Living leaf growth'}.get(target.material,'Innate geometry'),'innate',replace(s,effects=None,volume=None))
for overlay in target.overlays:
    s=add('Secondary effect',overlay.replace('_',' ').title()+(' (retired)' if overlay=='thousand_eyed' else ''),'overlay',replace(s,overlays=tuple(s.overlays)+(overlay,),effects=None,volume=None))
if target.pattern:s=add('Surface pattern',target.pattern.title(),'material',replace(s,pattern=target.pattern))
for a in target.accessories:
    opts={'accessories':tuple(s.accessories)+(a,),'accessory_material':target.accessory_material}
    if hasattr(target,'inherit_accessory_materials'):opts['inherit_accessory_materials']=target.inherit_accessory_materials
    s=add('Accessory',a+(' / inherited hide' if target.accessory_material or getattr(target,'inherit_accessory_materials',False) else ''),a,replace(s,**opts))
# End stage must exactly use saved specification, including all default renderer switches.
stages[-1]=(*stages[-1][:3],target)

def composite(f,names):
    rgb=np.tile(G.BG,(G.H,G.W,1));depth=np.full((G.H,G.W),np.inf)
    for n in names:
        for y,x,col,z,w in f.layers.get(n,[]):
            m=z<depth[y,x]; yy,xx=y[m],x[m];rgb[yy,xx]=col[m];depth[yy,xx]=z[m]
    return rgb

def render(i):
    label,note,component,s=stages[i]
    with threadpool_limits(limits=1):
        if kind=='orchid':
            # Only the existing spiral style is affected; use its old palette until Orchid is applied.
            G.eye_tile=lambda c,p,sty:test.base.spiral_tile(c,p,sty,0,s.material=='orchid')
        f=G.render(s,keep_layers=True)
        names=list(f.layers)
        if component=='base':piece=None
        elif component=='arms':piece=composite(f,[n for n in names if n.startswith('arm_')])
        elif component=='material':piece=composite(f,['body','eyes'] if kind=='orchid' else ['body'])
        elif component=='innate':piece=composite(f,[n for n in names if n not in f.names])
        elif component=='overlay' and kind=='ink':piece=composite(f,['eye_sockets','extra_eyes'])
        elif component=='overlay':piece=None # Volumetric darkness has no solid layer. Show changed pixels below.
        else:piece=composite(f,[component])
        print(kind,i,label,note,flush=True)
        return f.rgb,piece

FONT='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';BOLD='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def font(n,b=False):return ImageFont.truetype(BOLD if b else FONT,n)
BG=tuple(G.BG); PAPER=(25,32,35);TEXT=(246,242,227);MUTED=(166,187,180); ACC=(220,193,139)

def crop_mask(a):
    y,x=np.where(np.any(a!=G.BG,axis=-1));return (x.min(),y.min(),x.max()+1,y.max()+1) if len(x) else None

def assemble(results):
    dest=D/kind;dest.mkdir(exist_ok=True)
    imgs=[a for a,b in results]; masks=np.any(np.any(np.array(imgs)!=G.BG,axis=-1),axis=0); y,x=np.where(masks);box=(max(0,x.min()-4),max(0,y.min()-4),min(G.W,x.max()+5),min(G.H,y.max()+5))
    # Render at 3x nearest-neighbour; retain common crop & pivot for all cumulative sprites.
    scale=3; sw=(box[2]-box[0])*scale; sh=(box[3]-box[1])*scale; iw=160
    cw=iw+sw+66;ch=sh+94;gap=12;cols=2;rows=math.ceil(len(stages)/cols);w=cols*cw+3*gap;h=114+rows*(ch+gap)+40
    board=Image.new('RGB',(w,h),PAPER);d=ImageDraw.Draw(board)
    d.text((gap,12),'BUILD A MANTIS',font=font(30,True),fill=ACC);d.text((gap,48),title,font=font(27,True),fill=TEXT);d.text((gap,82),sub,font=font(15),fill=MUTED)
    cards=[]
    for i,((label,note,component,s),(rgb,piece)) in enumerate(zip(stages,results)):
        if component=='overlay' and kind=='orchid':
            # The affected pixels from the real volumetric render, not a fake isolated shadow layer.
            prev=imgs[i-1];piece=np.tile(G.BG,(G.H,G.W,1)); m=np.max(np.abs(rgb.astype(int)-prev.astype(int)),axis=2)>2;piece[m]=rgb[m]
        Image.fromarray(rgb).save(dest/f'{i:02d}_result.png')
        if piece is not None:Image.fromarray(piece).save(dest/f'{i:02d}_ingredient.png')
        card=Image.new('RGB',(cw,ch),(38,47,50));c=ImageDraw.Draw(card)
        c.text((14,10),f'{i+1:02d}  {label}',font=font(21,True),fill=TEXT)
        c.text((14,38),note,font=font(15),fill=MUTED)
        c.rounded_rectangle((12,64,iw+12,ch-14),radius=6,fill=BG)
        c.rounded_rectangle((iw+44,64,cw-12,ch-14),radius=6,fill=BG)
        c.text((22,72),'START' if i==0 else ('SHADOW CHANGES' if component=='overlay' and kind=='orchid' else 'PART / MATERIAL'),font=font(11,True),fill=MUTED)
        c.text((iw+54,72),'ASSEMBLED' if i<len(stages)-1 else 'COMPLETED',font=font(12,True),fill=ACC)
        if piece is None:piece=rgb
        pb=crop_mask(piece)
        if pb:
            tile=Image.fromarray(piece).crop(pb); z=min(5,(iw-16)//tile.width,(sh-14)//tile.height);z=max(z,1)
            if tile.width>iw-16 or tile.height>sh-14:tile.thumbnail((iw-16,sh-14),Image.Resampling.NEAREST)
            else:tile=tile.resize((tile.width*z,tile.height*z),Image.Resampling.NEAREST)
            card.paste(tile,(12+(iw-tile.width)//2,94+(sh-20-tile.height)//2))
        c.text((iw+19,64+sh//2),'›',font=font(31,True),fill=ACC)
        tile=Image.fromarray(rgb).crop(box).resize((sw,sh),Image.Resampling.NEAREST);card.paste(tile,(iw+45,86))
        cx=gap+(i%cols)*(cw+gap);cy=114+(i//cols)*(ch+gap);board.paste(card,(cx,cy));cards.append(card)
    d.text((gap,h-28),'Independent SDF renders • same camera, pose and scale • historical effects preserved',font=font(14),fill=MUTED)
    board.save(D/f'{kind}_build_sheet.png')
    cards[0].save(D/f'{kind}_build.gif',save_all=True,append_images=cards[1:],duration=[1400]*(len(cards)-1)+[2800],loop=0,disposal=2,optimize=False)
    (dest/'specs.json').write_text(json.dumps([dict(label=l,note=n,component=c,spec=asdict(s)) for l,n,c,s in stages],indent=2))
    if src is not None:
        a=np.array(Image.open(src).convert('RGB')); print('FINAL EXACT',kind,np.array_equal(a,imgs[-1]),'different pixels',np.any(a!=imgs[-1],axis=-1).sum(),flush=True)
    else:
        ref=Image.open(ROOT/'download.gif').convert('RGB');a=imgs[-1];print('WOOD native bbox',crop_mask(a),'gif size',ref.size,flush=True)
        # GIF was integer-upscaled, find original crop offset; compare foreground relative to its bbox.
        rr=np.array(ref); rb=crop_mask(rr); aa=Image.fromarray(a).crop(crop_mask(a)); bb=ref.crop(rb); print('WOOD foreground sizes',aa.size,bb.size,flush=True)
        if bb.width%aa.width==0 and bb.height%aa.height==0 and bb.width//aa.width==bb.height//aa.height:
            bb=bb.resize(aa.size,Image.Resampling.NEAREST);print('WOOD FINAL pixel match',np.array_equal(np.array(aa),np.array(bb)),flush=True)
    print('SAVED',kind,board.size,len(stages),flush=True)

if __name__=='__main__':
    with ProcessPoolExecutor(max_workers=3) as pool: results=list(pool.map(render,range(len(stages))))
    assemble(results)
