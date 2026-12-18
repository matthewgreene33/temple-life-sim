"""Eight approved independent fantasy tortoise heads. All sculpting is in head-local SDF units."""
from .heads import H
import numpy as np

def FH(title,skull,muzzle,jaw,tip,eye,mouth,edge,*,seat=(.65,.8,.48),**kw):
    f=H(title,skull,muzzle,jaw,tip,eye,mouth,edge,**kw)
    f.update(fantasy=True,seat=seat)
    return f

FANTASY_HEADS={
 'imperial_dragon':FH('Imperial Dragon',(6.1,5.3,7.0),(4.35,3.35,7.3,5.1),(4.6,2.2,7.6,3.1),(3.5,2.45,3.4,10.),(5.1,1.9,3.3,1.8,2.05,2.20),-2.0,8.8,lid=.6,seat=(.7,1.25,.48)),
 'siege_ram':FH('Siege Ram',(7.7,6.4,7.0),(6.4,4.9,5.8,3.4),(6.1,2.9,6.4,1.75),(5.2,3.65,2.5,7.55),(6.4,1.65,2.8,1.9,2.05,2.3),-2.3,6.9,lid=.46,seat=(.7,1.14,.47)),
 'abyssal_angler':FH('Abyssal Angler',(7.3,4.5,6.5),(6.6,3.15,6.9,4.4),(7.0,3.0,7.1,3.4),(5.4,2.6,3.3,8.75),(6.2,1.7,3.8,2.05,2.15,2.55),-2.4,30.,fleshy=True,lid=.78,seat=(.6,.9,.50)),
 'triceratops':FH('Triceratops Sentinel',(6.45,5.0,6.8),(4.6,3.3,5.85,4.1),(4.8,2.4,6.2,2.2),(3.4,2.7,3.3,8.6),(5.2,1.55,3.0,1.75,1.95,2.25),-2.1,7.6,hook=1.8,lid=.58,seat=(.75,1.2,.47)),
 'dread_vulture':FH('Dread Vulture',(5.45,4.7,6.15),(3.35,2.85,6.85,4.4),(3.55,1.65,6.7,2.5),(2.45,3.2,4.25,9.25),(4.4,1.55,2.8,1.6,1.95,2.1),-1.9,5.8,hook=4.5,lid=.47,seat=(.8,1.05,.48)),
 'infernal_oni':FH('Infernal Oni',(7.0,5.65,6.4),(5.75,4.1,5.8,3.4),(6.65,3.4,6.6,2.3),(4.9,3.2,2.7,7.45),(5.8,1.65,3.0,1.95,2.1,2.3),-2.65,6.7,lid=.43,seat=(.85,1.15,.47)),
 'astral_manta':FH('Astral Manta',(7.45,3.8,6.7),(4.6,2.55,7.65,4.1),(5.25,1.6,7.1,2.8),(2.9,1.7,3.6,9.35),(6.05,1.6,3.25,1.9,1.95,2.3),-1.6,30.,fleshy=True,lid=.72,seat=(.35,.95,.52)),
 'ancient_skull':FH('Ancient Skull',(6.5,5.2,6.7),(4.8,3.4,5.9,3.6),(4.8,2.0,6.25,2.5),(3.5,2.5,3.1,8.25),(5.25,1.65,3.05,1.8,2.1,2.4),-2.15,7.0,lid=.45,seat=(.65,1.15,.49)),
}
# Feature colors are neutral-to-contrasting, with bones, horns and crystal initially
# demonstrating distinct surfaces. Any chosen skin family can unify them later.
FINISH={
 'horn':'30231b 63503a 937755 c2ad7f e0cf9f f1e2bf fff3cf',
 'dark_horn':'181a20 34343b 54505a 746a6a 96867e b8a99b e5d0b8',
 'plate':'24251e 4a5040 6b7159 8f9272 b7b58c d7d4ad f1eace',
 'bone':'2e2927 695c50 998978 c7b69c e6d6b6 f8ecd0 fff6de',
 'crystal':'241a39 432c64 684697 9567c9 c99ce8 e9c7ff fff3ff',
 'lure':'304049 416973 6caaa9 9de3d8 bff5df e5ffed f8fff1',
 'fin':'1c2a2d 355354 4d7976 73a8a0 a5cebc d4ebd0 eff9e3',
}
def build_fantasy_design(f,E,C):
    key=f['title']
    # All features are genuine SDF primitives on the already articulated head/jaw.
    # Returning the primitive lets the finish follow its ownership, not screen-space pixels.
    def sphere(c,r,finish=None,own='head',blend=.6):
        p=E(c,r,own=own,grp=1 if finish else 0,blend=blend)
        if finish:p['head_finish']=finish
    def cone(a,b,r1,r2,finish=None,own='head',blend=.45):
        p=C(a,b,r1,r2,own=own,grp=1 if finish else 0,blend=blend)
        if finish:p['head_finish']=finish
    def path(points,radii,finish=None,own='head',blend=.38):
        # Contiguous tapered capsules; one solid at every bend, no orphaned tips.
        for a,b,r1,r2 in zip(points,points[1:],radii,radii[1:]):cone(a,b,r1,r2,finish,own,blend)
    if key=='Imperial Dragon':
        for s in (-1,1):
            # Long, outward swept dragon horns on the rear crown, independent of the eye seat.
            path([(s*3.5,3.6,-3.9),(s*5.7,6.2,-6.9),(s*6.6,9.5,-9.2),(s*6.5,11.5,-12.0)],[2.5,2.,1.35,.72],'horn')
            cone((s*4.1,-.8,-3.0),(s*6.7,-.45,-7.7),2.0,.75,'dark_horn')
            # Narrow brow ridges on the cranium, kept clear of eye centers.
            cone((s*2.2,4.45,-2.0),(s*2.9,3.8,4.6),1.32,.9,'plate')
        cone((0,3.2,7.6),(0,5.0,9.5),1.45,.65,'horn')
    elif key=='Siege Ram':
        sphere((0,3.9,1.0),(5.7,2.7,5.2),'plate')
        for s in (-1,1):
            path([(s*5.1,3.1,-3.0),(s*8.1,5.0,-4.5),(s*10.,3.8,-3.0),(s*10.,.2,-1.7),(s*8.7,-2.5,1.1),(s*7.5,-1.5,4.5)],
                 [2.6,2.45,2.25,1.85,1.4,.8],'horn')
            cone((s*4.0,-1.4,5.6),(s*5.1,-1.1,7.3),1.5,.9,'plate')
    elif key=='Abyssal Angler':
        # An anchored fishing-lure organ, not a floating particle.
        path([(0,3.2,2.2),(0,7.0,2.6),(0,9.0,6.4),(0,7.5,10.25)],[1.65,1.2,.95,.85],None)
        sphere((0,7.2,11.1),(2.05,2.0,2.05),'lure')
        for s in (-1,1):
            cone((s*4.7,-3.3,7.0),(s*4.4,-.1,8.8),1.4,.72,'bone','jaw')
            cone((s*5.2,-2.95,3.5),(s*5.2,-.15,4.6),1.15,.70,'bone','jaw')
            cone((s*3.1,-.9,9.0),(s*3.1,-3.5,9.7),1.08,.65,'bone')
            sphere((s*6.2,-.75,-2.5),(2.1,1.9,3.8),None)
    elif key=='Triceratops Sentinel':
        # Distinct low nose, two forehead horns and an armored temple collar.
        sphere((0,3.35,-4.8),(7.9,5.25,2.6),'plate')
        for s in (-1,1):
            sphere((s*6.2,2.05,-5.2),(2.9,4.4,2.1),'plate')
            path([(s*3.2,4.5,2.25),(s*3.8,7.0,4.2),(s*4.2,9.35,6.5)],[1.8,1.5,.72],'horn')
            cone((s*6.2,4.2,-5.1),(s*8.5,7.4,-6.0),1.65,.75,'horn')
            cone((s*6.9,1.25,-5.8),(s*9.2,3.2,-6.8),1.45,.73,'horn')
        path([(0,2.1,7.1),(0,4.7,9.0),(0,5.65,10.5)],[1.8,1.25,.72],'horn')
        cone((0,7.1,-5.4),(0,9.6,-6.8),1.8,.75,'horn')
    elif key=='Dread Vulture':
        # A raked, down-curved beak is the primary silhouette, not horns.
        for s in (-1,1):
            path([(s*2.25,3.6,-2.2),(s*3.2,6.0,-5.5),(s*3.4,6.8,-9.1)],[2.1,1.35,.72],'dark_horn')
            cone((s*3.1,.6,-4.0),(s*5.2,-.45,-6.8),1.9,.73,'plate')
        cone((0,2.95,3.2),(0,3.25,8.65),1.55,.82,'plate')
    elif key=='Infernal Oni':
        for s in (-1,1):
            path([(s*4.15,4.0,-2.2),(s*5.9,6.5,-2.5),(s*6.15,9.3,-.7)],[2.7,1.92,.78],'dark_horn')
            sphere((s*5.2,-1.6,-.8),(2.25,2.3,3.1),None)
            path([(s*5.0,-3.9,5.4),(s*5.7,-1.6,7.1),(s*5.4,.7,8.4)],[1.8,1.45,.72],'bone','jaw')
        sphere((0,3.5,-.6),(4.4,2.25,5.1),'plate')
        cone((0,4.8,-1.9),(0,7.6,-3.1),1.70,.74,'dark_horn')
    elif key=='Astral Manta':
        # Two wide membrane-like swept fins, joined at cheek level rather than
        # hanging from a horn; broad low head stays distinctive from above/side.
        for s in (-1,1):
            sphere((s*7.0,.9,-2.7),(4.3,1.35,4.7),'fin',blend=.8)
            path([(s*6.3,1.25,-2.8),(s*9.8,2.2,-5.1),(s*12.6,4.5,-8.0)],[2.15,1.65,.75],'fin')
            cone((s*6.2,-.75,-2.9),(s*9.25,-1.2,-6.25),1.7,.75,'fin')
        cone((0,2.9,-4.0),(0,5.4,-7.1),1.75,.75,'fin')
        cone((0,1.9,7.1),(0,3.2,9.8),1.35,.7,'fin')
    elif key=='Ancient Skull':
        # Oversized cheek plates and nasal bridge suggest bony anatomy. Real
        # socket-seated eyes remain selectable; no artificial hole painted over them.
        for s in (-1,1):
            path([(s*4.2,-1.0,4.0),(s*6.15,-.8,.2),(s*6.2,.7,-3.6)],[1.8,2.0,1.5],'bone')
            sphere((s*4.0,3.0,-1.6),(2.1,1.55,4.25),'bone')
            for z in (5.0,7.5,9.0):
                cone((s*3.1,-1.25,z),(s*3.2,-3.25,z+.15),.98,.65,'bone')
            cone((s*4.25,4.2,-4.3),(s*5.1,6.8,-7.5),1.7,.72,'bone')
        sphere((0,2.2,5.8),(2.3,1.8,4.4),'bone')

