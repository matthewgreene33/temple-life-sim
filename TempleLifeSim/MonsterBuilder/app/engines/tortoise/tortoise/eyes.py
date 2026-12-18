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
EYES={
 'amber_round':Eye('Amber Round',(1.18,1.20,1.20),.65,-.75,.10,(.34,.38),'654018 c79543 f0c970'),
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
def fitted_face(face,style):
    s=EYES[style]; f=dict(face); c,r=map(lambda x:np.array(x,float),face['eye']); nr=r*np.asarray(s.scale)
    c[0]+=.22*(nr[0]-r[0])-s.inset;c[1]+=.45;f['eye']=(tuple(c),tuple(nr));return f

def shade(rgb,c,model,pal,tt,style,mask):
    s=EYES[style]; x,y,z=np.moveaxis(c['loc']/model['D'],-1,0); C,R=map(np.asarray,model['face']['eye']);sg=np.where(x>=0,1.,-1.)
    u=np.stack([(sg*x-C[0])/R[0],(y-C[1])/R[1],(z-C[2])/R[2]],-1);u/=np.maximum(np.linalg.norm(u,axis=-1,keepdims=True),1e-8)
    gaze=np.array([.86,.24,.45]);gaze/=np.linalg.norm(gaze);across=np.cross([0.,1.,0.],gaze);across/=np.linalg.norm(across);up=np.cross(gaze,across)
    a,b,front=u@across,u@up,u@gaze;upper=s.upper-s.slope*np.maximum(0,u[...,2]-.05)
    aperture=mask&(front>.05)&(u[...,1]<upper)&(u[...,1]>s.lower)&(u[...,0]>-.08)
    rgb[mask]=pal['skin'][tt[mask]];dark=(24,23,20);rgb[aperture]=dark
    rr=np.sqrt(a*a+b*b);iris=aperture&(rr<s.iris_size)&(u[...,1]<upper-.065)&(u[...,1]>s.lower+.055)
    colors=np.array([tuple(bytes.fromhex(k)) for k in s.colors.split()],np.uint8);light=c['light'];tone=np.clip(np.floor(3*light).astype(int),0,2);rgb[iris]=colors[tone[iris]]
    if s.ring: rgb[iris&(rr>.62)]=colors[0]
    pupil=iris&((a/s.pupil[0])**2+(b/s.pupil[1])**2<1);rgb[pupil]=dark
    glint=iris&((a+.16)**2+(b-.25)**2<.14**2)&(light>.40);rgb[glint]=(241,232,204)
    rgb[mask&c['border']]=pal['skin'][0]
