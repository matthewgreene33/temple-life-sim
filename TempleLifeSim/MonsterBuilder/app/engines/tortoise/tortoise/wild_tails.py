"""Supernatural Great Tortoise tail anatomy, built from actual SDF solids.

All components are owned by the existing tail layer, in body or arc frames.
Finishes are local opt-in accents, not changes to other materials/creatures.
"""
import numpy as np
from .tail_data import Tail

WILD_TAILS = {
    'scorpion_arch': Tail('Scorpion Arch', ((0,-3,-27),(0,-5,-37),(3,-4,-48),(9,4,-65),(13,17,-75),(12,28,-71),(9,31,-62),(8,26,-59)),(5.0,4.8,4.6,4.2,3.9,3.5,3.0,2.0),'scorpion_arch'),
    'hellfork': Tail('Hellfork', ((0,-3,-27),(0,-5,-37),(2,-5,-49),(5,-1,-60),(6,4,-70)),(5.2,4.7,4.0,3.8,3.0),'hellfork'),
    'meteor_mace': Tail('Meteor Mace', ((0,-3,-27),(0,-5,-37),(1,-4,-49),(5,0,-60),(8,7,-70)),(5.4,5.0,4.8,4.7,5.0),'meteor_mace'),
    'moon_reaper': Tail('Moon Reaper', ((0,-3,-27),(0,-5,-37),(4,-4,-48),(9,0,-60),(10,9,-68)),(5.,4.5,4.0,3.6,2.8),'moon_reaper'),
    'dragon_spade': Tail('Dragon Spade', ((0,-3,-27),(0,-5,-38),(4,-4,-49),(6,1,-60),(9,8,-70)),(5.,4.5,4.0,3.2,2.6),'dragon_spade'),
    'crystal_bloom': Tail('Crystal Bloom', ((0,-3,-27),(0,-5,-37),(4,-4,-49),(8,0,-60),(9,6,-70)),(5.,4.7,4.4,4.0,3.7),'crystal_bloom'),
    'hydra_tail': Tail('Hydra Tail', ((0,-3,-27),(0,-5,-37),(3,-4,-47),(8,0,-58),(11,9,-66),(10,19,-67),(9,22,-76)),(5.2,4.7,4.2,3.9,3.6,3.4,3.2),'hydra_tail'),
    'hellfire_torch': Tail('Hellfire Torch', ((0,-3,-27),(0,-5,-37),(4,-2,-48),(7,3,-59),(9,8,-69)),(5.,4.8,4.5,4.0,3.1),'hellfire_torch'),
    'spirit_wisp': Tail('Spirit Wisp', ((0,-3,-27),(0,-5,-37),(3,-3,-48),(9,3,-60),(15,12,-69),(18,23,-66),(15,31,-55)),(5.,4.6,4.2,3.8,3.2,2.3,1.2),'spirit_wisp'),
    'briar_crown': Tail('Briar Crown', ((0,-3,-27),(0,-5,-37),(3,-4,-48),(7,0,-58),(10,7,-67),(13,10,-74)),(5.4,4.8,4.4,4.0,3.1,2.5),'briar_crown'),
}
FINISHES = {
    'carapace':'18131b 352735 534252 725366 967785 c4a6a0 e5c9c0',
    'venom':'231523 522139 7a2845 b84359 e66b70 ffb2a1 ffe1b4',
    'obsidian':'151419 34313e 4c4857 68636f 938789 beafa9 e9d9be',
    'brass':'251e1b 544032 976c3f c99448 ebbe65 f5df9b fff1bb',
    'silver':'18202c 38465b 677d91 9cadb8 d0dce2 e9fafc ffffff',
    'dragon':'29131c 5b242a 8f3332 c24c42 e88064 ffba87 ffe5a8',
    'amethyst':'1e1932 382752 633f91 9864cc c590ec e5c4ff fdf1ff',
    'cyan_crystal':'132c3b 214f65 3485a1 61bfce 9be0eb caf9f2 f6ffff',
    'serpent_eye':'2b1919 582e15 b66b24 e4b44a f8e69a fff9ce ffffff',
    'ember':'2b1720 633028 b34626 e87829 fbbd43 ffe17c fff4b8',
    'flame':'672427 b64029 e66d2a ffad39 ffe066 fff3b4 fffff0',
    'spirit':'1c2543 374367 526ead 6badd3 a2e2ea d4f6f2 f7fffa',
    'briar':'231b1b 483225 765137 9c714b c89d64 e5c99d f5e3b8',
    'leaf':'182b22 344b2b 54703e 79a34e acce69 d9ea9c f1f4cb',
}
def attach_wild(T,body,frames,add,catmull,seg,V):
    key=T.tail_profile
    tipframe=None; tip_scale=.60+.40*T.tail_length
    P,rr=catmull([body.at(p) for p in T.tail],T.trad,3)
    # All wild additions inherit the tail's one owner; explicit finishing is stored per solid.
    def E(f,c,r,finish=None,blend=.45,rot=None):
        if f is tipframe: c=np.asarray(c)*tip_scale; r=np.asarray(r)*tip_scale
        p=add('tail',f,0,c,r,grp=1 if finish else 0,blend=blend,rot=rot)
        p['tail_socket']=False
        if finish: p['tail_finish']=finish
    def C(f,a,b,r1,r2,finish=None,blend=.55):
        if f is tipframe: a=np.asarray(a)*tip_scale; b=np.asarray(b)*tip_scale; r1*=tip_scale; r2*=tip_scale
        p=add('tail',f,1,a,b,r1,r2,grp=1 if finish else 0,blend=blend,pat=1,amp=T.scale_amp*.6,size=T.scale*.8)
        p['tail_socket']=False
        if finish: p['tail_finish']=finish
        return p
    def branch(f,points,radii,finish=None,blade=False,depth=1.):
        # Continuous, tapered curved solids; blade plates are a continuous succession
        # of slender ellipsoids, aligned to their local curves and narrow across the edge.
        Q,rs=catmull([f.at(np.asarray(p)*tip_scale) for p in points],np.asarray(radii)*tip_scale,4)
        for i in range(len(Q)-1):
            d=Q[i+1]-Q[i]; ref=body.R[:,1]
            if abs(np.dot(d/np.linalg.norm(d),ref))>.96: ref=body.R[:,2]
            F=seg(Q[i],Q[i+1],ref); L=np.linalg.norm(d); r=(rs[i]+rs[i+1])*.5
            if blade:
                E(F,(0,0,L*.5),(max(.75,r*depth),r,L*.6+r*.65),finish,.32)
                # Continuous thin spine at the cutting edge.
                C(F,(0,0,0),(0,0,L),max(.72,rs[i]*depth),max(.65,rs[i+1]*depth),finish,.35)
            else:C(F,(0,0,0),(0,0,L),rs[i],rs[i+1],finish,.40)
    for i in range(len(P)-1):
        d=P[i+1]-P[i]; ref=body.R[:,1]
        if abs(np.dot(d/np.linalg.norm(d),ref))>.96:ref=body.R[:,2]
        f=seg(P[i],P[i+1],ref);frames[f'tail{i}']=f;L=float(np.linalg.norm(d));r0,r1=rr[i],rr[i+1];r=(r0+r1)*.5
        finish=None
        if i>=3 and key in ('scorpion_arch','meteor_mace'): finish='carapace' if key=='scorpion_arch' else 'obsidian'
        if i>=5 and key=='spirit_wisp':finish='spirit'
        if i>=5 and key=='hellfire_torch':finish='ember'
        if i>=4 and key=='briar_crown':finish='briar'
        p=C(f,(0,0,0),(0,0,L),r0,r1,finish,.75)
        p['tail_socket']=i<8
        if i>=4 and i%2==0:
            if key=='scorpion_arch':
                E(f,(0,r*.38,L*.7),(r*1.08,r*.96,L*.67+r*.62),'carapace',.30)
                for sg in (-1,1):
                    C(f,(sg*r*.65,0,L*.4),(sg*r*1.2,r*.55,L*.9),r*.38,.65,'venom',.25)
            elif key in ('moon_reaper','dragon_spade','hellfork','crystal_bloom'):
                C(f,(0,r*.5,L*.1),(0,r*1.42,L*.9),r*.53,.8,'carapace' if key!='crystal_bloom' else 'amethyst',.30)
            elif key=='meteor_mace':
                E(f,(0,r*.15,L*.3),(r*1.08,r*1.03,L*.7+r*.33),'brass',.28)
            elif key=='briar_crown' and i>=8:
                for sg in (-1,1):
                    C(f,(sg*r*.52,r*.45,L*.1),(sg*r*1.5,r*1.55,L*.9),r*.45,.68,'briar',.3)
    # Body-aligned terminal frame: components follow the last tail point
    # including its height correction and the rigid body pose.
    F=type(body)(body.R,P[-1]);frames['tail_tip']=F;tipframe=F
    if key=='scorpion_arch':
        E(F,(0,0,0),(4.4,4.1,5.5),'carapace')
        branch(F,[(0,0,1),(0,-2,5),(0,-6,7),(0,-11,7)], [3.1,2.7,1.8,.75],'venom')
    elif key=='hellfork':
        E(F,(0,0,0),(4.7,4.,5.),'carapace')
        for sg in (-1,1):
            branch(F,[(0,0,0),(sg*6,2,-5),(sg*10,8,-11),(sg*12,17,-13)], [3.5,3.1,2.1,.9],'venom')
        # Short central fang makes the fork read from behind as a three-prong silhouette.
        branch(F,[(0,0,-2),(0,3,-9),(0,9,-15)],[2.6,1.75,.8],'obsidian')
    elif key=='meteor_mace':
        E(F,(0,3,-4),(9.6,9.4,10.0),'obsidian',.8)
        # One big mace with asymmetrical surface facets and numerous actual spikes.
        for d in [(0,.95,.1),(.85,.38,.3),(-.85,.38,.3),(.75,.3,-.65),(-.75,.3,-.65),(0,.55,-.85),(0,.1,-1)]:
            dx,dy,dz=np.array(d)/np.linalg.norm(d); a=np.array([0,3,-4])+np.array([dx,dy,dz])*7.0;b=np.array([0,3,-4])+np.array([dx,dy,dz])*14.5
            C(F,a,b,3.2,.85,'brass',.32)
    elif key=='moon_reaper':
        E(F,(0,0,0),(3.5,4.5,4.6),'obsidian')
        branch(F,[(0,0,0),(0,5,-5),(0,14,-8),(0,24,-4),(0,30,5),(0,26,16)],[3.7,5.2,5.8,4.5,3.0,.9],'silver',blade=True,depth=.34)
        # Distinct dark heel, high bright cutting sweep.
        branch(F,[(0,1,-1),(0,7,-7),(0,16,-11)],[2.4,2.5,1.15],'obsidian')
    elif key=='dragon_spade':
        E(F,(0,0,0),(3.3,4,5.2),'dragon')
        branch(F,[(0,0,1),(0,3,-5),(0,3,-11),(0,1,-20)],[3.2,7.0,5.0,.95],'dragon',blade=True,depth=.39)
        for sg in (-1,1):
            branch(F,[(0,2,-5),(sg*3,5,-1),(sg*5,10,4)],[3.2,2.4,.75],'dragon')
        branch(F,[(0,2,-7),(0,9,-7),(0,15,-1)],[2.7,1.9,.8],'obsidian')
    elif key=='crystal_bloom':
        E(F,(0,1,-2),(6.5,5.5,6.0),'amethyst')
        for x,y,z,r in [(2,18,-15,4.3),(-10,12,-8,3.7),(10,9,-9,3.9),(4,5,-22,3.5),(-4,4,-15,3.2)]:
            C(F,(x*.12,1,-2),(x*.72,y*.68,z*.72),r,r*.80,'amethyst' if x<4 else 'cyan_crystal',.22)
            C(F,(x*.72,y*.68,z*.72),(x,y,z),r*.80,.9,'amethyst' if x<4 else 'cyan_crystal',.18)
    elif key=='hydra_tail':
        # The secondary head is not the creature's primary eye/jaw layer.
        E(F,(0,2,-4),(6.0,5.8,8.3),'carapace',.7)
        C(F,(0,1,-3),(0,1,-13),4.9,4.0,None,.55)
        E(F,(0,-1.7,-11),(4.5,2.0,5.6),'carapace',.4)
        for sg in (-1,1):
            E(F,(sg*5.0,3.6,-6.0),(1.8,1.85,2.1),'serpent_eye',.15)
            C(F,(sg*2.8,4,-2),(sg*4.1,9,2),1.8,.72,'venom',.25)
            C(F,(sg*2.8,-.9,-13),(sg*2.8,-4.3,-12.5),1.35,.62,'silver',.18)
        C(F,(0,0,-16),(0,.2,-19),1.35,.95,'venom',.25)
    elif key=='hellfire_torch':
        E(F,(0,2,-3),(7.,8.2,8.0),'ember',.6)
        for pts,rs in [
            ([(0,2,-2),(2,11,-7),(5,20,-13),(4,28,-16)],[5.5,5.,3.0,.85]),
            ([(1,2,-5),(7,6,-13),(9,15,-21)],[4.8,3.2,.85]),
            ([(-2,1,-4),(-6,8,-9),(-8,20,-7)],[4.6,3.1,.85]),
            ([(0,1,-5),(1,2,-13),(0,8,-24)],[4.8,3.0,.8])]:
            branch(F,pts,rs,'flame')
    elif key=='spirit_wisp':
        branch(F,[(0,0,0),(0,4,2),(-2,7,8),(-4,4,12),(-7,-1,15)],[2.3,2.6,2.5,1.8,.8],'spirit')
        # Curl a shorter side tendril from the rising arc, never a detached particle.
        Q=type(body)(body.R,P[max(0,len(P)-7)])
        branch(Q,[(0,0,0),(-4,5,-1),(-9,12,3),(-13,12,10)],[2.8,2.65,1.8,.75],'spirit')
    elif key=='briar_crown':
        E(F,(0,2,-3),(4.7,4.7,6.2),'briar',.65)
        for sg in (-1,1):
            branch(F,[(0,0,-1),(sg*6,6,-4),(sg*10,13,-1),(sg*9,17,5)],[3.1,2.5,1.7,.8],'briar')
            # Unmistakable leaf-shaped terminal growth is attached, not a loose effect.
            E(F,(sg*7,11,-1),(3.4,2.0,5.3),'leaf',.25)
            C(F,(sg*3,3,-3),(sg*7,4,-10),2.,.8,'briar',.25)
        branch(F,[(0,1,-3),(0,6,-12),(1,17,-15),(3,24,-11)],[3.2,2.6,1.6,.85],'briar')
        E(F,(1,13,-14),(3.8,2.3,5.2),'leaf',.26)

