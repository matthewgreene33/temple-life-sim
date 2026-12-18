"""Unified procedural Mantis generator. Real posed SDF geometry, raymarched; no reference images at runtime."""
import os,sys
_h=os.path.dirname(os.path.abspath(__file__))
for _d in ('legacy','core'):
    _p=os.path.join(_h,_d)
    if _p not in sys.path:sys.path.insert(0,_p)
