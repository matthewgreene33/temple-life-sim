"""Great Cat foundation candidate 01 — packed analytic SDF, original project marcher.
No image input. +Y up, +Z forward, fixed camera and named rest joint sockets.
"""
import os, ctypes as ct, json, math, time
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.interpolate import CubicSpline
import serpent_gpu
from natural_layers import LOOKS,Look,accessories,coat_color,asdict
HERE=Path(__file__).resolve().parent
W,H=296,180
PIVOT=(148,134)
SCALE=1.4
PITCH=24
VIEWS={'battle':-25,'side':-90,'front':0,'rear':180}
DT=np.dtype([('kind','i4'),('a','f8',3),('b','f8',3),('r1','f8'),('r2','f8'),('blend','f8'),('hasx','i4'),('X','f8',9),('c','f8',3),('cut0','i4'),('ncut','i4')],align=True)
def unit(p):return p/np.linalg.norm(p)
def ry(a):
 a=np.radians(a);c,s=np.cos(a),np.sin(a);return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def rz(a):
 a=np.radians(a);c,s=np.cos(a),np.sin(a);return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def rx(a):
 a=np.radians(a);c,s=np.cos(a),np.sin(a);return np.array([[1,0,0],[0,c,-s],[0,s,c]])
class Model:
 def __init__(self):self.pr=[];self.owner=[];self.cuts={};self.sockets={}
 def ell(self,p,r,b=1.0,who='hide',R=None,cut=None):
  p=np.asarray(p,float);d=dict(kind=0,a=p,b=r,blend=b)
  if R is not None:d.update(hasx=1,X=R,c=p)
  i=len(self.pr);self.pr.append(d);self.owner.append(who)
  if cut is not None:self.cuts[i]=cut
 def cone(self,p,q,r,s,b=.7,who='hide'):
  p,q=np.asarray(p),np.asarray(q)
  if abs(r-s)>=np.linalg.norm(q-p):raise ValueError('invalid tapered cone')
  self.pr.append(dict(kind=1,a=p,b=q,r1=r,r2=s,blend=b));self.owner.append(who)
 def limb(self,p,q,w,depth,blend=1.7,who='hide'):
  p,q=np.asarray(p),np.asarray(q);v=unit(q-p);x=unit(np.cross(v,[0,0,1]));z=unit(np.cross(x,v))
  self.ell((p+q)/2,(w,np.linalg.norm(q-p)/2+depth*.53,depth),blend,who,np.column_stack([x,v,z]))
 def socket(self,k,p):self.sockets[k]=list(map(float,p))
 def packed(self):
  n=len(self.pr);p=list(self.pr)
  for i,cut in self.cuts.items():
   p[i]=dict(p[i],cut0=len(p),ncut=len(cut));p.extend(cut)
  a=np.zeros(len(p),DT)
  for i,v in enumerate(p):
   for k,z in v.items():a[i][k]=np.asarray(z).ravel() if k=='X' else z
  return a,n

