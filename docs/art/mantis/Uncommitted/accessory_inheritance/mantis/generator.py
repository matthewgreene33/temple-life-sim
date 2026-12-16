"""render(Spec) -> Frame: one dominant hide, compatible overlays, true per-layer depth and ownership."""
from dataclasses import dataclass, field, asdict, replace
import json, os
import numpy as np
import mantis_material_gallery as G
from . import anatomy as A, engine as N, effects as F, materials as M
EYES = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'data','eyes.json')))
EYE_STYLES = tuple(EYES); PENDING_EYES = ('amber_mosaic',)
BG = np.array(G.BG,np.uint8); H,W = G.H,G.W
OVERLAYS = ('frost','fire','thunder','thicket','blossom','mist','darkness','ink','plague','vampire','gilt','stone','thousand_eyed')
PATTERNS = ('','bands','spots','dorsal','veins','inlay')
PRIMARY = ('natural','chitin','stone','stone_slab','jade','gold','silver','bronze','ruby','sapphire','amethyst','heartless','living_darkness','living_ink','living_wood',
           'blossoming_thicket','living_bone','thousand_eyed','pure_ice','ice','living_flame','fire','thunder','mist','plague','ghost','vampire')
# effects a hide always carries because it is made of that material
INNATE = {'living_ink':('ink',),'living_wood':('thicket',),'blossoming_thicket':('blossom',),'thousand_eyed':('thousand_eyed',),'thousand_eyed_study':('thousand_eyed',),'ice':('frost',),'living_flame':('living_flame',),
          'fire':('fire_gallery',),'thunder':('thunder',),'plague':('plague',),'mist':('mist',),'living_darkness':('darkness',),'heartless':('darkness',),'hollow_night':('darkness',)}
SURFACE = {'frost':'frost','fire':'fire','thunder':'thunder','thicket':'thicket_growth','blossom':'thicket_growth','ink':'wet_ink','plague':'plague','vampire':'vampire','gilt':'gilt'}
SHADOW = {'heartless':.8,'living_darkness':1.1,'hollow_night':.95}

@dataclass
class Spec:
    body: str='classic'; head: str='classic'; jaw: str='classic'; antenna: str='classic'; scythe: str='classic'
    eyes: str='gold'                      # 'gold' neutral review ramp, 'gallery', any of the 24 styles, or 'amber'/'emerald'
    material: str='natural'; overlays: tuple=(); pattern: str=''
    accessories: tuple=(); accessory_material: str=''
    blade: str=''; hilt: str='brass'; arm_material: str=''      # blade '' = steel on sword/scimitar, hide elsewhere
    jaw_material: str=''
    pools: bool=True; remove: tuple=(); anim: str='idle'; frame: int=0; yaw: int=0
    volume: tuple=None; effects: tuple=None; surface_overlay: str=None   # explicit overrides used by archival boards
    inherit_accessory_materials: bool=False  # opt-in development mode; archival renders stay unchanged
    def validate(self):
        if self.material=='living_bone' and 'bone' in self.overlays or 'bone' in self.overlays: raise ValueError('Bone is primary-only')
        for o in self.overlays:
            if o not in OVERLAYS: raise ValueError(f'Unknown overlay {o}')
        if self.pattern not in PATTERNS: raise ValueError(self.pattern)

@dataclass
class Frame:
    rgb: np.ndarray; alpha: np.ndarray; depth: np.ndarray; owner: np.ndarray; names: list; layers: dict=field(default_factory=dict)

GOLD = np.array([tuple(bytes.fromhex(c)) for c in ('000000','3d100b','7e5f2a','9c8138','b9a647','d7c658','f4e169')],np.uint8)
JEWEL = {'amber':np.array([tuple(bytes.fromhex(c)) for c in ('000000','371707','682f09','ac530c','e28b18','ffbe31','ffe886','ffffde')],np.uint8),
         'emerald':np.array([tuple(bytes.fromhex(c)) for c in ('000000','0c2319','0d4627','167341','20a75b','4be18b','99ffbf','e0ffe6')],np.uint8)}

SWIRL = np.array([tuple(bytes.fromhex(c)) for c in ('241c15','50304d','bf8a57','e2b37c','fae1a2','fff3cc')],np.uint8)      # outline, stripe, stripe edge, back, light, highlight

