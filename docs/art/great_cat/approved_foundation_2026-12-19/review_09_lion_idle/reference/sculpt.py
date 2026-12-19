"""Lion, paused mid-stride. Each section is in model space."""
from field import Skin


def trunk(s):
    # Pelvis, loin, floating ribs, sternum, nape.
    s.loft("trunk", [
        [-32,0,6,26,39],[-28,0,9.8,22.7,42.3],[-22,0,10,21.9,43.6],
        [-16,0,9.6,21.55,43.4],[-11,0,9.6,21.3,43.2],[-4,0,10.6,18.8,43],
        [2,0,11.25,17.13,43.55],[8,0,11.55,16.9,44.4],[14,0,11.3,17.4,46.15],
        [19,0,10.7,18.3,46.65],[23,0,10.25,19.95,46.4],[26,0,9.7,22.25,46.3],
        [29,0,9.4,26.25,46.45],[33,0,9.3,29.7,47.4],[39,0,8.7,31.75,48.7]
    ],0,power=2.15,cap=3.2)


def paw(s, x, z, size):
    # Flat shared ground contact. The central digits lead.
    s.oval("pad",(x,2.67,z+1.35*size),(4.42*size,3.64*size,5.25*size),1.55,(9,0,0))
    for i in (-1.5,-.5,.5,1.5):
        length = 5.12 if abs(i)<1 else 4.1
        s.oval("toe",(x+i*2.43*size,2.11,z+length*size),
               (1.5*size,2.8*size,2.76*size),.2,(8,i*6,0))


def fore(s, side):
    # The advanced scapula rides higher and farther forward. Sections
    # fan out around the triceps, then narrow toward the carpus.
    r = (1-side)/2
    foot = 12.75 + 18.7*r
    x = side*(7.45+r*.6)
    sections = [
        [2.7,x,3.49,foot-3.23,foot+4.1],
        [5.8,x,3.67,foot-3.75-r*2,foot+3.7-r],
        [9,x,3.48,foot-4.4-r*5.75,foot+4.22-r*4.7],
        [14,x,3.95,6.85+10.4*r,17.65+11.5*r],
        [19,x,4.3,6.53+8.2*r,18.4+7.65*r],
        [22,x,4.65,6.45+6.25*r,20.05+5.9*r],
        [26,side*8,5.25,6.9+4.5*r,23.2+4.7*r],
        [30,side*7.55,5.8,8.1+3.5*r,24.4+4*r],
        [34,side*7.2,5.8,8.8+2.6*r,24.9+3*r],
        [39,side*6.5,5,10+2*r,23.1+2*r],
        [43,side*5,3.9,11.3+r,20.6+2*r],
        [44.1+r*.55,side*4.25,2.1,12.6+r,17.5+2*r]]
    s.loft("fore",sections,3.45,True,2.1,1.7)
    s.oval("scapula",(side*10.5,32.65,16.65+3*r),(4.15,10.45,5.05),
           2.05,(21,0,side*10))
    s.oval("fore",(side*8.5,18.5,15.4+7.4*r),(2.51,6.4,3.32),1.5,(-6-21*r,0,0))
    paw(s,x,foot,1.12)


def hind(s,side):
    # Stifle inside the thigh contour. Achilles draws back into a high heel.
    r = (1-side)/2
    x = side*7.2
    foot = -32.65 + 17*r
    s.loft("hind",[
        [2.5,x,2.9,foot-2.9,foot+3.4],
        [6,x,3.22,-37+15*r,-29.65+14.2*r],
        [10,x,3.05,-37.9+13.65*r,-30.3+13.3*r],
        [12.4,x,3.05,-37.4+12.5*r,-27.1+11.2*r],
        [15,x,3.65,-34.8+10.5*r,-22.1+10.75*r],
        [19,side*7.55,4.5,-32.7+8.25*r,-15.65+7.7*r],
        [23,side*7.5,5.3,-32.5+5.5*r,-13.2+4.35*r],
        [27,side*7.1,5.65,-32.1+2.2*r,-12.1+3.25*r],
        [32,side*6.8,6,-33+1.5*r,-13.2+1.6*r],
        [37,side*6.05,5.6,-32.8+r,-14.5+r],
        [40,side*5.5,4.6,-30.3+r,-16.5+r],
        [41.65,side*4.35,3.35,-27.8+r,-18.5+r]
    ],2.75,True,2.1,1.85)
    s.oval("haunch",(side*9.15,28.5,-21.2+3.1*r),(4.2,11.25,6.25),
           1.95,(-20-17*r,0,side*8))
    paw(s,x,foot,.99)

