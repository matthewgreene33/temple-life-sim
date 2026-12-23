"""Great Cat material registry. Geometry and pigment selectors are independent.
Natural tiger uses exact approved palette; other natural and fantasy finishes are
cat-adapted indexed ramps. Canonical Ruby shader is imported unmodified."""
import numpy as np
from natural_layers import dot_field, noise3, smooth
from shared_materials import ruby
import tiger_review as T
from catalog import EYES,HEADS,Cat
ORIGINAL=T.PALETTES.copy()
ORIGINAL_MAT=T.materials
WET=np.array([list(bytes.fromhex(x)) for x in ('101820','192832','29414b','46646c','86a4ab','e0edf0')],np.uint8)
COATS={
 'tiger_orange':((231,139,57),(237,218,181)),
 'lion_gold':((198,155,94),(240,218,176)),
 'jaguar_gold':((218,166,68),(242,230,191)),
 'cougar_tawny':((177,145,108),(235,218,187)),
 'cheetah_gold':((222,174,91),(244,231,192)),
 'snow':((205,221,230),(252,248,235)),
 'smoke':((137,151,163),(213,220,225)),
 'black':((59,61,73),(119,121,133)),
 'russet':((180,82,52),(238,179,137)),
 'cream':((235,208,161),(255,246,223)),
 'jade':((60,162,124),(157,225,177)),
 'ruby':((221,61,92),(252,142,161)),
 'silver':((174,188,203),(236,241,246)),
 'obsidian':((65,51,88),(131,112,170)),
 'ember':((185,76,36),(248,161,49)),
 'living_ink':((45,67,78),(108,143,154)),
 'living_magma':((210,62,19),(255,178,42)),
 'sapphire':((55,105,218),(151,204,255)),
 'amethyst':((138,72,193),(218,173,255)),
 'gold':((239,179,56),(255,232,143)),
 'bone':((200,186,145),(248,236,200)),
}
# User retired the Great Cat magma study; retain its archival shader for exact replay.
RETIRED_COATS={'living_magma'}
ACTIVE_COATS=tuple(k for k in COATS if k not in RETIRED_COATS)
PATTERN_MATERIALS={
 'ink':(48,37,32),'umber':(111,66,42),'charcoal':(69,76,87),'cream':(239,221,180),
 'gold':(241,185,72),'silver':(185,205,219),'jade':(72,196,137),'ruby':(213,49,76),'violet':(133,81,185)
}
FINISHES={'mane_brown':(124,77,41),'bronze':(177,119,58),'gold':(238,181,68),'silver':(195,209,223),'jade':(72,190,132),'ruby':(218,54,88),'ink':(54,49,65),'ivory':(230,213,169),'living_ink':(50,70,81)}
# all colors resolved to limited six-step pixel ramps, no per-image recolor.
def ramp(color):
 c=np.array(color,float);shadow=np.array([12,13,20])
 ts=np.array([.20,.38,.61,.82,1,1.0])[:,None]
 a=shadow+(c-shadow)*ts
 a[-1]=c*.72+np.array([255,238,210])*.28
 return np.clip(np.rint(a),0,255).astype(np.uint8)
