"""Coordinated four-leg morphology; no head, neck, claw or tail changes.
Knees and feet are world/rest coordinates; hips are relative to the shell frame.
Rim height is the stance height implied by these limbs, not a body-shape preset.
"""
from dataclasses import dataclass, replace

@dataclass(frozen=True)
class Limb:
    hip: tuple
    knee: tuple
    foot: tuple
    radii: tuple
    paw: tuple

@dataclass(frozen=True)
class Legs:
    title: str
    rim: float
    toe: float
    front: Limb
    hind: Limb
    shield: float = 0.0
    muscle: float = 0.0
    legacy: bool = False

L=Limb
LEGS={
 'balanced': Legs('Balanced (original A)',17,20,
     L((14,-3,19),(23,8.5,27),(22.5,0,31),(8.6,7.6,6.4),(6.9,3.6,7.2)),
     L((13,-3,-20),(20.2,8.8,-21),(20.5,0,-25),(9.2,8.4,7.2),(7.4,3.6,7.4)),1.,legacy=True),
 'elephantine': Legs('Elephantine',23,9,
     L((15,-3,20),(22,14,24),(22,0,27),(9.4,8.7,7.9),(8.1,6.3,8.0)),
     L((14,-3,-20),(21,14,-23),(21,0,-25),(9.2,8.4,7.9),(8.1,6.3,8.0)),.18),
 'sprawling': Legs('Sprawling',13,43,
     L((13,-3,20),(29,9,27),(38,0,34),(7.5,5.8,3.8),(6.2,3.5,7.3)),
     L((13,-3,-20),(29,9,-24),(36,0,-32),(8.3,6.0,4.1),(6.5,3.5,7.0)),.12),
 'titan': Legs('Titan',22,13,
     L((16,-3,20),(26,13,29),(29,0,35),(12.0,11.6,8.2),(10.7,6.9,10.5)),
     L((13,-3,-20),(20,12,-23),(20,0,-28),(7.6,6.5,5.2),(6.4,4.4,6.8)),1.05,.75),
 'stiltwalker': Legs('Stiltwalker',35,7,
     L((15,-3,20),(23,20,27),(23,0,30),(6.8,4.1,3.5),(4.9,3.2,6.2)),
     L((14,-3,-20),(22,20,-26),(21,0,-30),(7.1,4.5,3.5),(5.0,3.2,6.3)),0.),
 'burrower': Legs('Burrower',14,30,
     L((14,-3,20),(25,8,30),(31,0,39),(8.6,9.0,5.3),(11.4,4.7,10.0)),
     L((13,-3,-20),(22,8,-23),(24,0,-28),(8.1,6.8,5.0),(6.3,4.4,7.0)),.55),
 'draconic': Legs('Draconic',29,25,
     L((15,-3,20),(29,18,31),(25,0,39),(9.1,5.8,4.3),(6.1,3.8,7.8)),
     L((14,-3,-20),(30,18,-15),(24,0,-32),(10.1,5.8,4.5),(6.5,4.0,7.5)),.0,1.),
 'pillar': Legs('Monument Pillar',29,3,
     L((17,-3,20),(22,18,25),(22,0,25),(10.6,10.2,9.8),(9.4,7.8,9.4)),
     L((16,-3,-20),(22,18,-24),(22,0,-24),(10.3,10.0,9.6),(9.2,7.7,9.2)),0.),
}

def apply_legs(body, profile=None):
    if profile is None: return body
    p=LEGS[profile]
    f,h=p.front,p.hind
    return replace(body,leg_profile=profile,leg_exact=not p.legacy,leg_shield=p.shield,leg_muscle=p.muscle,
                   rim=p.rim,toe=p.toe,fhip=f.hip,fknee=f.knee,ffoot=f.foot,frad=f.radii,fpaw=f.paw,
                   hhip=h.hip,hknee=h.knee,hfoot=h.foot,hrad=h.radii,hpaw=h.paw)