# Anatomical measurements in shared model units; same neutral material and standard
# socket topology. Tail length is the rearward extension from the pelvic socket.
# Natural affinities are generation weights, NOT enforced builder eligibility.
FORMS={
 'Lion':dict(span=1.00,shoulder=49,hip=45,chest_floor=22,waist_floor=30,chest=10.9,pelvis=10.1,waist=7.7,fore=1.08,hind=1.03,wrist=1.06,paw=1.1,head=1.03,head_y=45,head_z=37,neck=1.0,tail_len=40,tail_rad=2.6),
 'Tiger':dict(span=1.18,shoulder=45,hip=45,chest_floor=18,waist_floor=24,chest=12.4,pelvis=11.2,waist=9.1,fore=1.25,hind=1.10,wrist=1.18,paw=1.24,head=1.13,head_y=41,head_z=43.0,neck=1.15,tail_len=39,tail_rad=2.9),
 'Jaguar':dict(span=.86,shoulder=41,hip=42,chest_floor=17,waist_floor=24,chest=12.7,pelvis=12.0,waist=9.0,fore=1.30,hind=1.23,wrist=1.20,paw=1.23,head=1.13,head_y=38.5,head_z=32.0,neck=1.18,tail_len=29,tail_rad=2.8),
 'Cougar':dict(span=1.03,shoulder=42,hip=44,chest_floor=23,waist_floor=31,chest=9.0,pelvis=10.2,waist=6.5,fore=.88,hind=1.06,wrist=.92,paw=.92,head=.86,head_y=40,head_z=37.5,neck=.90,tail_len=49,tail_rad=3.0),
 'Cheetah':dict(span=1.03,shoulder=55,hip=51,chest_floor=27,waist_floor=40,chest=8.25,pelvis=8.1,waist=4.8,fore=.62,hind=.71,wrist=.61,paw=.72,head=.72,head_y=52,head_z=38.5,neck=.78,tail_len=47,tail_rad=2.5),
}
AFFINITIES={
 'Lion':{'mane':'lion','coat':'plain_tawny','tail':'tuft'},
 'Tiger':{'coat':'tiger_stripes','cheek':'tiger_ruff'},
 'Jaguar':{'coat':'jaguar_rosettes','head':'jaguar_broad'},
 'Cougar':{'coat':'plain_cougar','tail':'long_thick'},
 'Cheetah':{'coat':'cheetah_spots','face':'tear_marks','tail':'banded_tip'},
}
def model(code):
 q=FORMS[code];s=Model()
 L=q['span'];S=q['shoulder'];H=q['hip'];C=q['chest'];G=q['pelvis'];W=q['waist'];F=q['fore'];M=q['hind'];R=q['wrist'];P=q['paw'];K=q['head'];N=q['neck']
 Z=lambda v:v*L
 def core(x,y,z,r,blend=2.6,rot=None,who='hide'):
  s.ell([x,y,Z(z)],np.array(r)*[1,1,L],blend,who,rot)
 # Smoothly blended barrel, lumbar and hip sections. Waist height is independent.
 # The deepest rib cage sits behind the scapula and narrows into the loin.
 top=S-2.1;floor=q['chest_floor']
 core(0,(top+floor)/2,10 if code=="Cheetah" else 6,[C,(top-floor)/2,14.0 if code=="Cheetah" else 17.0],3.2,rx(-3))
 wt=(S+H)*.5-1.9;wf=q['waist_floor']
 core(0,(wt+wf)/2,-12,[W,(wt-wf)/2,16.2],3.5,rx(3))
 pf=H-18.8 if code!='Cheetah' else H-14.5
 core(0,(H+pf)/2,-25,[G,(H-pf)/2,12.4],3.3,rx(-7))
 # slope of withers and chest, upper neck is a continuous socket transition.
 core(0,S-10.8,20,[C*.93,10.8,11.8],3.0,rx(-13))
 neck_y=(S-7+q['head_y'])/2
 core(0,neck_y,28.1,[7.45*N,8.55*N,10.5],2.9,rx(-24))
 # A single four-limb articulated rest pose, shoulder and hip heights follow body.
 for a in (-1,1):
  name='L' if a==-1 else 'R'
  dx=C*.71;hx=G*.70
  fz=Z(18.5);hz=Z(-25)
  sh=np.array([a*dx,S-11.2,Z(18.5)])
  el=np.array([a*(dx+.60),max(15.9,S*.47),Z(16.2)-a*2.0])
  wr=np.array([a*(dx+.65),5.5+(P-.95)*.8,fz+a*4.2])
  fp=np.array([wr[0],2.55,wr[2]+1.55])
  s.socket(name+'_shoulder',sh);s.socket(name+'_elbow',el);s.socket(name+'_carpus',wr);s.socket(name+'_forepaw',fp)
  s.limb(sh,el,4.85*F,6.20*F,max(1.5,2.15*F),'foreleg')
  s.ell([a*(dx+.1),S-12.1,Z(15.9)],[3.9*F,8.0*F,5.35*F],1.85*F,'foreleg',rx(16))
  # Long forearm, narrow wrist, broad floor-shaped paw. Cheetah markedly slender.
  s.limb(el,wr,3.10*R,3.25*R,1.35*R,'foreleg')
  s.limb(wr,fp,2.75*R,2.8*R,1.08*R,'foreleg')
  hy=H-10
  hip=np.array([a*hx,hy,Z(-25)])
  knee=np.array([a*(hx+.75),H*.47,Z(-19.2)-a*1.8])
  hock=np.array([a*(hx+1.0),H*.24,Z(-29.1)-a*3.0])
  hp=np.array([hock[0],2.55,hock[2]+2.5])
  s.socket(name+'_hip',hip);s.socket(name+'_stifle',knee);s.socket(name+'_hock',hock);s.socket(name+'_hindpaw',hp)
  s.limb(hip,knee,5.6*M,6.65*M,2.0*M,'hindleg')
  s.ell([a*hx,H-11.9,Z(-25)],[5.15*M,8.35*M,7.7*M],2.0*M,'hindleg',rx(-17))
  s.limb(knee,hock,3.55*M,3.65*M,1.7*M,'hindleg')
  s.limb(hock,hp,2.18*R,2.45*R,1.12*R,'hindleg')
  for kind,foot in [('fore',fp),('hind',hp)]:
   p=P*(1 if kind=='fore' else .94)
   s.ell(foot,[4.0*p,2.54,4.45*p],1.0*p,'paw')
   for i in range(4):
    u=i-1.5;z=foot[2]+(3.45 if abs(u)<1 else 2.75)*p
    cen=[foot[0]+u*1.9*p,1.78,z]
    s.ell(cen,[1.22*p,1.77,2.11*p],.39*p,'toe',ry(-u*5))
    s.socket(name+'_'+kind+'_claw_'+str(i),[cen[0],1.55,z+1.8*p])
 # Identical local skull construction, scaled as a proportion adjustment for this
 # foundation pass; head-layer sculpt variants remain a separate future approval.
 head=np.array([0,q['head_y'],q['head_z']])
 s.socket('neck_head',head+np.array([0,-.5,-6])*K);s.socket('jaw_hinge',head+np.array([0,-3,-2.8])*K)
 def he(pos,r,blend=1.0,who='head',rot=None,cut=None):
  center=head+np.asarray(pos)*K
  s.ell(center,np.asarray(r)*K,blend*K,who,rot,cut)
 he([0,0,0],[9.9,8.05,8.4],2.4)
 he([0,-1.9,4.4],[7.8,6.1,6.8],1.8)
 he([0,1.05,6.1],[4.1,3.8,5.2],1.30,'head',rx(-22))
 he([0,-5.2,4.6],[6.0,3.0,6.1],1.15,'jaw')
 he([0,-5.9,8.1],[4.6,2.0,3.3],.7,'jaw')
 for a in [-1,1]:
  he([a*6.7,-1.85,1.1],[4.1,5.3,5.55],1.75,'head',ry(-a*12))
  he([a*3.0,-3.45,8.15],[3.65,3.1,3.7],1.0,'muzzle',ry(a*6))
  rot=ry(a*32)@rz(-a*10);e=np.array([a*6.15,1.05,6.8]);direction=rot[:,2]
  he(e+[0,2.05,-.3],[3.15,1.25,2.5],.85,'head',rot)
  he(e+direction*.75,[2.0,1.38,1.30],.09,'lid',rot)
  he(e+direction*1.65,[1.5,.94,.59],.03,'eye',rot)
  he(e+direction*2.15,[.54,.69,.22],0,'pupil',rot)
  side='L' if a<0 else 'R'
  s.socket(side+'_eye',head+(e+direction)*K)
  E=ry(a*30)@rz(-a*17);ear=np.array([a*8.2,6.9,-2.8])
  cup=head+(ear+E[:,2]*1.8)*K
  he(ear,[3.7,4.4,2.45],.6,'ear',E,cut=[dict(kind=0,a=cup,b=np.array([2.67,3.2,1.95])*K,hasx=1,X=E,c=cup)])
  he(ear+E[:,2]*.31,[2.15,2.7,.88],0,'ear_inner',E)
  s.socket(side+'_ear',head+ear*K);s.socket(side+'_horn',head+np.array([a*5.5,6.35,0])*K)
  s.socket(side+'_wing',np.array([a*C*.74,S-2.85,Z(11.0)]))
  s.socket(side+'_mane',head+np.array([a*7,-1,-4.5])*K)
 he([0,-1.60,11.0],[2.55,1.35,1.1],.05,'nose');he([0,-2.45,10.95],[1.3,.98,.94],.14,'nose')
 # Tail uses a shared spline, with independent length and girth. The root always
 # attaches to the pelvis surface, rather than retaining world coordinates.
 root=np.array([0,H-5.6,Z(-32.1)])
 u=np.array([[0,0,0],[0,-3,-.13],[-1.5,-9,-.29],[-3.5,-18,-.44],[-6.6,-26,-.61],[-9.3,-29,-.78],[-12.1,-26,-.92],[-14.0,-21,-1.]])
 u[:,1]*=(H-7)/38.4;u[:,2]*=q['tail_len']
 knots=u+root;line=CubicSpline(np.arange(len(knots)),knots,axis=0)(np.linspace(0,len(knots)-1,23))
 radii=np.linspace(q['tail_rad'],q['tail_rad']*.55,len(line))
 for i in range(len(line)-1):s.cone(line[i],line[i+1],radii[i],radii[i+1],.25,'tail')
 s.socket('tail_root',line[0]);s.socket('tail_tip',line[-1])
 s.socket('dorsal',[0,(S+H)/2-1.8,0])
 s.socket('withers',[0,S,Z(17)])
 s.socket('pelvis',[0,H,Z(-25)])
 s.socket('head_top',head+np.array([0,7.8,0])*K)
 s.socket('chest',[0,(S+floor)*.5,Z(22)])
 return s,head