def palette(c):
 p=np.zeros((19,6,3),np.uint8);p[:8]=ORIGINAL
 if c.coat!='tiger_orange':
  p[0]=ramp(COATS[c.coat][0]);p[1]=ramp(COATS[c.coat][1])
 p[4]=ramp(EYES[c.eyes][0])
 if c.eyes=='amber':p[4]=ORIGINAL[4]
 p[8]=ramp(PATTERN_MATERIALS[c.pattern_material]);p[9]=p[8];p[10]=ORIGINAL[2]
 if c.pattern_material=='ink':p[8]=p[9]=ORIGINAL[2]
 p[11]=ramp(FINISHES[c.mane_material]);p[12]=ramp(np.clip(np.array(FINISHES[c.mane_material])*1.22,0,255));p[13]=p[11]
 p[14]=ramp(FINISHES[c.accessory_material]);p[15]=ramp(np.clip(np.array(FINISHES[c.accessory_material])*1.23,0,255));p[16]=ramp((188,50,54))
 p[17]=ramp(np.array(COATS[c.coat][0])*.80);p[18]=ramp((225,224,209))
 if c.coat=='ruby':p[0]=p[1]=ruby.PALETTE[1:];p[1]=ramp(COATS[c.coat][1])
 if c.pattern_material=='ruby':p[8]=p[9]=ruby.PALETTE[1:]
 if c.mane_material=='ruby':p[11:14]=ruby.PALETTE[1:]
 if c.accessory_material=='ruby':p[14:16]=ruby.PALETTE[1:]
 if c.coat=='living_ink':p[0]=p[1]=WET
 if c.accessory_material=='living_ink':p[14:16]=WET
 if c.mane_material=='living_ink':p[11:14]=WET
 return p
HEAD_SKIN=('head','jaw','muzzle','ear','cheek_ruff')
BODY=('hide','neck','foreleg','hindleg','paw','toe')
def arc_coordinates(P,line):
 best=np.full(len(P),np.inf);u=np.zeros(len(P));ang=np.zeros(len(P));arc=0.
 for a,b in zip(line[:-1],line[1:]):
  d=b-a;length=np.linalg.norm(d);v=d/length;q=P-a;t=np.clip(q@v,0,length);off=q-t[:,None]*v;dd=(off*off).sum(axis=1)
  mask=dd<best;u[mask]=arc+t[mask];ang[mask]=np.arctan2(off[mask,0],off[mask,1]);best[mask]=dd[mask];arc+=length
 return u,ang,arc
