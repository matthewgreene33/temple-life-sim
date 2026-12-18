"""Independent paired natural eye styles. All pigments use head-local SDF hit coordinates."""
from dataclasses import dataclass
import numpy as np
@dataclass(frozen=True)
class Eye:
    title:str
    scale:tuple
    upper:float
    lower:float
    slope:float
    pupil:tuple
    colors:str
    ring:bool=False
    inset:float=0.
    iris_size:float=.95
    mode:str="natural"
EYES={
 'amber_round':Eye('Amber Round',(1.18,1.20,1.20),.65,-.75,.10,(.52,.55),'654018 ad792f dfb461'),
 'black_bead':Eye('Black Bead',(1.18,1.09,1.08),.78,-.80,.05,(.78,.82),'29221d 554036 8a6b52'),
 'wide_alert':Eye('Wide Alert',(1.23,1.49,1.22),.88,-.93,.04,(.43,.47),'574422 a58c48 e5d59a'),
 'hooded':Eye('Hooded Sage',(1.16,1.10,1.29),.40,-.69,.03,(.41,.46),'523d20 aa8043 d4aa61'),
 'predator':Eye('Predator Brow',(1.22,1.12,1.38),.65,-.66,.55,(.34,.45),'63301c cb7836 f3bb61'),
 'recessed':Eye('Recessed Dark',(1.03,.88,1.02),.45,-.57,.15,(.69,.70),'211e1a 514638 86715a',inset=.12),
 'olive':Eye('Olive Ring',(1.19,1.19,1.20),.67,-.77,.09,(.32,.36),'374220 82914f c5d483',True),
 'copper':Eye('Copper Ring',(1.19,1.19,1.20),.63,-.77,.10,(.32,.36),'623019 bd6331 e5a86c',True),
 'vertical':Eye('Reptilian Slit',(1.21,1.25,1.28),.58,-.79,.22,(.17,.72),'59461d c6a74b f7dc82'),
 'pale':Eye('Pale Gray',(1.18,1.22,1.18),.70,-.80,.05,(.39,.42),'46504a 9daaa0 dce0cd'),
}
# Supernatural eyes are independent presets, never replacing natural eyes.
# These use the same model-local sphere coordinates and native SDF geometry.
FANTASY_EYES={
 'infernal_ember':Eye('Infernal Ember',(1.22,1.24,1.30),.68,-.79,.24,(.21,.64),'4b0b16 d53f17 ffb13c',mode='ember'),
 'sapphire_prism':Eye('Sapphire Prism',(1.22,1.29,1.27),.76,-.82,.08,(.44,.44),'172951 235a9d 68d2f5',mode='prism'),
 'celestial_star':Eye('Celestial Star',(1.19,1.34,1.29),.79,-.87,.08,(.46,.46),'10182d 313a80 606eb0',mode='star'),
 'violet_spiral':Eye('Violet Spiral',(1.20,1.34,1.30),.79,-.86,.08,(.43,.43),'27183b 6434a4 b785f4',mode='spiral'),
 'heartless_void':Eye('Heartless Void',(1.05,1.11,1.16),.54,-.70,.20,(.70,.70),'080811 191127 32223f',mode='void'),
 'solar_eclipse':Eye('Solar Eclipse',(1.19,1.30,1.28),.77,-.85,.11,(.45,.45),'6a2220 e08329 ffd05c',mode='eclipse'),
 'lunar_crescent':Eye('Lunar Crescent',(1.17,1.26,1.25),.73,-.83,.09,(.38,.44),'172239 394d78 95bbcf',mode='moon'),
 'jade_dragon':Eye('Jade Dragon',(1.20,1.19,1.33),.66,-.73,.35,(.18,.71),'12382d 279b58 a4ec8d',mode='dragon'),
 'storm_glyph':Eye('Storm Glyph',(1.19,1.30,1.25),.76,-.83,.15,(.28,.70),'172b4b 2c77b1 6ce3ff',mode='storm'),
 'ancient_seal':Eye('Ancient Seal',(1.19,1.30,1.29),.76,-.83,.10,(.40,.44),'592a20 9f713c e7bc69',mode='seal'),
}
EYES.update(FANTASY_EYES)
# Head-specific offsets (forward and up) preserve each head's distinct proportions.
SEAT = {
 'Giant Tortoise':(.65,1.1,.47), 'Alligator Snapper':(.65,1.3,.43),
 'Chinese Bighead':(.7,1.2,.48), 'Mata Mata':(.35,.7,.51),
 'Pig Nose':(.65,.9,.49), 'Softshell':(.6,.75,.49),
 'Hawksbill':(.75,1.0,.48), 'Loggerhead':(.9,1.1,.48),
 'Snakehead':(.55,.6,.45),
}
def fitted_face(face,style):
    s=EYES[style]; f=dict(face); c,r=map(lambda x:np.array(x,float),face['eye'])
    up,forward,gaze_z=face.get("seat") or SEAT[face['title']]
    c[1]+=up;c[2]+=forward
    nr=r*np.asarray(s.scale)*np.array([1.,.98,1.])
    # Local skull cross section, then a small allowance for the blended skull/muzzle union.
    def cross(shape):
        (cx,cy,cz),(rx,ry,rz)=shape
        return cx+rx*max(0.,1-((c[1]-cy)/ry)**2-((c[2]-cz)/rz)**2)**.5
    surface=max(cross(face['skull']),cross(face['muzzle']))+.28
    c[0]=surface-.10*nr[0]-s.inset
    if face['title']=='Mata Mata':
        c[0]+=.22; nr*=1.10
    f['eye']=(tuple(c),tuple(nr))
    f['gaze']=(.80,.30,gaze_z+.08)
    return f

