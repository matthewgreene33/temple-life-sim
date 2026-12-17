"""JOKE ACCESSORY: opt-in party hat, not a normal anatomy or randomization layer."""
import numpy as np
from .paint import ramp, tones

HAT, TRIM, POMPOM = 6,7,8

def attach_party_hat(model):
    m=dict(model,prims=list(model['prims']),owner=list(model['owner']))
    f=m['frames']['head']; D=m['D']; face=m['face']
    height=(face['skull'][0][1]+face['skull'][1][1])*D[1] if face.get('natural') else 5.5*D[1]
    center=np.array([0,height-.2,-1.6*D[2]])
    # A slightly jaunty cone with a round tip and tiny brim, all raymarched.
    axis=np.array([-.28,1.,-.10]); axis/=np.linalg.norm(axis)
    X=np.cross(axis,[0,0,1]);X/=np.linalg.norm(X);Z=np.cross(X,axis)
    Q=np.stack([X,axis,Z],axis=1); R=(f.R@Q).T
    def ell(y,r,g):
        q=center+axis*y
        m['prims'].append(dict(kind=0,grp=g,a=f.at(q),b=np.array(r),blend=0.,E=R,R=R,o=np.array([0.,y,0.]),pat=0));m['owner'].append('joke_party_hat')
    # Rounded cone lower cap buried in crown; thin contrasting brim hides join.
    a=center+axis*.4;b=center+axis*13.8
    m['prims'].append(dict(kind=1,grp=HAT,a=f.at(a),b=f.at(b),r1=5.0,r2=.55,blend=0.,E=R,R=R,o=np.array([0.,.4,0.]),pat=0));m['owner'].append('joke_party_hat')
    ell(.65,(5.6,1.15,5.6),TRIM)
    ell(14.4,(2.05,2.05,2.05),POMPOM)
    m['joke_accessory']='party_hat';return m

def paint_party_hat(p,c):
    x,y,z=np.moveaxis(c['loc'],-1,0);ang=np.arctan2(z,x)
    t=tones(np.clip(c['light']-.1*c['ao'],0,1));ink=c['border']|c['crease']
    palettes={HAT:'341337 632055 962d74 c6449b ef78c0 ffb9e0 ffb9e0',TRIM:'422842 825138 c48643 f4b64a ffdc72 fff1b2 fff1b2',POMPOM:'422842 825138 c48643 f4b64a ffdc72 fff1b2 fff1b2'}
    for g,colors in palettes.items():
        mask=c['cov']&(c['grp']==g);pal=ramp(colors);p['rgb'][mask]=pal[t[mask]];p['rgb'][mask&ink]=pal[0]
    # Cheerful gold and cream paper stripes in the hat's own local coordinates.
    mask=c['cov']&(c['grp']==HAT)&~ink
    stripes=np.cos(5*ang+.70*y)>.58
    gold=ramp('40233f 805044 b98248 e9b84d ffe37a fff3b0 fff3b0')
    p['rgb'][mask&stripes]=gold[t[mask&stripes]]
    return p