def paint(P,n,own,s,h,R,line,code,c):
 if c==Cat():return ORIGINAL_MAT(P,n,own,s,h,R,line,code)
 p=T.POSES[code];S,H=p['S'],p['H'];idx,fur=ORIGINAL_MAT(P,n,own,s,h,R,line,code)
 x,y,z=P.T;K=HEADS[c.head][1];loc=(P-h)@R/K
 scale=np.array(HEADS[c.head][2]);anchor=np.array([0,-.8,-6]);hx,hy,hz=(anchor+(loc-anchor)/scale).T
 face=np.isin(own,HEAD_SKIN);body=np.isin(own,BODY);tail=own=='tail';skin=face|body|tail
 leg=np.isin(own,['foreleg','hindleg','paw','toe'])
 old=idx.copy()
 # clear original tiger pattern and repaint on each independently controlled region.
 idx[skin&(idx==2)]=0
 idx[face&(hy<-.8)&(hz>4)]=1;idx[own=='muzzle']=1;idx[(own=='jaw')&(hy<-3.7)]=1
 center=np.interp(z,[-35,-25,-10,8,24,40],[H-9,H-9,(S+H)*.5-9,S-13,S-12,p['head'][1]])
 theta=np.arctan2(x,y-center);v=theta*(10.4*np.mean(p.get('chest_scale',[1,1,1])[:2]));u=z
 lower=leg&(y<S-19);trunk=body&~lower
 if c.pattern=='tiger_stripes':idx[body&(old==2)]=8
 elif c.pattern=='fine_stripes':
  bands=np.abs((u+2*np.sin(theta*2)+.7*np.sin(y*.4))%5.5-2.75)<.77
  idx[trunk&bands&(abs(theta)<2.)]=8
  idx[lower&(abs((y+z*.3)%4.8-2.4)<.68)]=8
 elif c.pattern in ('jaguar_rosettes','leopard_rosettes','cheetah_spots','clouded','dapple'):
  params={'jaguar_rosettes':(7.4,True,2.70),'leopard_rosettes':(5.9,True,2.15),'cheetah_spots':(4.95,False,1.32),'clouded':(11.,True,4.3),'dapple':(7.8,False,2.3)}
  spacing,ros,radius=params[c.pattern];d,inside=dot_field(u,v,spacing,c.seed%100+31,ros,radius)
  idx[trunk&(inside>.60)&(d<.38)&ros]=17;idx[trunk&(d>.38)]=8
  # Local leg segment fields, deterministic across views and animation.
  best=np.full(len(P),np.inf);lu=np.zeros(len(P));lv=np.zeros(len(P))
  for side in 'LR':
   for kind,names in [('fore',['shoulder','elbow','carpus','forepaw']),('hind',['hip','stifle','hock','hindpaw'])]:
    points=[np.array(s.sockets[side+'_'+j]) for j in names];ar=0
    for a,b in zip(points[:-1],points[1:]):
     d=b-a;ln=np.linalg.norm(d);ax=d/ln;q=P-a;along=np.clip(q@ax,0,ln);off=q-along[:,None]*ax;dist=(off*off).sum(1)
     choose=(dist<best)&lower;lu[choose]=(ar+along)[choose];lv[choose]=(np.arctan2(off[:,0],off[:,2])*np.maximum(np.linalg.norm(off,axis=1),1))[choose];best[choose]=dist[choose];ar+=ln
  d,_=dot_field(lu,lv,4.4,c.seed%100+54,False,1.10)
  idx[lower&(d>.40)&(y>4)]=8
 if c.face=='tiger':
  # retain the established stripes for tiger; adapt local coordinates for other skull sizes.
  if c.head=='tiger':idx[face&(old==2)]=10
  else:
   cheek=(abs(hx)>5.1)&(hy<1.5)&(hy>-4.6)&(abs((hz+hy*.60)%3.7-1.85)<.65)
   crown=(hy>2.4)&(hz>1)&(abs((hx+.6*np.sin(hz*.8))%3.1-1.55)<.65)
   idx[face&(cheek|crown)]=10
 elif c.face in ('jaguar','cheetah'):
  d,_=dot_field(hz+np.sign(hx)*hx*.65,hy,3.15,18,False,.9 if c.face=='jaguar' else .78)
  idx[face&(d>.5)&(hz<7)&(hy>-4)]=10
  if c.face=='cheetah':
   tear=(abs(abs(hx)-(5.1+.34*(hy-1)))<.92)&(hy>-4.6)&(hy<2.8)&(hz>4.4)
   idx[face&tear]=10
 elif c.face=='cougar':
  idx[face&((abs(hx)-5.3)**2/2.1+(hy+2.8)**2/1.8+(hz-7.9)**2/4<1)]=10
 elif c.face=='white_mask':idx[face&(hz>3)&(abs(hx)<5.7)]=1
 elif c.face=='dark_mask':idx[face&(hz>2.5)&(hy>-.8)&(abs(hx)<6.0)]=10
 elif c.face=='forehead_flame':idx[face&(hy>1.8)&(hz>2)&(abs(hx)<1.9-.15*hy)]=1
 idx[(own=='ear')&((n@R)[:,2]<-.28)]=10
 if c.tail_markings!='plain':
  u,a,length=arc_coordinates(P,line);q=u/max(length,1)
  ring=abs(u%6.6-3.3)<1.15
  mask={'rings':ring,'rings_tip':ring&(q>.45),'dark_tip':q>.82,'white_tip':q>.80,'two_bands':(abs(q-.57)<.055)|(abs(q-.82)<.065),'gradient':(q>.67)&(noise3(P*.6,3)<smooth(.67,1,q))}[c.tail_markings]
  idx[tail&mask]=1 if c.tail_markings=='white_tip' else 9
 idx[np.isin(own,['mane','mane_lock'])]=11;idx[own=='mane_highlight']=12;idx[own=='tail_tuft']=13;idx[own=='cheek_ruff']=1
 ornament=np.char.startswith(own.astype(str),'foo_')|np.char.startswith(own.astype(str),'guardian_')|np.char.startswith(own.astype(str),'ornament_')
 idx[ornament]=14
 idx[ornament&(np.char.find(own.astype(str),'ridge')>=0)]=15
 idx[np.isin(own,['guardian_trim','foo_brow_ridge','foo_whisker_ridge','ornament_trim'])]=15
 idx[own=='guardian_bead']=16;idx[own=='foo_nostril']=2;idx[own=='ink_drip']=0
 # Texture is a subtle field inside lighting clusters, never burns markings.
 factor={'smooth':0.,'short':1.,'coarse':2.0,'silky':.62,'shaggy':2.4,'stonegrain':1.8}[c.fur]
 fur*=factor
 if c.fur in ('coarse','shaggy','stonegrain'):
  coord=P*np.array([.82,.65,.27]) if c.fur!='stonegrain' else P*.63
  fur[skin]+=(noise3(coord,c.seed%97)-.5)[skin]*.09
 fur[ornament]=0
 return idx,fur
