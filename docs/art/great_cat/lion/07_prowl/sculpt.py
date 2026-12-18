"""Lion, paused mid-stride. Each section is in model space."""
import numpy as np
from scipy.interpolate import CubicSpline
from field import Skin


def trunk(s):
    # Pelvis, loin, floating ribs, sternum, nape.
    s.loft("trunk", [
        [-32,0,6,26,39],[-28,0,9.8,22.7,42.3],[-22,0,10,21.9,43.6],
        [-16,0,9.6,22.35,43.2],[-11,0,9.6,22.3,42.7],[-4,0,10.6,18.8,42.44],
        [2,0,11.25,17.13,42.75],[8,0,11.55,16.9,44.1],[14,0,11.3,17.4,46.15],
        [19,0,10.7,18.3,46.65],[23,0,9.9,19.6,46.2],[26,0,9.35,21.4,46.0],
        [29,0,9.5,25.5,45.9],[33,0,9.45,27.7,46.1],[39,0,8.7,29.3,46.5]
    ],0,power=2.15,cap=3.2)


def paw(s, x, z, size):
    # Flat shared ground contact. The central digits lead.
    s.oval("pad",(x,2.45,z+1.05*size),(4.38*size,3.24*size,5.05*size),1.55,(9,0,0))
    for i in (-1.5,-.5,.5,1.5):
        length = 5.35 if abs(i)<1 else 4.23
        s.oval("toe",(x+i*2.38*size,1.94,z+length*size),
               (1.52*size,2.66*size,2.78*size),.21,(8,i*6,0))


def fore(s, side):
    # The advanced scapula rides higher and farther forward. Sections
    # fan out around the triceps, then narrow toward the carpus.
    r = (1-side)/2
    foot = 11.5 + 20*r
    x = side*(7.45+r*.6)
    sections = [
        [2.7,x,3.49,foot-3.1,foot+4.1],
        [5.8,x,3.6,foot-3.65-r*2,foot+3.55-r],
        [9,x,3.32,foot-3.9-r*6,foot+4.25-r*4.5],
        [14,x,3.7,7.4+10.5*r,16.9+12.0*r],
        [19,x,4.1,6.85+7.6*r,18.6+7.85*r],
        [22,x,4.55,6.2+5.9*r,20.45+5.85*r],
        [26,side*8,5.25,6.9+4.5*r,23.2+4.7*r],
        [30,side*7.55,5.8,8.1+3.5*r,24.4+4*r],
        [34,side*7.2,5.8,8.8+2.6*r,24.9+3*r],
        [39,side*6.5,5,10+2*r,23.1+2*r],
        [43,side*5,3.9,11.3+r,20.6+2*r],
        [44.5+r,side*4.25,2.15,12.6+r,17.5+2*r]]
    s.loft("fore",sections,2.45,True,2.1,1.7)
    s.oval("scapula",(side*10.5,33.15,15.75+3*r),(4.38,10.25,5.0),
           1.36,(25,0,side*10))
    s.oval("fore",(side*8.5,18.5,15.4+7.4*r),(2.51,6.4,3.32),1.5,(-6-21*r,0,0))
    paw(s,x,foot,1.10)


def hind(s,side):
    # Stifle inside the thigh contour. Achilles draws back into a high heel.
    r = (1-side)/2
    x = side*7.2
    foot = -36 + 19*r
    s.loft("hind",[
        [2.5,x,2.9,foot-2.9,foot+3.4],
        [6,x,3.15,-39.2+15.7*r,-32.65+16*r],
        [10,x,3.05,-38.5+13.65*r,-30.3+12*r],
        [12.4,x,3.05,-37.35+12.5*r,-26+9*r],
        [15,x,3.65,-35.4+11.25*r,-20.5+9.2*r],
        [19,side*7.55,4.5,-33+8.45*r,-15+6.2*r],
        [23,side*7.5,5.3,-32.5+5.5*r,-12.2+3.75*r],
        [27,side*7.1,5.65,-32.1+2.2*r,-12.7+3*r],
        [32,side*6.8,6,-33+1.5*r,-13.2+1.6*r],
        [37,side*6.05,5.6,-32.8+r,-14.5+r],
        [40,side*5.5,4.6,-30.3+r,-16.5+r],
        [42,side*4.35,3.5,-27.6+r,-18.5+r]
    ],2.25,True,2.1,2)
    s.oval("haunch",(side*9.2,29,-21.25+3.1*r),(4.4,11.55,6.25),
           1.35,(-20-17*r,0,side*8))
    paw(s,x,foot,.99)
