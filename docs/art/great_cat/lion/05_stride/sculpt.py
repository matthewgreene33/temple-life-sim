"""Lion, paused mid-stride. Each section is in model space."""
import numpy as np
from scipy.interpolate import CubicSpline
from field import Skin


def trunk(s):
    # Pelvis, loin, floating ribs, sternum, nape.
    s.loft("trunk", [
        [-32,0,6,26,39],[-28,0,9.8,22.7,42.3],[-22,0,10,21.9,43.6],
        [-16,0,9,22.2,43.3],[-11,0,8.4,22.4,42.7],[-4,0,9.4,19.9,42.3],
        [3,0,10.6,18.4,43],[9,0,11.3,18.2,44.2],[15,0,10.4,18.7,46.1],
        [19,0,9.6,19.6,46.6],[23,0,8.9,21.4,46.2],[26,0,8.5,24.8,45.8],
        [30,0,8.6,28.5,45.9],[34,0,8.4,29.8,46.5],[39,0,7.7,30,45.5]
    ],0,power=2.15,cap=3.2)


def paw(s, x, z, size):
    # Flat shared ground contact. The central digits lead.
    s.oval("pad",(x,2.1,z+1.05*size),(4.25*size,2.85*size,5*size),1.55,(9,0,0))
    for i in (-1.5,-.5,.5,1.5):
        length = 5.15 if abs(i)<1 else 4.12
        s.oval("toe",(x+i*2.17*size,1.63,z+length*size),
               (1.48*size,2.13*size,2.62*size),.38,(8,i*6,0))


def fore(s, side):
    # The advanced scapula rides higher and farther forward. Sections
    # fan out around the triceps, then narrow toward the carpus.
    r = (1-side)/2
    foot = 14 + 15.6*r
    x = side*(7.45+r*.6)
    sections = [
        [2.7,x,3.2,foot-3.1,foot+3.7],
        [5.8,x,3.25,foot-3.4-r*2,foot+3.2-r],
        [9,x,3.15,foot-3.2-r*4,foot+3.45-r*2.4],
        [14,x,3.5,10.4+8.5*r,18.6+10.5*r],
        [19,x,4.1,9+6*r,19.2+7.5*r],
        [22,x,4.4,8.4+5*r,20.5+6*r],
        [26,side*7.6,5,8.2+4*r,22.8+5*r],
        [30,side*7.55,5.8,8.1+3.5*r,24.4+4*r],
        [34,side*7.2,5.8,8.8+2.6*r,24.9+3*r],
        [39,side*6.5,5,10+2*r,23.1+2*r],
        [43,side*5,3.9,11.3+r,20.6+2*r],
        [45+r,side*4.6,2.3,12.6+r,18+2*r]]
    s.loft("fore",sections,2.45,True,2.1,1.7)
    s.oval("scapula",(side*10.25,33.6,17.4+3*r),(3.25,9.7,4.35),
           1.65,(-21,0,side*11))
    s.oval("fore",(side*9.1,18.5,16.2+7.4*r),(2.27,6.4,3.3),1.25,(-6-21*r,0,0))
    paw(s,x,foot,1.02)


def hind(s,side):
    # Stifle inside the thigh contour. Achilles draws back into a high heel.
    r = (1-side)/2
    x = side*7.2
    foot = -32.5 + 15.5*r
    s.loft("hind",[
        [2.5,x,2.9,foot-2.9,foot+3.4],
        [6,x,2.85,-35+13.2*r,-28.6+13.4*r],
        [10,x,2.85,-35+12.2*r,-27.6+12.5*r],
        [12.4,x,3.15,-35+12*r,-25.2+12*r],
        [15,x,3.55,-33+10.2*r,-21+10*r],
        [19,side*7.55,4.4,-31.2+6.9*r,-16+7.6*r],
        [23,side*7.5,5.1,-31+3.8*r,-13.3+5.1*r],
        [27,side*7.1,5.65,-32.1+2.2*r,-12.7+3*r],
        [32,side*6.8,6,-33+1.5*r,-13.2+1.6*r],
        [37,side*6.05,5.6,-32.8+r,-14.5+r],
        [40,side*5.5,4.6,-30.3+r,-16.5+r],
        [42,side*4.35,3.5,-27.6+r,-18.5+r]
    ],2.25,True,2.1,2)
    s.oval("haunch",(side*9.1,29.5,-21+2.9*r),(4.05,10.45,6.25),
           1.65,(-18-10*r,0,side*7))
    paw(s,x,foot,.93)
