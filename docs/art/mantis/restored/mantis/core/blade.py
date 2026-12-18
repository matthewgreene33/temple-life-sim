"""Flattened round cone: the one primitive added to the original SDF set, used for sharp-edged blades."""
import numpy as np
from sdf3d import Prim, sd_round_cone
class Flat(Prim):
    """Width ra..rb across the blade, thickness = width * flat along `normal`."""
    def __init__(self, layer, a, b, ra, rb, normal, flat, blend=0.):
        super().__init__('flat',layer,np.asarray(a,float),np.asarray(b,float),ra,rb,blend=blend)
        ax = self.args[1]-self.args[0]; self.length = np.linalg.norm(ax); ax = ax/self.length; n = np.asarray(normal,float); n = n-ax*(n@ax); l = np.linalg.norm(n)
        if l < 1e-6: n = np.cross(ax,[1.,0,0]); l = np.linalg.norm(n)
        self.normal = n/l; self.cross = np.cross(self.normal,ax); self.axis = ax; self.flat = float(flat)
    def sdf(self, p):
        r = p-self.args[0]; q = np.stack([r@self.cross,r@self.normal/self.flat,r@self.axis],-1)
        return sd_round_cone(q,np.zeros(3),np.array([0,0,self.length]),self.args[2],self.args[3])*self.flat