def paint_wild_tail(c, p, model):
    """Tail-exclusive pigments; normals and silhouette still come from SDF capture."""
    if model['spec'].tail_profile not in WILD_TAILS:return p
    from .paint import ramp,tones
    names=np.array([v.get('tail_finish','') for v in model['prims']]+[''])
    which=names[np.clip(c['pid'],-1,len(names)-1)]
    cov=c['cov']&(p['owner']=='tail')
    ink=c['border']|c['crease']
    for k,colors in FINISHES.items():
        m=cov&(which==k)
        if not m.any():continue
        pal=ramp(colors)
        t=tones(c['light'])
        if k in ('amethyst','cyan_crystal','silver','obsidian'):
            x,y,z=np.moveaxis(c['loc'],-1,0);sector=np.floor((np.arctan2(y,x)+np.pi)*4/np.pi)
            f=np.cos((sector+.5)*np.pi/4-1.1)
            t=np.clip(np.floor(2.5+3.1*(c['light']-.38)+1.2*f).astype(int),1,5)
            t[(f>.62)&(c['light']>.72)]=6
        elif k=='ember':
            t=np.clip(t,1,5)
        elif k=='flame':
            t=np.clip(t+np.where(c['light']>.84,1,0),1,6)
        elif k=='spirit':
            t=np.clip(t,1,5)
        p['rgb'][m]=pal[t[m]]
        p['rgb'][m&ink]=pal[0]
        if k=='serpent_eye':
            # A bead eye with crisp vertical slit, rendered only on the eye solid.
            x,y,z=np.moveaxis(c['loc'],-1,0)
            slit=m&~ink&(np.abs(z)<.53)
            p['rgb'][slit]=pal[0]
    return p
