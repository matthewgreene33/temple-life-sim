"""Living Magma: exact Ember Vessel (D) color field, independent of species.

Input coordinates must be 3D SDF surface coordinates in the original tortoise
model's unit convention. For other species, the adapter can normalize scale.
Light is the original scalar surface light. Eyes and material masks are owned
by the species adapter. No geometry or other materials are modified.
"""
import numpy as np

PALETTE_HEX = '201b1c 3d2421 613027 9d3a21 e85a1b ffad36 fff2a2'
PALETTE = np.array([tuple(bytes.fromhex(c)) for c in PALETTE_HEX.split()], np.uint8)


def magma_tones(points, light, coordinate_scale=1.0):
    X, Y, Z = np.moveaxis(np.asarray(points) * coordinate_scale, -1, 0)
    f = np.sin(.36*X+.22*Z+1.1*np.sin(.20*Y+.15*Z)) + .58*np.cos(.56*X-.29*Z+.28*Y) + .27*np.sin(.75*Z+.22*X-.38*Y)
    veins = np.abs(np.sin(1.7*f+.24*Y))
    return np.where(veins<.17, 5, np.where(veins<.31, 4, np.clip(np.floor(1.8+1.25*light+.48*f),1,3))).astype(int)


def magma_rgb(points, light, coordinate_scale=1.0):
    return PALETTE[magma_tones(points, light, coordinate_scale)]