def shade(rgb,c,model,pal,tt,style,mask):
    s=EYES[style]; x,y,z=np.moveaxis(c['loc']/model['D'],-1,0); C,R=map(np.asarray,model['face']['eye']);sg=np.where(x>=0,1.,-1.)
    u=np.stack([(sg*x-C[0])/R[0],(y-C[1])/R[1],(z-C[2])/R[2]],-1);u/=np.maximum(np.linalg.norm(u,axis=-1,keepdims=True),1e-8)
    gaze=np.array(model['face']['gaze']);gaze/=np.linalg.norm(gaze);across=np.cross([0.,1.,0.],gaze);across/=np.linalg.norm(across);up=np.cross(gaze,across)
    a,b,front=u@across,u@up,u@gaze;upper=s.upper-s.slope*np.maximum(0,u[...,2]-.05)
    # Curved upper/lower eyelid aperture in the gaze plane; narrow corners.
    curve=np.sqrt(np.maximum(0.,1-(a*.97)**2)); upper=np.minimum(upper,s.upper*curve+.05); lower=s.lower*curve
    aperture=mask&(front>.05)&(b<upper)&(b>lower)&(u[...,0]>-.38)
    rgb[mask]=pal['skin'][tt[mask]];dark=(24,23,20);rgb[aperture]=dark
    rr=np.sqrt(a*a+b*b);iris=aperture&(rr<min(s.iris_size,.88))&(b<upper-.065)&(b>lower+.055)
    colors=np.array([tuple(bytes.fromhex(k)) for k in s.colors.split()],np.uint8);light=c['light'];tone=np.clip(np.floor(3*light).astype(int),0,2);rgb[iris]=colors[tone[iris]]
    rgb[iris&(rr>(.62 if s.ring else .77))]=colors[0]
    pupil=iris&((a/s.pupil[0])**2+(b/s.pupil[1])**2<1);rgb[pupil]=dark
    glint=iris&((a+.20)**2+(b-.23)**2<.11**2)&(light>.40);rgb[glint]=(241,232,204)
    if s.mode!='natural':
        shade_supernatural(rgb,iris,aperture,a,b,rr,front,light,s.mode)
    rgb[mask&c['border']]=pal['skin'][0]

