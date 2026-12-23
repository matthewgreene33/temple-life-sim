from PIL import Image,ImageDraw,ImageFont
import numpy as np, pathlib, json, base64, zlib
HERE=pathlib.Path('.');OUT=HERE/'../../../outputs'
cache={}
for kind in ('walk','idle'):
 for view in ('down','side','up'):
    ims=[Image.open(f'renders/loc2_{kind}_{view}_{i:02}.png').convert('RGBA') for i in range(24)]
    bounds=[im.getbbox() for im in ims]
    # Shared canvas for each motion/view; never independently center frames.
    bbox=(min(b[0] for b in bounds)-1,min(b[1] for b in bounds)-1,max(b[2] for b in bounds)+1,max(b[3] for b in bounds)+1)
    cache[kind,view]=[im.crop(bbox) for im in ims]
# Same palette across all frames. Exact RGB preserved if <=256 unique.
bg=(32,33,45)
def comp(im):
 b=Image.new('RGB',im.size,bg);b.paste(im,(0,0),im);return b
def save_gif(frames,name,ms):
 arr=np.concatenate([np.asarray(f).reshape(-1,3) for f in frames])
 colors=np.unique(arr,axis=0)
 assert len(colors)<=256
 pal=Image.new('P',(1,1));pal.putpalette(np.pad(colors.astype('uint8').ravel(),(0,768-colors.size)))
 out=[]
 lookup={tuple(c):i for i,c in enumerate(colors)}
 for f in frames:
  rgb=np.asarray(f,dtype=np.int32);packed=(rgb[:,:,0]<<16)|(rgb[:,:,1]<<8)|rgb[:,:,2]
  cc=colors.astype(np.int32);keys=(cc[:,0]<<16)|(cc[:,1]<<8)|cc[:,2]
  ix=np.searchsorted(keys,packed).astype(np.uint8)
  im=Image.fromarray(ix,'P');im.putpalette(pal.getpalette());out.append(im)
 out[0].save(OUT/name,save_all=True,append_images=out[1:],duration=ms,loop=0,disposal=2,optimize=False)
 for i,im in enumerate(out):assert np.array_equal(np.asarray(im.convert('RGB')),np.asarray(frames[i]))
 print(name, len(colors), (OUT/name).stat().st_size)
for kind in ('walk','idle'):
 frames=[]
 for i in range(24):
  b=Image.new('RGB',(420,182),bg)
  d=ImageDraw.Draw(b);d.text((4,4),'DOWN',fill='white');d.text((118,4),'SIDE',fill='white');d.text((346,4),'UP',fill='white')
  for view,x in [('down',50),('side',210),('up',370)]:
    im=cache[kind,view][i];b.paste(im,(x-im.width//2,176-im.height),im)
  frames.append(b)
 save_gif(frames,f'Great_Cat_{kind.title()}_{"8FPS" if kind=="walk" else "V2"}_Native.gif',[120,130]*12 if kind=='walk' else [70,80]*12)
 save_gif([f.resize((840,364),0) for f in frames],f'Great_Cat_{kind.title()}_{"8FPS" if kind=="walk" else "V2"}_2x.gif',[120,130]*12 if kind=='walk' else [70,80]*12)

