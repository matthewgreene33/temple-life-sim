"""Natural Chitin art candidates. Rest-space pigmentation over the original
five-tone SDF lighting. No texture images, geometry changes or random rolls.
All names are aesthetic studies, not exact species identifications.
"""
import numpy as np

def ramp(text):
    c=text.split(); assert len(c)==7
    return np.array([(0,0,0)]+[tuple(bytes.fromhex(x)) for x in c],np.uint8)

# Palette 0 is dominant hide; 1 and 2 are secondary natural pigments.
PALETTES={
 'grass_green': (
    ramp('24351b 426c2b 5b8839 76a448 94bd5d b3d47a c3df91'),
    ramp('24351b 617e3d 81994c 9db45d b6c776 cdd99a d7e1ac'),
    ramp('24351b 365723 496b2b 648638 819e46 9db35d afc67a')),
 'olive': (
    ramp('302e19 51532a 68683a 80804a 96985d aeb176 c1c38b'),
    ramp('302e19 69603b 83794a 9c925d b6aa73 cbc08c d5caa0'),
    ramp('302e19 43442a 595b37 717148 87885a 9e9f71 afb18a')),
 'dry_grass': (
    ramp('392e21 79613e 947b51 af9867 c6b17d ddc994 e9d8ad'),
    ramp('392e21 586039 757c45 929553 aeb16c c6c68c d5d4a6'),
    ramp('392e21 675238 826b46 9e8558 b59d6d cdb688 ddc6a0')),
 'woodland': (
    ramp('302921 61583c 7a7051 958761 ae9f77 c4b991 d3c7a3'),
    ramp('302921 4b5634 646d43 7d8555 969b6c b1b58a c2c5a0'),
    ramp('302921 51453a 695b4e 807263 9c8e7c b5a99a c7bbac')),
 'dead_leaf': (
    ramp('40271c 774328 945434 af6a3e c6814b d99c64 e8b981'),
    ramp('40271c 8a622f a07b3c b8924b cbaa61 dfc07e ead29c'),
    ramp('40271c 59362a 774733 925b40 aa724d c28a61 d29d76')),
 'bark': (
    ramp('2d2924 575049 6d6459 867b6d 9f9482 b9ad9c ccc1b2'),
    ramp('2d2924 624b38 7b624b 94795e ae9376 c4ad91 d4bea3'),
    ramp('2d2924 453f38 59534b 71695d 8b8174 a49b8d b9b1a3')),
 'lichen': (
    ramp('30362b 5a6051 747c68 8b927c a2aa91 bac2aa cdd4bd'),
    ramp('30362b 73784e 8f9567 a7af80 bec598 d1d7af e0e3c8'),
    ramp('30362b 4d5145 626856 7b806d 969c86 b0b6a0 c3c9b5')),
 'orchid': (
    ramp('54434b 998b8b b9acaa d4c9c5 e8e0db f6f0e9 fffbf6'),
    ramp('54434b 975064 b76a81 d7869d eca4b8 f5c3d1 fbe4e9'),
    ramp('54434b 58654b 71805c 8c9a71 a5b18a c1cba5 dbe2c5'),
    ramp('54434b a47d86 c29aa1 deb8bd edcdd1 f7e1e3 fff2f1')),
}
NAMES=tuple(PALETTES)

def paint(mat, tones, points, owner):
    """Choose broad, contiguous pigment patches in 3D rest coordinates.
    Outlines and the original indexed lighting are never altered."""
    x,y,z=points.T; ax=np.abs(x)
    # Smooth field: low-frequency overlapping organic lobes, not per-pixel noise.
    m=(np.sin(.31*x+.22*y+.33*z)+.7*np.sin(.54*z-.22*y+.4*np.sin(.30*x))+.45*np.cos(.49*y+.36*x-.22*z))
    fine=np.sin(.69*x+.33*y-.30*z+.65*np.sin(.44*z+.18*y))
    belly=(y<17.5)&(ax<8)&(z<1)
    p=np.zeros(len(tones),np.int8)
    if mat=='grass_green':
        p[belly|((owner=='body')&(ax<3.4)&(z>3)&(y<39))]=1
        p[(y<12)&(ax>10)]=2
    elif mat=='olive':
        p[belly]=1; p[(m<-.8)&(ax>5)]=2
    elif mat=='dry_grass':
        p[(owner=='body')&(ax<4.7)&(z<3)&(y>18)]=1
        p[(m<-.72)&(p==0)]=2
    elif mat=='woodland':
        p[m>.38]=1; p[m<-.6]=2
    elif mat=='dead_leaf':
        p[(m>.55)|belly]=1
        vein=np.abs(np.sin(.68*z+.36*ax+.18*y+.52*np.sin(.28*y)))
        p[(vein<.30)&(m<.85)]=2
    elif mat=='bark':
        streak=np.sin(.79*x+.29*z+.12*y+.5*np.sin(.37*z+.15*y))
        p[(streak>.30)&(m>-.85)]=1
        p[(streak<-.48)&(m<.8)]=2
    elif mat=='lichen':
        p[m>.5]=1; p[(m<-.67)&(fine<.55)]=2
    elif mat=='orchid':
        # Orchid-mantis pigmentation: white plates, petal-pink limbs and
        # pale articulations. These are rest-space masks, not extra geometry.
        if owner.startswith('arm'):
            # Pink on the expanded foreleg and blade; ivory proximal arm,
            # wrist and tip. A softer pink rim borders the coloured plates.
            pink=(z>17.5)&(y>22.5)&(y<39.1)
            blush=(z>15.5)&(y>21)&(y<40.8)
            p[blush]=3; p[pink]=1
        elif owner.startswith('body'):
            # Broad pink upper walking-leg segments, separated from ivory
            # at the hip/knee; softer pink lower-leg bands and abdomen tip.
            leg=ax>6.8
            p[leg&(y>14)&(y<26.0)]=3
            p[(ax>9.2)&(y>16)&(y<23.4)]=1
            p[leg&(y>5)&(y<11)]=3
            p[leg&(y>7)&(y<9.7)]=1
            p[(z<-24)&(ax<6.8)]=3
            p[(z<-28.0)&(ax<6.8)]=1
            # Small muted leaf-green stripe along the lower neck rim.
            p[(ax<5.0)&(ax>2.3)&(y>30.7)&(y<34.2)&(z>4.3)&(z<11.8)]=2
            p[(ax>2.2)&(ax<5.3)&(y>35)&(y<41)&(z>7)&(z<15)]=3
        elif owner=='head':
            p[(ax>4.0)&(y>44.0)]=3
        elif owner=='mandibles': p[:]=3
        elif owner=='antennae': p[y>58]=3
    return np.asarray(PALETTES[mat])[p,np.minimum(tones,7)]