def shade_supernatural(rgb,iris,aperture,a,b,r,front,light,mode):
    # Model-local patterns: a/b coordinates are across/up on the curved eye surface.
    # No sprite-space painting, bloom, or diffusion. Contrasts intentionally quantized
    # for the few pixels available at gameplay resolution.
    theta=np.arctan2(b,a)
    def fill(mask,color):
        rgb[iris&mask]=tuple(bytes.fromhex(color))
    if mode=='ember':
        fill(r<.86,'8f1c22')
        fill(r<.72,'e4471b')
        fill(r<.51,'ff9834')
        # upward licking, curved hot pupil
        flame=(np.abs(a-.11*np.sin(b*5))<(.22+.09*np.sin(b*6)))&(np.abs(b)<.66)
        fill(flame,'fff4ac')
        fill((np.abs(a)<.09)&(np.abs(b)<.42),'fffcec')
    elif mode=='prism':
        fill(r<.84,'17386e')
        fill((a+b>.08)&(a-b<.35),'318ac6')
        fill((a+b<-.08)&(a-b<-.08),'1b4a99')
        fill((a-b>.08)&(a+b>.08),'6bdcf3')
        fill((a-b>.03)&(a+b<-.04),'296fba')
        diamond=(np.abs(a)+np.abs(b)<.50)
        fill(diamond&(b>=0),'c6f4ff')
        fill(diamond&(b<0),'52a6e9')
        fill((np.abs(a)+np.abs(b)<.18),'e6fbff')
    elif mode=='star':
        fill(r<.87,'171b39')
        fill((r>.57)&(r<.76),'394a87')
        # A four-point star, with tapered rays rather than a blocky cross.
        star=(np.sqrt(np.abs(a))+np.sqrt(np.abs(b))<.88)
        fill(star,'e5e6ff')
        fill((np.abs(a)+np.abs(b)<.25),'ffffff')
    elif mode=='spiral':
        fill(r<.85,'40245f')
        fill((r>.69)&(r<.86),'29163f')
        # Single winding arm: Archimedean spiral with a broad band for native size.
        phase=(theta-10.2*r+np.pi)%(2*np.pi)-np.pi
        fill((np.abs(phase)<1.32)&(r<.75),'c6a3ff')
        fill(r<.15,'eae0ff')
    elif mode=='void':
        rgb[aperture]=(8,7,13)
        fill(r<.70,'07060b')
        fill((r>.52)&(r<.83)&(b<.15),'30203f')
        fill((r>.59)&(r<.80)&(b<-.20)&(a<.32),'624979')
    elif mode=='eclipse':
        fill(r<.85,'a54620')
        fill((r>.43)&(r<.73),'f7ba42')
        fill((r>.49)&(r<.64)&(b>.05),'fff0a0')
        fill(r<.45,'130f20')
    elif mode=='moon':
        fill(r<.86,'17263d')
        # Crescent carved by offset circles, independent of camera yaw.
        cres=(r<.65)&(((a-.34)**2+(b-.10)**2)>.49**2)
        fill(cres,'bfe7ed')
        fill(cres&(b>.0),'f5fcf5')
    elif mode=='dragon':
        fill(r<.84,'185d42')
        fill(r<.68,'54c875')
        fill((r<.68)&(np.cos(theta*9)>0.40),'95ee9f')
        fill((np.abs(a)<.19*(1-.35*np.abs(b)))&(np.abs(b)<.78),'081e1b')
    elif mode=='storm':
        fill(r<.84,'1a416f')
        fill((r>.58)&(r<.78),'3676a3')
        stroke=(np.abs(a-np.where(b>.10,.05+.47*(b-.10),-.10+.48*b))<.18)&(np.abs(b)<.71)
        stroke |= (np.abs(b-.10)<.13)&(a>-.20)&(a<.25)
        fill(stroke,'a5efff')
        fill(stroke&(np.abs(a)<.13),'f2fdff')
    elif mode=='seal':
        fill(r<.86,'46232f')
        ring=np.abs(r-.59)<.13
        fill(ring,'c88d51')
        diamond=np.abs(a)+np.abs(b)<.43
        fill(diamond,'ffdc95')
        fill(np.abs(a)+np.abs(b)<.19,'522136')

