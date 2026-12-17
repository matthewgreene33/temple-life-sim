"""Independent neck anatomy; candidates awaiting art approval."""
from dataclasses import dataclass, replace
import math
@dataclass(frozen=True)
class Neck:
    title: str
    points: tuple
    radii: tuple
    hood: float = 0.
NECKS = {
 'foundation': Neck('Foundation', ((0,-3,20),(0,-2.5,32),(0,0.5,40),(0,6,46)), (8.6,7.5,6.6,6.1)),
 'beta_sage': Neck('Beta Sage', ((0,-2,17),(0,2.5,35),(0,15,46),(0,29,48.5)), (8.8,6.8,5.5,5.1)),
 'low_reach': Neck('Low Reach', ((0,-3,20),(0,-3.8,34),(0,-2,46),(0,2.5,61)), (8.6,7.3,5.9,5.6)),
 'pillar': Neck('Titan Pillar', ((0,-3,20),(0,0,33),(0,12,42),(0,22,46),(0,29,49)), (10.5,10.1,9.3,8.0,6.4)),
 'arch': Neck('Swan Arch', ((0,-3,20),(0,0,34),(0,13,42),(0,23,47),(0,25,53),(0,22,59)), (8.6,7.0,5.6,5.0,4.8,5.2)),
 'short': Neck('Short Guard', ((0,-3,20),(0,-1,32),(0,4,39)), (9.2,8.1,7.0)),
 'high_sage': Neck('Heavenward Sage', ((0,-2,17),(0,1,34),(0,14,44),(0,29,49),(0,42,50),(0,48,53)), (8.8,7.2,6.0,5.2,4.9,5.0)),
 'crook': Neck('Shepherd Crook', ((0,-3,20),(0,2,36),(0,19,44),(0,32,49),(0,36,56),(0,32,63),(0,25,67)), (8.6,7.0,5.8,5.2,4.9,4.8,5.3)),
 'ram': Neck('Ram Neck', ((0,-3,20),(0,-4,33),(0,-1,46),(0,7,54),(0,10,62)), (10.0,9.8,11.0,9.0,6.3)),
 'serpentine': Neck('Serpentine', ((0,-3,20),(0,-2,34),(0,2,48),(0,12,58),(0,23,60),(0,31,61),(0,35,67)), (8.6,7.0,5.8,5.0,4.6,4.8,5.2)),
 'cobra': Neck('Cobra Mantle', ((0,-3,20),(0,0,34),(0,13,47),(0,27,51),(0,40,55),(0,44,61)), (8.8,7.2,5.8,5.3,5.0,5.2), hood=1.),
 'coil': Neck('Dragon Coil', ((0,-3,20),(0,-1,34),(0,8,49),(0,24,58),(0,38,53),(0,48,49),(0,54,56),(0,52,66)), (8.6,7.0,5.7,4.9,4.5,4.4,4.5,5.2)),
}
WRINKLES = {'none': (0.,5.), 'soft': (.72,5.8), 'ancient': (1.45,4.8)}
def apply_neck(body, profile=None, length=1., thickness=1., curvature=1., posture=0., wrinkles=None):
    if not (.8<=length<=1.25 and .8<=thickness<=1.2 and .6<=curvature<=1.4 and -12<=posture<=12): raise ValueError('Neck review bounds exceeded')
    if profile is None and (length,thickness,curvature,posture)==(1.,1.,1.,0.) and wrinkles is None: return body
    p=NECKS[profile] if profile else Neck('Body original',body.neck,body.nrad)
    root=p.points[0]; end=p.points[-1]; a=math.radians(posture); c,s=math.cos(a),math.sin(a); points=[]
    for i,pt in enumerate(p.points):
        t=i/(len(p.points)-1); chord=[root[j]+t*(end[j]-root[j]) for j in range(3)]
        x,y,z=[length*(chord[j]+curvature*(pt[j]-chord[j])-root[j]) for j in range(3)]
        points.append((root[0]+x,root[1]+c*y+s*z,root[2]+c*z-s*y))
    amp,spacing=WRINKLES[wrinkles or 'none']
    return replace(body,neck=tuple(points),nrad=tuple(r*thickness for r in p.radii),wrinkle=amp,wrinkle_spacing=spacing,neck_arc_texture=True, neck_hood=p.hood*thickness, full_skin_wrinkles=wrinkles in ("soft", "ancient"))
