"""Serpent gemstone finishes. Sapphire retains the Great Tortoise optical cut.
Ruby uses the original recovered Mantis indexed palette, cell/reflection field,
and slot equations from Temple_Sim_Creature_Engine.zip / mantis/materials.py.
Coordinates come from the same posed anatomical arc/part frames as before.
No extra geometry or changes to any other material or creature.
"""
import numpy as np
# Resolve canonical shared material library when invoked directly from this engine.
from pathlib import Path as _MaterialPath
import sys as _material_sys
_material_sys.path.insert(0,str(_MaterialPath(__file__).resolve().parents[2]))
from shared_materials import ruby as RUBY

GEMS={
    'ruby':RUBY.HEX,
    'sapphire':'101a35 1b3468 2854a1 417fd1 77b9fa b5e3ff e6f7ff',
}
PALETTES={k:np.array([list(bytes.fromhex(v)) for v in s.split()],np.uint8) for k,s in GEMS.items()}

def tortoise_tones(local,light,base,spine=False):
    x,y,z=np.moveaxis(local,-1,0)
    # Large, stable facets on the curved body: keep the longitudinal bias
    # bounded per optical cut, while the longitudinal facet bands stay continuous.
    bz=(z+10.)%20.-10. if spine else z
    a=np.arctan2(y+.18*bz,x+.12*bz)
    sector=np.floor((a+np.pi)*3/np.pi)
    f=np.cos((sector+.5)*np.pi/3-1.1)
    band=(z+.42*x-.25*y)/8.;u=band-np.floor(band)
    v=2.55+3.1*(light-.45)+1.25*f+.42*np.where(u>.58,1.,-1.)+.30*(base-3)
    tone=np.clip(np.floor(v).astype(int),1,5)
    tone[(f>.65)&(light>.64)&(u>.49)&(u<.78)&(base>=4)]=6
    return tone

# Compatibility names for the existing validation scripts. Actual Ruby code is shared.
cells=RUBY.cells
reflection=RUBY.reflection
mantis_ruby_tones=RUBY.tone_slots

def tones(local,light,base,spine=False,material=None):
    if material=='ruby':return mantis_ruby_tones(local,light,base)
    return tortoise_tones(local,light,base,spine)

def body_local(m,a,th):
    z=a*m['arc'][-1];r=np.interp(z,m['arc'],m['r'])
    return np.stack((r*np.sin(th),r*np.cos(th),z),axis=1)

def unit(x):return x/max(np.linalg.norm(x),1e-10)
def primitive_local(m,points,pids):
    local=np.zeros((len(points),3),float)
    for pid in np.unique(pids):
        k=pids==pid;p=m['pr'][pid];q=points[k]-p['a']
        if p['kind']==0 and p.get('hasx'):
            B=np.asarray(p['X']).reshape(3,3)
        else:
            T=unit(np.asarray(p['b'])-p['a']) if p['kind'] else np.array([0.,0.,1.])
            if p['kind']==2:
                X=unit(np.asarray(p['X'])[:3]);Y=unit(np.cross(T,X))
            else:
                X=unit(np.cross([0.,1.,0.] if abs(T[1])<.98 else [1.,0.,0.],T));Y=unit(np.cross(T,X))
            B=np.column_stack((X,Y,T))
        local[k]=q@B
    return local