def eye_tile(c, prims, style):
    yy,xx = c['px']; I = c['idx'][yy,xx]; rgb = np.zeros((*c['cov'].shape,3),np.uint8)
    if style=='gold': rgb[yy,xx] = GOLD[I]; return rgb,c['dp']
    if style=='gallery': return G.layer_image(c,'eye')
    if style=='serpent':
        rgb[yy,xx] = np.where((I==1)[:,None],(0x47,0,1),(0xff,0xca,0x47)); U = (c['P']-np.array([p.args[0] for p in prims])[c['pid']])/prims[0].args[1][0]; sg = np.where(c['pid']==0,-1.,1.)
        k = (U[:,0]*sg*.62+U[:,2]*.78>.90)&(I>1); rgb[yy[k],xx[k]] = (0x25,0x16,0x23); return rgb,c['dp']
    U = np.zeros((len(I),3))
    for j,p in enumerate(prims):
        m = c['pid']==j; q = c['P'][m]-np.asarray(p.args[0]); q = q if p.xform is None else q@p.xform; U[m] = q/np.asarray(p.args[1])
    left = np.array([p.args[0][0] for p in prims])
    sg = np.where(c['pid']==0,-1.,1.); Uw = U.copy(); U = U*np.c_[sg,np.ones(len(sg)),np.ones(len(sg))]
    jewel = style in JEWEL; r = EYES['jade' if jewel else style]; col = np.array([tuple(bytes.fromhex(p)) for p in r['palette']],np.uint8)
    x,y,z = U.T; t = np.radians(28.); u = x*np.cos(t)-z*np.sin(t); f = x*np.sin(t)+z*np.cos(t); R = np.hypot(u,y); a = np.arctan2(y,u)
    if style=='spiral':      # the real curve: two-armed swirl about the pupil axis, both eyes turning the same way; plain behind the eye
        w = np.cos(2*np.arctan2(y,u*sg)+8.9*R); sh = (I==6)&(Uw[:,0]<.2)&(Uw[:,1]>.35); front = f>=0
        tone = np.select([I==1,front&(w>.35),sh&(front|(Uw[:,1]<.55)),~front,w>-.5],[0,1,5,3,2],4); rgb[yy,xx] = SWIRL[tone]; return rgb,c['dp']
    s = ((I==6)&(Uw[:,0]<.2)&(Uw[:,1]>.35)).astype(float); cap = x*.472+y*.03+z*.881
    X = np.column_stack([I,s,x,y,z,u,f,R,a,cap,np.abs(u),np.abs(y),u+y,u-y,np.cos(5*a),np.sin(5*a),np.cos(a-R*5),np.sin(a-R*5),np.cos(a-R*8),np.sin(a-R*8),np.sin(x*13+y*5)*np.cos(y*12-x*3),np.sin(u*9)*np.sin(y*9),np.cos(u*14)*np.cos(y*14)])
    k = np.zeros(len(I),int); nodes = r['nodes']
    def walk(n,m):
        q = nodes[n]
        if len(q)==1: k[m] = q[0]; return
        l = X[:,q[0]]<=q[1]; walk(q[2],m&l); walk(q[3],m&~l)
    walk(0,np.ones(len(I),bool))
    if jewel:      # same pupil, facets and shine as Jade, drawn in a five-tone gem ramp
        name = np.array(r['palette'])[k]; t = np.select([I==1,name=='e8fff0',name=='0e3a26',name=='8af0c0'],[1,7,2,np.minimum(I+1,6)],I); rgb[yy,xx] = JEWEL[style][t]; return rgb,c['dp']
    out = col[k]; out[I==1] = tuple(bytes.fromhex(r['outline'])); rgb[yy,xx] = out; return rgb,c['dp']

def flame_tile(c, shader):
    """Temperature from the flame's own volume: distance from its axis and height above the root."""
    p,h,w = shader; yy,xx = c['px']; q = c['P']-p; u = np.clip(q[:,1]/h,0,1); nc = c['normal'][yy,xx]; core = nc[:,2]-.55*u+.12*(u<.25)
    ramp = np.array([(0x8a,0x2a,0x18),(0xc0,0x3a,0x16),(0xe9,0x5a,0x1c),(0xf7,0x97,0x26),(0xfe,0xcf,0x55),(0xff,0xf0,0x9a)],np.uint8)
    k = np.digitize(core,(.22,.40,.58,.76,.90)); k[c['idx'][yy,xx]==1] = np.minimum(k[c['idx'][yy,xx]==1],1); rgb = np.zeros((*c['cov'].shape,3),np.uint8); rgb[yy,xx] = ramp[k]; return rgb,c['dp']

def kinds(spec):
    if spec.effects is not None: return tuple(spec.effects)
    inn = INNATE.get(spec.material,()); o = [(k,True) for k in inn if k not in ('mist','darkness')]
    for x in spec.overlays:
        if x in inn or x in ('mist','darkness','vampire','gilt') : continue
        o.append((x,False))
    return tuple(o)

