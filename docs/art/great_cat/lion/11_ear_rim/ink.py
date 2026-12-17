"""Resolve supersamples to one indexed pixel each. All colour comes from surface data."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageColor
from sdf3d import LIGHT,normal_to_rgb,index_to_grey

PALETTE = ['000000','2d2022','513032','704034','935438','b67146','d48c52',
           'e7aa68','f6ca89','ffdca0','90634e','b88b68','dcb385','f5d8a8','fff1cf','25191c']


def resolve(data):
    hit = data['hit']
    p = data['pos']
    x,y,z = p.T
    u = abs(x)
    face_y = y-2.5
    n,nc = data['normal'],data['nc']
    names = dict(zip(data['labels'],range(len(data['labels']))))
    def ispart(*labels):
        return np.isin(data['id'],[names[i] for i in labels])
    # Upper planes catch the sky, but leave headroom for a narrower sun band.
    lit = data['lit']
    L = .435 + .305*(nc@LIGHT) + .21*n[:,1] - .245*(1-lit) - .30*data['ao']
    L += .025*nc[:,2]
    L -= .085*np.clip(1-y/5,0,1)
    L -= .105*((z<-8)&(y<20))*(1-nc[:,2]*.45)
    # Soften the nearest edge of the far pair under the weight of the body.
    lateral = -x*np.sin(np.radians(float(data['yaw'])))
    L -= .188*np.clip((-lateral-1)/4,0,1)*np.clip((30-y)/12,0,1)
    # Roll-off across the shoulder blade and tension behind the elbow.
    back = (z - (15+3*(x<0)+.48*(y-32)))
    outer = np.clip((u-8)*.45,0,1)
    L -= .098*outer*np.exp(-((back+5.5)/1.85)**2 - ((y-31)/8.)**2)
    L += .068*outer*np.exp(-((back+2.4)/2.65)**2 - ((y-32)/9.)**2)
    L -= .073*np.exp(-((z+9)/4.5)**2-((y-27)/5)**2)
    L -= .105*np.clip((u-8)*.45,0,1)*np.exp(-((z+22+.39*(y-30))/2.55)**2 - ((y-27)/8.5)**2)
    # Warmer muzzle, dark-backed ears, slight reflected light at the toes.
    L += .075*ispart('toe') - .08*(ispart('toe') & (y<1.6))
    L -= .085*ispart('jowl')
    L -= .09*ispart('toe')*(np.abs(n[:,0])>.54)
    L -= .06*np.exp(-((z-33)/2.2)**2)*np.clip((u-5)/3,0,1)*np.clip((y-29)/8,0,1)
    L += .055*ispart('scapula') + .035*ispart('haunch')
    L += .095*ispart('cheek')*np.clip(n[:,1]+.5,0,1)
    L += .088*np.clip(nc[:,1]+.2,0,1)*np.clip((.44-nc[:,2])*4,0,1)
    L -= .27*(ispart('ear') & ((n[:,2]<-.12)|(face_y>49.65)))
    L -= .11*ispart('orbit')
    L -= .05*ispart('ear cup')
    L -= .09*ispart('tail')
    L -= .4*ispart('brush')
    L -= .25*ispart('ear')*(n[:,2]<-.2)
    # Warm white lower planes track the throat and inside of the flank.
    cream = (ispart('trunk') & (n[:,1]<-.30) & (y<29) & (z>-18))
    cream |= ispart('jaw') | (ispart('muzzle') & (face_y<35.8))
    cream |= (ispart('cheek','jowl') & (face_y<33.7) & (z>43))
    cream |= ((u<6.5)&(z>26)&(z<46)&(face_y<30)&(n[:,1]<.16))
    # Nose leather and lip between jaw and whisker pads.
    leather = ispart('nose') | ((z>54)&(u<.55)&(face_y>31.0)&(face_y<35.5))
    # Philtrum joins the valley between the two whisker pads. The lip
    # descends to either side and turns up slightly at the corners.
    line = 30.52 + .99*np.exp(-(u/1.95)**2) + .056*(z-53) + .15*np.maximum(0,u-4)
    lip = (z>50.15)&(face_y<line+.59)&(face_y>line-.55)
    leather |= lip
    # Resolve at the nearest majority surface. Avoid mixing far legs into
    # foreground limbs along a silhouette with only partial pixel coverage.
    sh = hit.shape
    def spread(a,fill=0.):
        v = np.full(sh,fill)
        v[hit] = a
        return v
    dg = spread(data['depth'],1.e4)
    order = np.sort(dg,axis=2)
    cov = hit.sum(-1)>=5
    front = order[:,:,4]
    keep = hit & (np.abs(dg-front[:,:,None]) < 3.6)
    count = np.maximum(1,keep.sum(-1))
    def avg(a):
        return (spread(a)*keep).sum(-1)/count
    depth = avg(data['depth'])
    normal = np.stack([avg(a) for a in nc.T],axis=-1)
    normal /= np.maximum(1e-6,np.linalg.norm(normal,axis=-1))[:,:,None]
    bright = avg(L)
    idx = 2 + np.digitize(bright,[.045,.205,.38,.54,.67,.802,.919])
    idx = np.where(avg(cream)>.46,10+np.digitize(bright,[.035,.175,.39,.66]),idx)
    idx = np.where(avg(leather)>.34, np.where(bright>.75,2,15),idx)
    edge = np.zeros_like(cov)
    seam = np.zeros_like(cov)
    for axis in (0,1):
        for off in (-1,1):
            neighbor = np.roll(cov,off,axis)
            edge |= ~neighbor
            seam |= neighbor & (np.roll(depth,off,axis)-depth>4.4)
    idx = np.where(seam & (idx!=15),np.where(bright>.69,4,2),idx)
    ear = avg(ispart('ear'))>.3
    idx = np.where(seam & ear,1,idx)
    idx = np.where(edge,np.where((bright>.77)&~ear,3,1),idx)
    idx = np.where(cov,idx,0).astype('uint8')
    return idx,normal,depth


def paint(path):
    palette = np.array([ImageColor.getrgb('#'+c)+(255 if i else 0,) for i,c in enumerate(PALETTE)],'uint8')
    raw = np.load(path)
    idx,n,d = resolve(raw)
    out = path.with_suffix('.png')
    Image.fromarray(palette[idx]).save(out)
    Image.fromarray(index_to_grey(idx)).save(path.with_name(path.stem+'_i.png'))
    Image.fromarray(normal_to_rgb(n,idx>0)).save(path.with_name(path.stem+'_n.png'))
    return Image.open(out)


def render(folder):
    for path in folder.glob('*.npz'):
        paint(path)
    prev = Image.new('RGB',(1340,1210),'#4a5957')
    for j,v in enumerate(['profile','low_quarter','left','front','right','rear','quarter','head_on']):
        im = Image.open(folder/(v+'.png'))
        im = im.crop(im.getbbox())
        im = im.resize((im.width*4,im.height*4),Image.Resampling.NEAREST)
        center = [359,1001][j%2],152+(j//2)*302
        prev.paste(im,(center[0]-im.width//2,center[1]-im.height//2),im)
    prev.save(folder/'proof.png')


if __name__=='__main__':
    render(Path(sys.argv[1]))
