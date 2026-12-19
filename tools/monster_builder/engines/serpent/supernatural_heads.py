"""Independent supernatural cranial review candidates, on the existing skull socket.
No changed neck/body radius, spine or foundational animation. Local head coordinates
are the original engine's; the jaw uses its existing bilateral hinge.
"""
import numpy as np

NAMES={'crown_guardian':'Crowned Guardian','river_drake':'River Drake',
       'abyssal_oracle':'Abyssal Oracle','ossuary':'Ossuary Skull'}
# x, y, z eye centers, radii. Positional eye styles remain interchangeable.
EYES={
 'crown_guardian':(5.30,1.18,4.20,1.55,1.38,1.85),
 'river_drake':(4.70,1.65,4.65,1.40,1.45,1.90),
 'abyssal_oracle':(7.05,.78,3.70,1.62,1.48,2.25),
 'ossuary':(4.43,1.25,3.78,1.41,1.33,1.68),
}
# Snout length and lip height anchor mouth ornaments to the actual maxilla.
MOUTHS={'crown_guardian':(10.9,-1.25,8.0,2.8),
        'river_drake':(13.2,-1.34,10.1,2.15),
        'abyssal_oracle':(10.9,-1.55,8.3,3.25),
        'ossuary':(11.1,-1.27,7.65,2.25)}
def rot_x(a):
    a=np.deg2rad(a);c,s=np.cos(a),np.sin(a)
    return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def rot_z(a):
    a=np.deg2rad(a);c,s=np.cos(a),np.sin(a)
    return np.array([[c,-s,0],[s,c,0],[0,0,1]])

