"""Independent two-eye iris designs, evaluated on the actual SDF eyeball surface."""
import numpy as np
NEW=('ringed','starburst','spiral','hourglass','cross','bloodshot','eclipse','opal')
NAMES={'ringed':'Ringed Amber','starburst':'Starburst','spiral':'Spiral','hourglass':'Hourglass','cross':'Cross Pupil','bloodshot':'Bloodshot','eclipse':'Eclipse','opal':'Opal'}
def rgb(x):return np.array(list(bytes.fromhex(x)),float)
def paint(style,rel,loc,phase):
    sg=np.sign(loc[0]);g=np.array([sg*.90,.14,.42]);g/=np.linalg.norm(g)
    side=np.cross([0,1,0],g);side/=np.linalg.norm(side);up=np.cross(g,side)
    x=rel@side;y=rel@up;r=np.sqrt(x*x+y*y);a=np.arctan2(y,x);front=rel@g
    pal={
      'ringed':('aa5c19','efd681','36241a','fff2c1'),
      'starburst':('563c81','cd9dfa','170922','fff1bd'),
      'spiral':('225c62','95e2c7','172638','e5fff2'),
      'hourglass':('a95e1f','ffca5f','240f0d','fff2a0'),
      'cross':('38586e','a6dce9','172229','f0fdff'),
      'bloodshot':('c59b93','fff0dc','51211b','fff7eb'),
      'eclipse':('9e4623','f6b34f','141118','fff0b5'),
      'opal':('675c99','b6f7d8','242142','f7ffff'),
    }
    b,iris,pupil,shine=map(rgb,pal[style]);col=np.tile(b,(len(rel),1));em=np.zeros(len(rel),np.uint8)
    col[r<.78]=iris;col[r>.90]=b*.58
    if style=='ringed':
        col[(r>.55)&(r<.76)]=pupil;col[r<.50]=iris;col[r<.26]=pupil
    elif style=='starburst':
        radius=.24+.24*(.5+.5*np.cos(5*a))**2
        col[(r<radius)]=pupil;col[(r>.58)&(r<.73)&(np.cos(10*a)>.1)]=b
    elif style=='spiral':
        col[(r<.78)&(np.cos(3*a+9*r-phase)>.20)]=pupil;col[r<.15]=pupil
    elif style=='hourglass':
        col[(np.abs(x)<.11+.32*np.abs(y))&(r<.83)]=pupil
        col[(r>.5)&(r<.75)&(np.cos(a*12)>.1)]=b
    elif style=='cross':
        col[((np.abs(x)<.15)|(np.abs(y)<.15))&(r<.66)]=pupil
    elif style=='bloodshot':
        col[(r>.38)&(np.abs(np.sin(7*a+4*r+1.3*np.sin(a*3)))<.20)]=rgb('a82c34')
        col[(r<.42)]=rgb('9f332c');col[r<.22]=pupil
    elif style=='eclipse':
        col[r<.51]=pupil;col[(r>.51)&(r<.70)]=iris;em[(r>.51)&(r<.70)]=130
    elif style=='opal':
        col[(r<.78)&(x+y>.22)]=rgb('8be1d6');col[(r<.78)&(x+y<-.13)]=rgb('d1a0ec')
        col[(r<.78)&(x-y<-.30)]=rgb('f0d7b0');col[(np.abs(x)<.12)&(r<.70)]=pupil
    # upper lid and small corneal highlight, deliberately not a floating eye
    col[(front<.2)|(y>.88)]=pupil*.75
    col[(x+.32)**2+(y-.39)**2<.025]=shine
    return np.clip(col,0,255).astype(np.uint8),em