def shade(P,n,own,s,h,R,line,code,idx,sh,light,c,camera=None):
 # RGB slots 1..6 of the unmodified canonical Ruby shader.
 local=P.copy();mask=np.isin(own,HEAD_SKIN+('mane','mane_lock','mane_highlight'))|np.char.startswith(own.astype(str),'foo_')
 local[mask]=(P[mask]-h)@R+np.array([0,40,40])
 rmask=((idx==0)&(c.coat=='ruby'))|(np.isin(idx,[8,9])&(c.pattern_material=='ruby'))|(np.isin(idx,[11,12,13])&(c.mane_material=='ruby'))|(np.isin(idx,[14,15])&(c.accessory_material=='ruby'))
 if rmask.any():sh[rmask]=ruby.tone_slots(local[rmask],light[rmask],np.clip(sh[rmask],1,5))-1
 # Cat-specific gem/metal/surface treatments; do not override ivory teeth/eye iris.
 if c.coat in ('silver','jade','obsidian','ember','living_magma','sapphire','amethyst','gold','bone'):
  mm=idx==0;v=noise3(local*.25,23);sh[mm]=np.clip(sh[mm]+(v[mm]>.75).astype(int)-(v[mm]<.20).astype(int),0,5)
 if c.coat in ('ember','living_magma'):
  # dark fissures cut across a warm, high-contrast emissive field.
  m=(idx==0)&(abs(np.sin(local[:,0]*.41+local[:,1]*.23+v*3.8))<.12)
  if c.coat=='ember':idx[m]=2
  else:
   # Cat-adapted molten rock: hot crevices inside a darker, layered crust.
   surface=(idx==0);sh[surface]=np.minimum(sh[surface],2);idx[m]=1;sh[m]=5
 if camera is not None:
  wet=(np.isin(idx,[0,1])&(c.coat=='living_ink'))|(np.isin(idx,[11,12,13])&(c.mane_material=='living_ink'))|(np.isin(idx,[14,15])&(c.accessory_material=='living_ink'))
  if wet.any():
   rt,up,fwd=camera;nc=np.stack([n@rt,n@up,-n@fwd],axis=1)
   L=np.array([-.42,.80,.46]);L/=np.linalg.norm(L);half=L+[0,0,1];half/=np.linalg.norm(half)
   li=np.clip(.52+.62*(nc@L),0,1)-.14*np.maximum(0,-nc[:,1])+.06*np.maximum(0,nc[:,2]-.7)
   spec=np.maximum(0,nc@half);refl=np.maximum(0,nc[:,1]*.68+nc[:,2]*.73)
   value=.075+.25*np.clip(li,0,1)+.37*refl**5+.39*spec**13
   slot=np.clip(np.floor(value*5).astype(int),0,4);slot=np.where(spec>.963,5,slot)
   sh[wet]=slot[wet]
 return idx,sh