PIXEL_LOCKED = ('hammerhead',)      # heads whose eyes turn square off the pixel grid: drawn with the skull centre on a whole pixel, as on the head boards
def head_pivot(spec, pivot):
    if spec.head not in PIXEL_LOCKED: return pivot
    cam = F.Camera(W,H,pivot,yaw=spec.yaw,pitch=24,scale=G.SCALE,ss=1); xy = cam.to_cam(A._frames(spec.anim,spec.frame)[0])[:2]*[G.SCALE,-G.SCALE]+np.asarray(pivot,float)
    d = np.round(xy+1e-9)-xy; return (pivot[0]+d[0],pivot[1]+d[1])

def render(spec, keep_layers=False, pivot=N.PIVOT):
    spec.validate(); an,fr,yaw = spec.anim,spec.frame,spec.yaw; bone = {'living_bone':True,'living_bone_study':'study'}.get(spec.material,False)
    mk = lambda a,f: A.build(spec.body,spec.head,spec.jaw,spec.antenna,spec.scythe,a,f,bone)
    hpiv = head_pivot(spec,pivot); parts = mk(an,fr); rest = parts if (an,fr)==('idle',0) else mk('idle',0)
    flesh = parts if not bone else A.build(spec.body,spec.head,spec.jaw,spec.antenna,spec.scythe,an,fr); rig = A.rig(flesh,spec.scythe,an,fr)
    gone = lambda k: any(k==r or k.startswith(r+'_') for r in spec.remove)
    names = list(parts)+['environment']; rgb = np.tile(BG,(H,W,1)); dep = np.full((H,W),np.inf); own = np.full((H,W),-1); al = np.zeros((H,W)); layers = {}
    surf = next((SURFACE[o] for o in spec.overlays if o in SURFACE),'') if spec.surface_overlay is None else spec.surface_overlay
    if spec.surface_overlay is None and spec.material in ('thicket','plague','vampire'): surf = surf or spec.material
    def put(c,tile,d,who,alpha=1.,opaque=True,name=''):
        yy,xx = np.nonzero(c['cov']); y,x = yy+c['y'],xx+c['x']; ok = (y>=0)&(y<H)&(x>=0)&(x<W); yy,xx,y,x = yy[ok],xx[ok],y[ok],x[ok]; w = who if np.ndim(who)==0 else np.asarray(who)[ok]
        if keep_layers: layers.setdefault(name,[]).append((y,x,tile[yy,xx],d[yy,xx],w))
        m = d[yy,xx]<dep[y,x]; yy,xx,y,x = yy[m],xx[m],y[m],x[m]; w = w if np.ndim(w)==0 else w[m]; t = tile[yy,xx]
        if alpha==1.: rgb[y,x],dep[y,x],own[y,x],al[y,x] = t,d[yy,xx],w,1.
        else:
            rgb[y,x] = np.round(rgb[y,x]*(1-alpha)+t*alpha).astype(np.uint8); new = al[y,x]==0; al[y,x] = al[y,x]*(1-alpha)+alpha; own[y[new],x[new]] = w if np.ndim(w)==0 else w[new]
    hot = [f[1] for f in F.flames(rig,an,fr)] if 'fire' in spec.overlays else []
    for i,(k,ps) in enumerate(parts.items()):
        if gone(k): continue
        c = N.capture(ps,yaw,rest[k],hpiv if k in ('head','eyes','mandibles','antennae') else pivot); mat = spec.material
        if k=='eyes': tile,d = eye_tile(c,ps,spec.eyes) if not bone else G.layer_image(c,'eye'); put(c,tile,d,i,name=k); continue
        if k.endswith('_steel'): mat = spec.blade or 'steel'
        elif k.endswith('_grip'): mat = spec.hilt
        elif k.endswith('_cord'): mat = 'cord'
        elif k.startswith('arm') and spec.arm_material: mat = spec.arm_material
        elif k=='mandibles' and spec.jaw_material: mat = spec.jaw_material
        if k=='mandibles' and spec.head=='viper':
            yy,xx = c['px']; tile = np.zeros((*c['cov'].shape,3),np.uint8); tile[yy,xx] = np.where((c['idx'][yy,xx]==1)[:,None],(0x19,0x24,0x44),(0x93,0xdf,0xff)); put(c,tile,c['dp'],i,name=k); continue
        hide = not k.endswith(('_steel','_grip','_cord')); tile,d = M.surface(c,mat,surf if hide else '',spec.pattern if hide else '',k)
        if hot and k.startswith(('arm','body')) and hide:
            yy,xx = c['px']; m = (np.min([np.linalg.norm(c['P']-q,axis=1) for q in hot],0)<3.6)&(c['idx'][yy,xx]>1); tile[yy[m],xx[m]] = (0xe9,0x5a,0x1c)
        put(c,tile,d,i,name=k)
    extra = []
    for q,dom in kinds(spec): extra += F.solids(q,flesh,rig,an,fr,yaw,dom)
    accessory_start = len(extra)
    rest_accessories = {}
    if spec.inherit_accessory_materials and spec.accessories:
        rest_flesh = flesh if (an,fr)==('idle',0) else A.build(spec.body,spec.head,spec.jaw,spec.antenna,spec.scythe,'idle',0)
        rest_rig = A.rig(rest_flesh,spec.scythe,'idle',0)
        for a in spec.accessories:
            rest_accessories[a] = F.accessory(a,rest_flesh,rest_rig,'idle',0).prims
    for a in spec.accessories: extra.append(F.accessory(a,flesh,rig,an,fr))
    for layer_index,L in enumerate(extra):
        accessory = layer_index >= accessory_start
        o = L.owner or F.own(L.prims,flesh); j = [i for i,w in enumerate(o) if not gone(w) and (w!='environment' or spec.pools)]
        if not j: continue
        ps = [L.prims[i] for i in j]; o = np.array([names.index(o[i]) if o[i] in names else 0 for i in j]); mat = L.material
        rest_ps = None
        if accessory and spec.inherit_accessory_materials:
            rp = rest_accessories[L.name]
            if len(rp)!=len(L.prims) or any(a.kind!=b.kind for a,b in zip(rp,L.prims)):
                raise ValueError(f'Accessory rest topology changed: {L.name}')
            rest_ps = [rp[i] for i in j]
        c = N.capture(ps,yaw,rest_ps,pivot)
        if L.shader: tile,d = flame_tile(c,L.shader)
        elif mat=='spark': tile = np.zeros((*c['cov'].shape,3),np.uint8); tile[c['cov']] = (0xf7,0x97,0x26); d = c['dp']
        elif mat=='@hide': tile,d = M.surface(c,spec.material)
        elif mat=='@eye': tile,d = G.layer_image(c,'eye')
        elif accessory and spec.inherit_accessory_materials:
            # Biological extensions inherit the dominant hide and existing surface masks.
            # Preserve explicit independent material overrides and equipment layers.
            tile,d = M.surface(c,spec.accessory_material or spec.material,surf,spec.pattern,'arm_accessory' if L.name in F.A3.FORMS else 'body_accessory')
        elif accessory and spec.accessory_material: tile,d = M.surface(c,spec.accessory_material)
        else: tile,d = M.surface(c,mat)
        put(c,tile,d+L.bias,o[c['pid']],L.alpha,name=L.name)
    inn = INNATE.get(spec.material,()); mist = .82 if ('mist' in spec.overlays or 'mist' in inn) else 0.; sh = SHADOW.get(spec.material,.95 if 'darkness' in spec.overlays else 0.)
    if spec.volume is not None: mist,sh = spec.volume
    if 'body' in spec.remove: mist = sh = 0.
    if mist and not sh and spec.volume is None:
        a = F.mist_alpha(rig,dep,yaw,an,fr,flesh,gone if spec.remove else None); rgb = np.rint(rgb*(1-a[...,None])+np.array([211,231,232.])*a[...,None]).astype(np.uint8); al = 1-(1-al)*(1-a)
    elif mist or sh:
        m,s = F.media(flesh,rig,dep,yaw,an,fr,mist,sh,bone=parts if bone else None,gone=gone if spec.remove else None); f = rgb.reshape(-1,3).astype(np.float32); cm = np.array([211,231,232],np.float32); cs = np.array([44,27,65],np.float32); t = 1-al.ravel()
        if bone and sh and spec.volume is None: s = s/sh      # bone wisps are authored at full strength, dark core with violet rim
        for j in range(m.shape[1]-1,-1,-1):
            a,b = m[:,j],s[:,j]; k = a+b
            if bone: cs = np.array([24,17,33.])+(np.array([105,67,136.])-np.array([24,17,33.]))*np.exp(-b*3)[:,None]
            col = (a[:,None]*cm+b[:,None]*cs)/np.maximum(k[:,None],1e-9); q = 1-np.exp(-k); f = f*(1-q[:,None])+col*q[:,None]; t = t*(1-q)
        rgb = np.rint(f).clip(0,255).astype(np.uint8).reshape(H,W,3); al = (1-t).reshape(H,W)
    if spec.material=='ghost': rgb = G.ghostify(rgb); al = al*.66
    return Frame(rgb,al,dep,own,names,layers)

def rgba(frame):
    """Transparent sprite: removes the review background from partially covered pixels."""
    a = frame.alpha[...,None]; c = np.where(a>0,(frame.rgb-(1-a)*BG)/np.maximum(a,1e-6),0); return np.dstack([np.clip(np.rint(c),0,255),np.rint(frame.alpha*255)]).astype(np.uint8)
FACINGS = {'front':0,'right':90,'left':-90,'rear':180}
