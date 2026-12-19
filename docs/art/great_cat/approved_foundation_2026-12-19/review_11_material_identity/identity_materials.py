"""Geometry-only limb increase; material tests from fresh SDF ray hits, not recolored sprites."""
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
import json, copy
import numpy as np
from PIL import Image
from scipy.ndimage import label
import tiger_review as tiger, lion_review as lion, cheetah_review as cheetah
import animation, lion_idle, cheetah_idle
from great_cat import Model, unit
import shared_ruby as ruby
HERE=Path(__file__).parent
SPECIES={'lion':(lion,'lion_00',1.14),'tiger':(tiger,'idle_00',1.16),'cheetah':(cheetah,'cheetah_00',1.13)}
BASE_E=Model.ell
def make_thick_model(mult):
 class ThickModel(Model):
  def ell(self,p,r,b=1.0,who='hide',R=None,cut=None):
   # Transverse limb width/depth; do not move anchors or raise the ground contacts.
   if who in ('foreleg','hindleg'):
    r=np.asarray(r,float)*[mult,1,mult]
   elif who in ('paw','toe'):
    r=np.asarray(r,float)*[1+(mult-1)*.70,1,1+(mult-1)*.70]
   return BASE_E(self,p,r,b,who,R,cut)
 return ThickModel
def set_model(species):
 T,code,mult=SPECIES[species]
 T.Model=make_thick_model(mult)
 return T,code,mult
def render_geometry(job):
 species,view,yaw=job; T,code,mult=set_model(species)
 stem=f'{species}_{view}'
 return T.render((code,yaw,18,stem))
# Mantis silver exact palette and original METAL field, using its indexed base convention.
SILVER=np.array([list(bytes.fromhex(s)) for s in '252b39 48546c 79899d aebbc8 dae3e9 f3f8ff ffffff'.split()],np.uint8)
def silver_slots(local,base):
 I=np.asarray(base,int)+1;w=ruby.reflection(local);s=np.where(I==3,2,I);mid=(I==4)|(I==5)
 s=s-(mid&(w<-.5))+(mid&(w>.55))+((I==4)&(w>.55)&(w<.86))+((I==6)&(w>.6))
 return np.clip(s-1,1,6)
# Pattern is an independent finish mask, not a material ID or body requirement.
SKIN=['head','jaw','muzzle','ear','hide','neck','foreleg','hindleg','paw','toe','tail','mane','mane_lock','mane_highlight','tail_tuft']
def shade_surface(T,species,code,s,head,R,line,P,n,owner,mode,right,up,fwd):
 orig,fur=T.materials(P,n,owner,s,head,R,line,code)
 mask=np.isin(owner,SKIN)
 pattern=np.isin(orig,[2,11])&mask
 mane=np.isin(owner,['mane','mane_lock','mane_highlight','tail_tuft'])
 under=(orig==1)&mask
 # Shared material inputs: actual ray-surface position and lighting normal.
 nc=np.stack([n@right,n@up,-(n@fwd)],axis=1)
 L=unit(np.array([-.42,.80,.46]))
 light=np.clip(.43+.53*(nc@L)+.06*n[:,1],0,.999)
 natural_light=np.clip(light+fur,0,.999)
 natural_shade=np.floor(natural_light*6).astype(int)
 natural_shade[orig==5]=np.maximum(natural_shade[orig==5],3)
 natural_shade[orig==4]=np.maximum(natural_shade[orig==4],3)
 natural_shade[orig==7]=np.minimum(natural_shade[orig==7],4)
 colors=T.PALETTES[orig,natural_shade].copy()
 # Cast both gem and metal in model space. Head/neck move with posed skull; no screen-space texture.
 local=P.copy();headpart=np.isin(owner,['head','jaw','muzzle','ear','mane','mane_lock','mane_highlight'])
 local[headpart]=(P[headpart]-head)@R+head
 base=np.clip(1+np.floor(light*5).astype(int),1,5)
 if mode!='ruby_plain':
  # Keep muzzle/underside a little brighter, distinct lion mane deeper, and locks retain dimension.
  base=np.clip(base+under.astype(int)-mane.astype(int)+(owner=='mane_highlight'),1,5)
 slots=ruby.tone_slots(local[mask],light[mask],base[mask]) if mode.startswith('ruby') else silver_slots(local[mask],base[mask])
 ramp=ruby.PALETTE if mode.startswith('ruby') else SILVER
 colors[mask]=ramp[slots]
 if mode!='ruby_plain':
  # A separate dark polished secondary finish. Same field; tuned pigment contrast.
  # Optional pattern, not forced on material assignments or manual species combinations.
  marked=pattern|mane
  # Slightly different attenuation: soot-black stripes/spots, deeper metallic mane sculpt.
  fac=np.where(pattern,.30,.54)
  if mode=='silver':
   fac=np.where(pattern,.24,.43)
  # preserve dimensional highlights of the actual shader on secondary marks
  colors[marked]=np.clip(colors[marked].astype(float)*fac[marked,None]+np.array([7,6,9]),0,255).astype(np.uint8)
 return colors,orig,pattern,mane