def paint_fantasy_head(c,p,model):
    if not (model.get('face') or {}).get('fantasy'):return p
    from .paint import ramp,tones
    from .materials import skins,GEMS,gem_body_tones
    tags=np.array([v.get('head_finish','') for v in model['prims']]+[''])
    finish=tags[np.clip(c['pid'],-1,len(tags)-1)]
    mask=c['cov']&np.isin(p['owner'],('head','jaw'))
    ink=c['border']|c['crease'];skin=model['spec'].skin_material
    if model['face']['title']=='Ancient Skull' and not skin:
        pal=ramp(FINISH['bone']);t=tones(c['light']);base=mask&(finish=='')
        p['rgb'][base]=pal[t[base]];p['rgb'][base&ink]=pal[0]
    for k,color in FINISH.items():
        m=mask&(finish==k)
        if not m.any():continue
        # Default anatomy colors show the constructed surfaces. Optional skin
        # material unifies solid head anatomy (lure remains a special organ).
        if skin and k!='lure':
            pal=ramp(skins[skin][0]); t=gem_body_tones(c,p) if skin in GEMS else tones(c['light'])
            t=np.clip(t+(1 if k in ('horn','bone','crystal') else -1 if k=='dark_horn' else 0),1,len(pal)-1)
        else:
            pal=ramp(color);t=tones(c['light'])
            if k=='crystal':
                t=gem_body_tones(c,p)
            elif k=='lure':t=np.minimum(t+1,len(pal)-1)
        p['rgb'][m]=pal[t[m]];p['rgb'][m&ink]=pal[0]
    return p

