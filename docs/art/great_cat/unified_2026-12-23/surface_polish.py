"""Discrete clustered lighting from actual geometry, not raster paint."""
import ctypes as ct
import numpy as np
from pathlib import Path
def light_samples(A,n,P,nw,nc,L,fur,mat,own):
 # Geometry-aware occlusion softens joins of head, paws and muscles; no screen-space fake shadows.
 # GPU geometry still attempted first. The small independent SDF AO pass is currently C.
 P=np.ascontiguousarray(P,dtype=np.float64);nw=np.ascontiguousarray(nw,dtype=np.float64)
 out=np.zeros(len(P),np.float64)
 lib=ct.CDLL(str(Path(__file__).parent/'reference/raymarch.so'))
 ptr=lambda x:ct.c_void_p(x.ctypes.data)
 lib.surface_ao(ptr(A),ct.c_int(n),ct.c_int(len(P)),ptr(P),ptr(nw),ptr(out))
 light=nc@L
 dot=np.clip(light,-.7,1.)
 # Controlled directional key and restrained warm bounced light. Fur remains cluster noise.
 tone=.40+.51*dot+.105*nw[:,1]-.28*out+fur*.70
 # More leg contact shading around feet, slightly brighter face detail; eyes won't disappear.
 tone+=.055*np.isin(own,['eye','pupil','nose','muzzle'])
 tone-=.065*np.isin(own,['mouth','upper_gum','lower_gum'])
 return np.clip(tone,0,.999)