def material_images(species,view,yaw,modes):
 T,code,mult=set_model(species);s,head,R,line=T.make_model(code)
 raw=np.load(HERE/'renders'/f'{species}_{view}.npz')
 hit=raw['hit'].astype(bool).reshape(-1);depth=raw['depth'].reshape(-1);normal=raw['normal'].reshape(-1,3);ii=np.flatnonzero(hit);nx=T.W;ny=T.H
 xx=ii//4%nx;yy=ii//4//nx;sub=ii%4;right,up,fwd=T.camera(yaw,18)
 P=((xx+((sub&1)+.5)/2-T.PIVOT[0])/T.SCALE)[:,None]*right+((T.PIVOT[1]-yy-((sub>>1)+.5)/2)/T.SCALE)[:,None]*up+(depth[ii]-400)[:,None]*fwd
 owner=np.array(s.owner)[raw['owner'].reshape(-1)[ii]]
 # Native pixel ownership and outline identical to natural. Resolve actual ray colors with
 # original majority-vote logic, using nearest-depth tie break.
 mask=raw['hit'].sum(axis=2)>=2;pm=np.pad(mask,1);edge=mask&~(pm[:-2,1:-1]&pm[2:,1:-1]&pm[1:-1,:-2]&pm[1:-1,2:])
 natural=np.array(Image.open(HERE/'renders'/f'{species}_{view}.png'))
 assert np.array_equal(natural[:,:,3]>0,mask)
 assert label(mask,np.ones((3,3)))[1]==1 and len(s.sockets)==51
 stats=[]
 for mode in modes:
  c,orig,pattern,mane=shade_surface(T,species,code,s,head,R,line,P,normal[ii],owner,mode,right,up,fwd)
  # Encode as RGB+1 (zero means no ray hit).
  flat=np.zeros(len(hit),np.int64);flat[ii]=1+(c[:,0].astype(int)<<16)+(c[:,1].astype(int)<<8)+c[:,2]
  sample=flat.reshape(ny,nx,4);best=np.zeros((ny,nx),np.int64);votes=np.zeros((ny,nx),int);dist=np.full((ny,nx),np.inf);d=depth.reshape(ny,nx,4)
  for j in range(4):
   a=sample[:,:,j];count=(sample==a[:,:,None]).sum(axis=2);sel=(a>0)&((count>votes)|((count==votes)&(d[:,:,j]<dist)));best[sel]=a[sel];votes[sel]=count[sel];dist[sel]=d[:,:,j][sel]
  rgba=np.zeros_like(natural);z=best[mask]-1
  rgba[mask,:3]=np.column_stack([z>>16,(z>>8)&255,z&255]);rgba[mask,3]=255
  # Retain original black contour/enamel contrast.
  rgba[edge,:3]=natural[edge,:3]
  assert np.array_equal(rgba[:,:,3],natural[:,:,3])
  Image.fromarray(rgba).save(HERE/'renders'/f'{species}_{view}_{mode}.png')
  stats.append(dict(species=species,view=view,material=mode,pattern_samples=int(pattern.sum()),mane_samples=int(mane.sum()),same_alpha=True,sockets=len(s.sockets)))
 return stats
if __name__=='__main__':
 jobs=[(s,v,y) for s in SPECIES for v,y in [('battle',25),('side',90)]]
 with ProcessPoolExecutor(max_workers=6) as pool:
  manifest=list(pool.map(render_geometry,jobs))
 # exact geometry/slots preserved between materials, one shader invocation for each surface sample
 stats=[]
 for s,v,y in jobs:
  stats.extend(material_images(s,v,y,['ruby','silver']+(['ruby_plain'] if s=='cheetah' else [])))
 (HERE/'manifest.json').write_text(json.dumps(dict(status='review',game_yaw=-25,local_yaw=25,pitch=18,scale=1.4,geometry=manifest,material_tests=stats,limb_transverse_multipliers={k:v[2] for k,v in SPECIES.items()}),indent=2))
 print('PASS',len(stats),'material renders; matching alpha and sockets')