def build(kind,ell,cone,M,gape):
    def skull(p,r,b=.60,basis=None):
        return ell(p,r,'head',b,None if basis is None else M@basis)
    def spike(a,b,ra,rb=.10,blend=.22):
        return cone(a,b,ra,rb,'head',blend,local=True)
    # Same buried attach volume at the socket across all four heads.
    skull((0,.10,-.70),(5.62,2.98,5.0),.72)
    hinge=np.array([0.,-1.7,-2.0]);J=rot_x(gape)
    def jaw(p,r,blend=.3):
        return ell(hinge+J@(np.array(p)-hinge),r,'jaw',blend,M@J)
    def jaw_spike(a,b,ra,rb,bblend=.22):
        return cone(hinge+J@(np.asarray(a)-hinge),hinge+J@(np.asarray(b)-hinge),ra,rb,'jaw',bblend,local=True)
    if kind=='crown_guardian':
        # Wide armored maxilla and a four-point cranial coronet. The rear
        # points rise from the skull instead of extending into the neck.
        skull((0,.65,3.0),(5.75,3.40,5.75),.7)
        skull((0,-.05,8.05),(4.52,2.30,3.75),.54)
        skull((0,2.55,6.4),(1.8,1.1,3.5),.44)
        for sg in (-1,1):
            skull((sg*4.45,.52,.30),(2.40,2.62,4.40),.65)
            skull((sg*4.68,2.52,4.10),(1.7,.90,3.45),.50,rot_z(sg*12))
            a=(sg*3.55,2.10,-1.2);b=(sg*5.1,7.1,-2.25);c=(sg*6.4,10.7,-3.7)
            spike(a,b,2.30,1.45,.40);spike(b,c,1.48,.12,.25)
            spike((sg*1.85,2.93,1.60),(sg*2.45,7.3,.90),1.60,.15,.30)
        spike((0,2.8,4.7),(0,8.4,3.3),1.9,.15,.25)
        jaw((0,-2.12,.05),(5.12,1.70,4.85),.42)
        jaw((0,-1.97,7.25),(4.10,1.33,4.10),.32)
    elif kind=='river_drake':
        # Longer, narrower dragon mouth with blunt squared nose, cheek fins,
        # backward sweeping antler-shaped skull processes and dewlap whiskers.
        skull((0,.75,2.45),(4.85,3.10,5.2),.72)
        skull((0,-.05,7.60),(3.38,2.05,5.4),.60)
        skull((0,-.20,11.55),(2.85,1.72,2.7),.45)
        skull((0,1.62,9.4),(1.3,.76,3.55),.38)
        for sg in (-1,1):
            skull((sg*3.5,.8,1.5),(2.15,2.6,3.75),.50)
            skull((sg*4.0,2.48,4.0),(1.55,.9,3.2),.48,rot_z(sg*10))
            spike((sg*3.0,2.6,-.25),(sg*4.45,7.25,-2.20),1.60,1.0,.30)
            spike((sg*4.45,7.25,-2.20),(sg*5.7,10.2,-4.1),1.0,.12,.25)
            spike((sg*4.46,7.20,-2.2),(sg*6.8,8.4,-.65),.78,.12,.20)
            # Triangular cheek fins contiguous with the bony cheek.
            spike((sg*3.65,.42,.5),(sg*8.2,1.6,-1.5),1.75,.15,.34)
            spike((sg*3.75,-.6,1.3),(sg*6.9,-1.5,-.9),1.43,.12,.30)
            # Short jaw barbels, hinged with the jaw.
            jaw_spike((sg*2.1,-2.0,8.95),(sg*3.9,-4.7,11.55),.66,.10,.12)
        jaw((0,-2.02,.4),(4.55,1.40,4.5),.34)
        jaw((0,-1.92,8.3),(3.00,1.09,5.35),.26)
    elif kind=='abyssal_oracle':
        # Hammer-like leviathan skull, horizontal wing-shaped cheek bones,
        # pointed front beak and paired short fin crests. Not a second hood.
        skull((0,.12,3.65),(6.65,2.70,4.85),.75)
        skull((0,-.29,7.95),(5.35,1.85,3.80),.56)
        skull((0,-.48,10.10),(2.32,1.30,2.15),.42)
        for sg in (-1,1):
            skull((sg*5.6,.36,3.1),(2.75,1.83,3.75),.66)
            skull((sg*6.30,1.78,3.40),(1.42,.77,2.7),.52)
            spike((sg*4.20,.04,.6),(sg*10.15,1.0,-1.85),2.0,.15,.34)
            spike((sg*4.35,1.25,.5),(sg*7.15,6.20,-1.45),1.8,.12,.32)
            spike((sg*2.70,1.50,1.10),(sg*3.8,5.25,.55),1.6,.15,.28)
        # Broad center crest scooping forward.
        spike((0,1.65,1.2),(0,6.6,2.05),1.7,.12,.30)
        jaw((0,-2.18,1.35),(6.1,1.26,4.52),.34)
        jaw((0,-1.98,7.2),(4.7,1.20,4.1),.28)
    elif kind=='ossuary':
        # Broad cranial bone, a recessed eye bounded by a brow and cheek arch,
        # and a long tapered nasal bone. Keep the back buried in the shared socket.
        skull((0,.80,1.5),(5.24,3.35,4.85),.64)
        skull((0,.10,5.45),(3.80,2.08,4.80),.60)
        skull((0,-.25,9.10),(2.82,1.35,2.52),.52)
        skull((0,1.52,6.30),(1.25,.60,3.36),.38)
        for sg in (-1,1):
            skull((sg*3.98,-.64,1.70),(1.82,1.36,3.75),.52)
            # Continuous zygomatic arch instead of isolated projecting tusks.
            skull((sg*4.15,-.30,4.32),(1.20,.85,2.75),.36,rot_z(sg*10))
            skull((sg*3.98,2.53,3.15),(1.64,.88,2.78),.52,rot_z(sg*14))
            # Short, rear-swept temple process; less angular than the guardian.
            spike((sg*3.72,2.06,-.70),(sg*6.12,3.84,-2.5),1.78,.18,.44)
        # Low center ridge, not a third detached horn.
        skull((0,2.85,.10),(1.30,1.05,2.18),.48)
        jaw((0,-2.04,.20),(4.45,1.16,4.35),.36)
        jaw((0,-1.98,6.75),(3.04,.83,4.47),.28)
    x,y,z,rx,ry,rz=EYES[kind]
    return [(np.array([sg*x,y,z]),np.array([rx,ry,rz])) for sg in (-1,1)]

def pigment(kind,owner,x,y,z,head,gape):
    length,lip,fang,wide=MOUTHS[kind]
    seam=head&(owner=='head')&(z>-.35)&(np.abs(y-(lip-.019*(z-3)))<.32)&((np.abs(x)>1.8)|(z>length-2.2))
    nostril=head&(owner=='head')&(((np.abs(x)-wide*.77)/.70)**2+((y-.45)/.52)**2+((z-(length-1.20))/1.20)**2<1)
    if kind=='ossuary':
        # Contiguous socket shadow on the skull's lateral bone, not a decal
        # on the eyeball or neck. Twin nasal pits sit just behind the tip.
        orbit=((y-1.14)/1.86)**2+((z-3.78)/2.48)**2
        nostril|=head&(owner=='head')&(np.abs(x)>3.36)&(orbit<1.0)
        nostril|=head&(owner=='head')&(((np.abs(x)-.85)/.59)**2+((y-.91)/.54)**2+((z-9.36)/1.05)**2<1.)
        # Small maxillary sutures break up the lip at native scale.
        tooth_slot=(np.abs(np.mod(z-5.55,1.65)-.825)<.13)
        seam|=head&(owner=='head')&(z>5.8)&(z<9.7)&(np.abs(x)>1.9)&(y>-1.45)&(y<-.63)&tooth_slot
    return seam,nostril
