"""Species-inspired natural skin pigments and model-space patterns.
No reference photographs or texture images are embedded. All pigment is computed
from the shared SDF shape's arc length, cross-section angle and head coordinates.
"""
import numpy as np
# body, underside, pattern alternate, horn, iris, pupil
HIDES={
 'snake_diamondback':('Eastern Diamondback','#9a7952','#d2bb8f','#372c21','#d6c6a3','#c5a443','#171117'),
 'snake_gaboon':('Gaboon Viper','#a77e60','#ceb58d','#49353a','#c8b296','#b18d5c','#191115'),
 'snake_ball_python':('Ball Python','#352922','#d5c6a7','#b98b46','#cbbf9e','#a48848','#120e0d'),
 'snake_coral':('Harlequin Coral Snake','#b02b23','#e1bc54','#202126','#c3b58d','#b07b32','#141012'),
 'snake_kingsnake':('California Kingsnake','#282528','#d8cbb1','#e1d8bb','#d1c7ac','#876444','#100d10'),
 'snake_tree_python':('Green Tree Python','#429b45','#c1cf75','#e1e5b3','#d5d4b2','#d6bb55','#121c13'),
 'snake_copperhead':('Northern Copperhead','#bf835b','#d9b48a','#74412e','#caba9d','#cb9950','#1a1411'),
 'snake_spectacled_cobra':('Indian Spectacled Cobra','#897343','#d5c399','#332b20','#ccbf9e','#c1a65d','#15110d'),
}
def rgb(h):return np.array(list(bytes.fromhex(h.lstrip('#'))),float)
def color(mask,c,base):
    base[mask]=rgb(c)
def wave(s,n,offset=0):return np.abs(np.mod(s*n+offset+.5,1)-.5)*2
def shade(c,li):
    # Pigment follows the anatomical normal and native 5-level shading bands.
    f=np.clip(np.floor(np.clip(li,0,.999)*6),0,5)/5
    return np.clip(c*(.57+.46*f[:,None]),0,255).astype(np.uint8)
def body(asp,s,th,uv,li):
    _,base,belly,mark,*_=HIDES[asp];r=np.tile(rgb(base),(len(s),1));a=np.abs(th)
    under=a>1.95;color(under,belly,r)
    # slight asymmetrical variation in repeat along the length, not screen noise
    S=s+.005*np.sin(s*31)+.0025*np.sin(s*89+th*3)
    if asp=='snake_diamondback':
        d=wave(S,13,0.18)+a/1.68
        keep=(a<1.56)&(d<1.12);color(keep,'#d8bd85',r);color(d<.89,'#493725',r);color(d<.69,'#6b5036',r)
        # flank saddle shadows and narrow tail rings
        color((a>1.08)&(a<1.93)&(wave(S,13,.66)<.36),'#664b34',r)
        color((s<.105)&(wave(S,35)<.50),'#3a302b',r)
    elif asp=='snake_gaboon':
        # Broad buff vertebral blocks, contrasting hourglasses, pink/purple flank rhombs.
        d=wave(S,11,.04)
        color((a<.58)&(d<.80),'#d6bd91',r)
        color((a<.85)&(d>.78),'#473439',r)
        rh=wave(S,11,.55)+np.abs(a-1.12)/.8
        color((rh<1.02)&~under,'#543848',r)
        color((rh<.77)&~under,'#bc9477',r)
        color((rh<.39)&~under,'#e1bc9b',r)
        color((a>.58)&(a<1.84)&(wave(S,11,.05)<.26),'#634942',r)
        color((a>.58)&(a<1.84)&(wave(S,11,.05)<.12),'#d3a478',r)
    elif asp=='snake_ball_python':
        # Dark background with linked gold dorsal islands and bulbous side blotches.
        q=wave(S,10.0,.11*np.sin(th*2.4)+.12);side=(q/.77)**2+((a-1.1-.15*np.sin(S*61))/.68)**2
        dors=(wave(S,9.5,.47)/.72)**2+(a/.53)**2
        color((side<1.10)|(dors<1.05),'#996831',r)
        color((side<.86)|(dors<.80),'#d0a65f',r)
        inner=(wave(S,10,.11*np.sin(th*2.4)+.16)/.27)**2+((a-1.19)/.24)**2
        color((inner<.8)&~under,'#54382a',r)
        color(under,belly,r)
    elif asp=='snake_coral':
        p=np.mod(s*15.5+.11,1);black=(p>=.48)&(p<.89);yellow=(p>=.40)&(p<.48)|(p>=.89)
        color(np.ones(len(s),bool),'#b42d24',r);color(black,'#25252b',r);color(yellow,'#e7bf4d',r)
        color((s<.065)&(np.mod(s*43,1)>.58),'#e2bb53',r)
        color((s<.065)&(np.mod(s*43,1)<=.58),'#24252b',r)
    elif asp=='snake_kingsnake':
        p=wave(S,18,.24);color(np.ones(len(s),bool),'#2c292c',r)
        color(p<.31,'#e5dfc4',r);color((p>=.31)&(p<.39),'#88816f',r)
        color(under & (p>.39),'#393538',r)
    elif asp=='snake_tree_python':
        color((a<.55)&(np.sin(s*77)>0),'#55b857',r)
        # broken light dorsal scales with small turquoise flank dashes.
        color((a<.15)&(wave(S,22)<.68),'#dfdfab',r)
        color((a<.66)&(a>.18)&(wave(S,14,.24)<.15),'#84c8b2',r)
        color((a>.72)&(a<1.74)&(wave(S,23,.4*np.sin(th*3))<.10),'#d1d8a1',r)
    elif asp=='snake_copperhead':
        # Classic hourglass: narrow across the dorsal ridge, wide on the flanks.
        p=wave(S,12,.2);width=.20+.62*np.clip(a/1.75,0,1)
        color((p<width)&~under,'#74422d',r)
        color((p<width*.75)&~under,'#945331',r)
        color((a>1.56)&(a<2.4)&(wave(S,12,.64)<.19),'#875639',r)
    elif asp=='snake_spectacled_cobra':
        # subtle oblique dark scale flecks; hood emblem added in head-local coordinates
        color((a<1.8)&(np.sin(uv[:,0]*1.8+uv[:,1]*1.9)*np.sin(uv[:,0]*1.8-uv[:,1]*1.9)>.77),'#6d572f',r)
    return shade(r,li)
def face(asp,local,li,belly):
    _,base,underside,mark,*_=HIDES[asp];x,y,z=local.T;a=np.abs(x);c=np.tile(rgb(base),(len(x),1));color(belly,underside,c)
    if asp=='snake_diamondback':
        color((a>3)&(np.abs(y-(1.2-.18*(z-3)))<1.35),'#dcc297',c)
        color((a>3)&(np.abs(y-(1.2-.18*(z-3)))<.72),'#47362c',c)
    elif asp=='snake_gaboon':
        color((a<1.25)&(y>.4),'#d9bc91',c);color((a>2.5)&(np.abs(y-(.5-.19*z))<.78),'#4d3437',c)
    elif asp=='snake_ball_python':
        color((a>2.2)&(np.abs(y-(.8+.14*z))<1.12),'#c6a062',c)
    elif asp=='snake_coral':
        color(z>2.4,'#26272a',c);color((z>-.65)&(z<2.4),'#e2bc53',c)
    elif asp=='snake_kingsnake':
        color((a>2.6)&(y<1)&(z>2.2),'#b7ad92',c)
    elif asp=='snake_tree_python':
        color((y>1.5)&(a<1.4)&(np.sin(z*1.9)>.15),'#d4dd9f',c)
    return shade(c,li)
