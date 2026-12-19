"""Head, ear cups and brush. The brow defines an empty orbital recess."""
import numpy as np
from scipy.interpolate import CubicSpline
from field import Skin
from sculpt import trunk,fore,hind


class Head:
    """Local coordinates keep every feature on the same skull attachment."""
    def __init__(self, skin, lift):
        self.skin, self.lift = skin, lift

    def oval(self, name, pos, *args, **kw):
        self.skin.oval(name, np.array(pos)+[0,self.lift,0], *args, **kw)

    def loft(self, name, rows, *args, **kw):
        shift = [self.lift,0,0,0,0] if kw.get('vertical') else [0,0,0,self.lift,self.lift]
        self.skin.loft(name, np.array(rows)+shift, *args, **kw)


def head(body):
    s = Head(body,2.5)
    # Broad zygomatic arch to wedge-shaped nasal bridge.
    s.loft("skull", [
        [33,0,8.1,29.8,46.4],[37,0,10.1,29.1,47.9],
        [40.5,0,10.45,28.9,48.1],[44,0,9.9,29.1,47.7],
        [47,0,8.45,29.4,46.5],[49.1,0,6.9,30.2,44.9],
        [50.5,0,5.8,30.2,43.3],[52.2,0,4.45,31.4,40.8],
        [54,0,4.15,31.5,39.5],[55.4,0,3.55,32.5,38.3]
    ],2.65,power=2.3,cap=1.45)
    s.loft("jaw",[[42,0,6.2,29.5,35],[47,0,6.4,27.7,34.4],
                  [51,0,5.5,27.15,32.8],[54.2,0,4.25,27.5,32.8]],
           1.2,power=2.55,cap=1.8)
    for i in (-1,1):
        s.oval("cheek",(i*7.15,35.9,43.6),(4.45,6.25,6.55),1.45,(15,-12*i,9*i))
        s.oval("jowl",(i*7.5,33.7,40.45),(3.95,5.4,5.85),1.18,(-26,-17*i,8*i))
        s.oval("temple",(i*8.4,38.45,43.5),(2.68,3.56,5.64),1.07,(2,-14*i,-6*i))
        s.oval("orbit",(i*6.55,40.8,49.25),(3.39,.97,1.69),.62,(0,30*i,15*i),cut=True)
        s.oval("brow",(i*5.55,42.6,48.75),(4.16,1.47,2.43),1.15,(0,26*i,14*i))
        s.oval("muzzle",(i*3,34.08,53.25),(4.15,3.65,4.77),.73,(4,8*i,6*i))
        s.oval("ear",(i*9.23,46.8,38.85+i*.42),(5.04,5.14,3.35),.85,
               (-9,39*i,-25*i))
        s.oval("ear cup",(i*10.91,47.38,40.96+i*.42),(3.61,3.83,2.16),.32,
               (-9,39*i,-25*i),cut=True)
    s.loft("nose",[[34.6,0,.68,56.25,58.15],[35.5,0,2.3,55.55,58.65],
                   [36.9,0,3.82,54.9,58.7],[37.65,0,3.56,54.6,58.25]],
           .24,vertical=True,power=2.35,cap=.55)


def tail(s):
    a = np.array([[0,38,-30,2.9],[-.5,36.5,-35.1,2.64],[-1.4,32.5,-40.65,2.22],
                  [-1.85,25.2,-44,2.02],[-1.4,17.9,-47.8,1.86],
                  [-.65,12.6,-52.5,1.76],[-1.6,10.3,-57.4,1.69],
                  [-4.45,10.6,-61.8,1.61],[-7.6,13.15,-65.15,1.58]])
    curve = CubicSpline(np.arange(len(a)),a)
    s.cable("tail",curve(np.linspace(0,len(a)-1,36)),.45)
    s.cable("brush",[[-6.8,12.45,-64.18,1.62],[-8.45,14.4,-66.36,2.62],
                     [-9.4,16.65,-67.8,2.79],[-10,17.85,-71.62,.42]],.57)
    s.cable("brush",[[-9.4,16.65,-67.8,1.4],[-10.3,20.4,-68.6,.21]],.3)


def make(step):
    s = Skin(step)
    trunk(s)
    for side in (1,-1):
        fore(s,side)
        hind(s,side)
    head(s)
    tail(s)
    s.ground()
    return s