def camera(yaw):
 y,t=np.radians([yaw,PITCH]);c,z=np.cos(y),np.sin(y);a,b=np.cos(t),np.sin(t)
 return np.array([c,0,-z]),np.array([-z*b,a,-c*b]),np.array([-z*a,-b,-c*a])
def render(code,view,look=None,stem_override=None):
 s,hc=model(code);look=LOOKS[code] if look is None else look;accessories(s,hc,FORMS[code],look);A,n=s.packed();r,u,f=camera(VIEWS[view]);L=unit(np.array([-.40,.76,.66]))
 N=W*H*4
 hit=np.zeros(N,np.uint8);t=np.zeros(N);li=np.zeros(N);nc=np.zeros((N,3));nw=np.zeros((N,3));ids=np.zeros(N,np.int32)
 backend='cpu'
 if serpent_gpu.name():
  o=serpent_gpu.run(A,W,H,PIVOT,SCALE,r,u,f,L,n);hit=o[:,0].astype(np.uint8);t=o[:,1];li=o[:,2];nc=o[:,3:6];nw=o[:,6:9];ids=o[:,9].astype(np.int32);backend=serpent_gpu.name()
 else:
  lib=ct.CDLL(str(HERE/'reference/raymarch.so'));fn=lib.frc
  ptr=lambda x:ct.c_void_p(x.ctypes.data)
  fn(ptr(A),ct.c_int(n),ct.c_int(W),ct.c_int(H),ct.c_double(PIVOT[0]),ct.c_double(PIVOT[1]),ct.c_double(SCALE),ptr(r),ptr(u),ptr(f),ptr(L),ptr(hit),ptr(t),ptr(li),ptr(nc),ptr(nw),ptr(ids))
 valid=hit.astype(bool);idx=np.flatnonzero(valid);colors=np.zeros((N,3),float)
 # Field-space pigments, neutral tawny body; no ornamental texture.
 yy=idx//4//W;xx=idx//4%W;sub=idx%4
 camx=(xx+((sub&1)+.5)/2-PIVOT[0])/SCALE;camy=(PIVOT[1]-yy+(-((sub>>1)+.5)/2))/SCALE
 P=camx[:,None]*r+camy[:,None]*u+(t[idx]-400)[:,None]*f
 normals=nw[idx];own=np.array(s.owner)[ids[idx]]
 base=coat_color(P,normals,own,s,hc,FORMS[code],look)
 # Deliberate soft palette steps retain sculpted landmarks at native pixel scale.
 shade=np.clip(.48+.42*(nc[idx]@L)+.08*normals[:,1],.08,.95);shade=(np.round(shade*12)/12*.78+shade*.22)
 fac=.41+.85*shade
 rgb=base*fac[:,None]+np.array([10,7,4])*shade[:,None]
 colors[idx]=np.clip(rgb,0,255)
 rgba=np.zeros((H,W,4),np.uint8);hits=hit.reshape(H,W,4);count=hits.sum(axis=2)
 rgb=colors.reshape(H,W,4,3).sum(axis=2)/np.maximum(count[:,:,None],1)
 rgba[:,:,:3]=np.round(rgb).astype('uint8');rgba[:,:,3]=(count*255//4).astype('uint8')
 # Lightly darken actual silhouette only, preserving internal anatomy shading.
 cov=count>0;pad=np.pad(cov,1);edge=cov&~(pad[:-2,1:-1]&pad[2:,1:-1]&pad[1:-1,:-2]&pad[1:-1,2:])
 rgba[edge,:3]=(rgba[edge,:3]*.77).astype(np.uint8)
 out=HERE/'renders';out.mkdir(exist_ok=True)
 stem=out/(stem_override or f'{code}_{view}')
 im=Image.fromarray(rgba);im.save(str(stem)+'.png')
 np.savez_compressed(str(stem)+'.npz',hit=hit.reshape(H,W,4),depth=t.reshape(H,W,4),normal=nw.reshape(H,W,4,3),owner=ids.reshape(H,W,4),primitives=A)
 bbox=im.getbbox();assert bbox and min(bbox[0],bbox[1],W-bbox[2],H-bbox[3])>=2,(code,view,bbox)
 assert np.isfinite(nw[valid]).all() and t[valid].min()>260
 print(code,view,backend,bbox,flush=True)
 return dict(code=code,view=view,backend=backend,bbox=bbox,hit_pixels=int(cov.sum()),min_depth=float(t[valid].min()),sockets=s.sockets,primitive_owners=s.owner,look=asdict(look))
def boards():
 out=HERE/'renders';bg=(43,51,57);ink=(238,226,209);muted=(172,181,184)
 font=lambda size:ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',size)
 for view in ('battle','side','front','rear'):
  # shared fixed crop/pivot and nearest-neighbor 3x; two by two
  imgs=[Image.open(out/f'{c}_{view}.png').convert('RGBA') for c in FORMS]
  boxes=[im.getbbox() for im in imgs];x0=min(b[0] for b in boxes)-3;x1=max(b[2] for b in boxes)+3;y0=min(b[1] for b in boxes)-3;y1=max(b[3] for b in boxes)+3
  cw=max((x1-x0)*3+28,290);ch=(y1-y0)*3+51
  b=Image.new('RGB',(cw*2,ch*((len(FORMS)+1)//2)+48),bg);D=ImageDraw.Draw(b);D.text((14,10),f'{view.upper()}  |  yaw {VIEWS[view]}°  ·  3× nearest-neighbor',font=font(23),fill=ink)
  for i,(code,im) in enumerate(zip(FORMS,imgs)):
   x=(i%2)*cw+14;y=(i//2)*ch+48
   D.text((x,y+5),code,font=font(21),fill=ink)
   im=im.crop((x0,y0,x1,y1)).resize(((x1-x0)*3,(y1-y0)*3),Image.Resampling.NEAREST)
   b.paste(im,(x+(cw-28-im.width)//2,y+37),im)
  b.save(HERE/f'Great_Cat_{view.title()}_3x.png')
 # 1x native, fixed actual cells, no resize
 b=Image.new('RGB',(W*len(FORMS),H*2+56),bg);D=ImageDraw.Draw(b);D.text((10,6),'Native 1×  |  1.4 px/model unit  |  24° pitch',font=font(17),fill=ink)
 for i,code in enumerate(FORMS):
  D.text((i*W+8,32),code,font=font(15),fill=muted)
  for j,view in enumerate(('battle','side')):
   im=Image.open(out/f'{code}_{view}.png');b.paste(im,(i*W,54+j*H),im)
 b.save(HERE/'Great_Cat_Native_1x.png')
if __name__=='__main__':
 import argparse
 ap=argparse.ArgumentParser();ap.add_argument('--workers',type=int,default=4);ap.add_argument('--one',action='store_true');a=ap.parse_args()
 if a.one:render('Cheetah','battle')
 else:
  pairs=[(c,v) for c in FORMS for v in VIEWS]
  if serpent_gpu.name():results=[render(*p) for p in pairs]
  else:
   with ProcessPoolExecutor(max_workers=a.workers) as ex:results=list(ex.map(render,*zip(*pairs)))
  (HERE/'manifest.json').write_text(json.dumps(dict(status='unapproved',affinity_mode='generation_weight_only',species_affinities=AFFINITIES,looks={c:asdict(l) for c,l in LOOKS.items()},camera=dict(scale=SCALE,pitch=PITCH,pivot=PIVOT,canvas=[W,H],views=VIEWS),forms=FORMS,frames=results),indent=2))
  boards()
