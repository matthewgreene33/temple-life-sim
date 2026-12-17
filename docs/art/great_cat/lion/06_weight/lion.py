"""Head, ear cups and brush. The brow defines an empty orbital recess."""
import numpy as np
from scipy.interpolate import CubicSpline
from sculpt import Skin,trunk,fore,hind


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
    s = Head(body,3.75)
    # Broad zygomatic arch to wedge-shaped nasal bridge.
    s.loft("skull", [
        [33,0,8.1,29.8,46.4],[37,0,9.55,29.9,48.3],
        [40.5,0,10,29.7,48.8],[44,0,9.45,29.55,47.9],
        [47,0,8.2,29.75,46.3],[49.1,0,6.9,30.2,44.9],
        [50.5,0,5.8,30.2,43.3],[52.2,0,4.45,31.4,40.8],
        [54,0,4.15,31.5,39.5],[55.4,0,3.55,32.5,38.3]
    ],2.65,power=2.3,cap=1.45)
    s.loft("jaw",[[42,0,6.2,29.5,35],[47,0,6.1,28.3,34.4],
                  [51,0,5.15,27.7,32.8],[54.2,0,4,28.25,32.8]],
           1.2,power=2.55,cap=1.8)
    for i in (-1,1):
        s.oval("cheek",(i*6.85,35.95,44.6),(3.95,5.5,5.05),1.45,(15,-12*i,9*i))
        s.oval("orbit",(i*6.65,40.8,49.4),(3.35,1.15,1.71),.62,(0,30*i,15*i),cut=True)
        s.oval("brow",(i*5.6,42.8,48.65),(4.25,1.34,2.2),1.15,(0,26*i,14*i))
        s.oval("muzzle",(i*2.94,33.96,53.42),(3.81,3.46,4.65),.73,(4,8*i,6*i))
        s.oval("ear",(i*8.05,46.36,37.5),(3.97,5.2,2.64),.85,
               (-17,50*i,-24*i))
        s.oval("ear cup",(i*9.54,47.45,38.74),(2.89,3.92,1.65),.32,
               (-17,50*i,-24*i),cut=True)
    s.loft("nose",[[34.6,0,.68,56.25,58.15],[35.5,0,2.3,55.55,58.65],
                   [36.9,0,3.82,54.9,58.7],[37.65,0,3.56,54.6,58.25]],
           .24,vertical=True,power=2.35,cap=.55)


def tail(s):
    a = np.array([[0,38,-30,2.9],[.8,36.5,-34.6,2.55],[2.5,31.7,-38.6,2.02],
                  [2.6,23.2,-40.5,1.86],[1.5,14.8,-42.5,1.68],
                  [-1.5,9.4,-47.7,1.62],[-5.7,8.6,-54,1.56],
                  [-9.6,10.5,-59.4,1.55],[-13.4,13.7,-62.2,1.57]])
    curve = CubicSpline(np.arange(len(a)),a)
    s.cable("tail",curve(np.linspace(0,len(a)-1,36)),.45)
    s.cable("brush",[[-12.1,12.5,-61.65,1.6],[-14.9,14.6,-63.3,2.58],
                     [-16.7,16.6,-64.95,2.33],[-18.8,18.1,-68.1,.45]],.57)
    s.cable("brush",[[-16.7,16.6,-64.95,1.4],[-17.4,19.6,-65.2,.21]],.3)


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
