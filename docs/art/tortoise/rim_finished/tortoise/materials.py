"""Great Tortoise natural material palettes and local-coordinate pigments."""
import numpy as np
from . import anatomy as A, paint as P
skins={
 'night':('10141d 1b2230 293445 394759 4b5a6a 61707d 61707d','plain',None),
 'reeves':('171e19 26332a 3e4a38 57664a 758565 9fae82 9fae82','stripe','7d7638 a49b50 c1b968 d4cb83 e2d99b f0e7b4 f0e7b4'),
 'coin':('34231c 633e29 905330 b66a3a d48e4c e9b770 e9b770','goldhead','5c4429 856135 ad883f d0ae55 e5ca77 f3dda0 f3dda0'),
 'terrapin':('202b31 434e54 67767c 8d9da0 b3c3c2 d7ded3 d7ded3','speckle','11191d 263137 354147 49565b 566669 718281 718281'),
 'wood':('211e1b 3a352b 50493a 6f6450 887b60 a79a77 a79a77','redleg','46251b 713923 9d4b2a c16532 dc8647 efab64 efab64'),
 'radiated':('392e20 6c5430 957541 b99a5b d5b97c ebd39c ebd39c','darkcap','171b17 252b23 3c4434 505843 6b7258 818569 818569'),
 'painted':('15201d 25342c 354c39 49664b 63825a 82a471 82a471','stripe','544c24 847530 b8a147 d7bb55 ebd574 f8e79a f8e79a'),
}
shells={
 'moon_terrain':('1b202a 39404d 636b77 92999f c2c5c6 e1e1d8 e1e1d8','lunar_terrain','1b202a 29313e 434d5c 626e7b 818e9b 9fa9b0 9fa9b0'),
 'moon_highlands':('222631 424956 727985 a0a6ad c7cbd0 e2e3de e2e3de','maria','181f29 343b47 535c69 777f8a 929aa4 b0b7be b0b7be'),
 'lunar_stone':('181b22 343944 505765 747e8c 9ba5b0 c4cbd1 c4cbd1','plain',None),
 'reeves':('1b1a15 383023 514631 6d6044 8d7e59 b0a276 b0a276','plain',None),
 'coin':('2f1b14 503023 784729 a46b38 c48c4e e1b66d e1b66d','bands','151711 24271b 383726 4e4b2c 69633b 81794b 81794b'),
 'box':('201a14 3e2b1e 62432a 815632 9e7540 b98f50 b98f50','box','62401d 996123 c38b32 dca846 e8bf60 f4d581 f4d581'),
 'terrapin':('232321 3e4038 575d50 767c68 95977d b3b094 b3b094','rings','4a3523 765033 a17847 bd9559 d8b678 e7ca92 e7ca92'),
 'painted':('171d18 29392d 3b4c36 52613b 6a7447 85905b 85905b','edge','431e1a 702923 a43b2c ce5438 e57a51 f1a36d f1a36d'),
 'spotted':('171e22 29343b 3c4a50 505e61 68767a 859396 859396','spots','66501d 907026 c6a233 e5bf47 f0d46a fce99c fce99c'),
 'radiated':('1b1b16 302e23 454331 5c5940 736b4b 8f805c 8f805c','rays','5b461d 896624 b89036 dbb345 efd16a f9e6a0 f9e6a0'),
}
# Experimental gem finishes, shell-local facet shading.
GEMS={
 'ruby':'260e1b 59152a 90273a c83c52 f16a79 ffa9a3 ffe3d5',
 'sapphire':'101a35 1b3468 2854a1 417fd1 77b9fa b5e3ff e6f7ff',
 'jade':'102c29 1b5141 2f8261 51ac7f 83d5a1 b7ecc2 e2ffe5',
 'amethyst':'251433 45255d 734096 a464c6 d295ef ebc8ff fbf0ff',
 'amber':'38200f 714018 ab671e d89532 f7c55b ffe8a0 fff5d3',
 'aquamarine':'102c38 1b526a 288ba1 4ebec9 81e3e5 c3f7f3 eafffb',
 'garnet':'2b111b 501d2d 803448 b04960 d97783 f1a8ae ffe0df',
 'topaz':'382b13 6a5020 a07c2f cfa64b f0d17b ffeab4 fff7dd',
 'obsidian':'10131d 25283c 3b405a 555e7e 818eae b3c2d9 e8f1ff',
}
shells.update({k:(v,'gem',None) for k,v in GEMS.items()})
# Opt-in gem skin and independent claw finishes; original defaults untouched.
skins.update({k:(v,'gem',None) for k,v in GEMS.items()})
claw_materials = dict(GEMS, darkness='100d19 191225 271a3a 41245c 653889 9e65c7 bfa1e8')

# Tail materials share the renderer's existing palette families. The optional
# unified palette keeps the sculpted finishes readable as lighter/darker bands.
# Steel is a separate neutral-metal tail study, not a replacement for other slots.
tail_materials = tuple(dict.fromkeys(('inherit',*skins,*shells,*claw_materials,'steel')))
TAIL_METALS={'steel':'141c23 34434d 586a74 84929a b5c2c7 e4eaea ffffff'}

def paint_tail_material(c,p,model):
    name=getattr(model['spec'],'tail_material',None)
    if name is None:return p
    inherit=name=='inherit'
    if inherit:name=model['spec'].skin_material
    if name is None:pal=P.PAL['skin'];kind='plain'
    elif name in GEMS:pal=P.ramp(GEMS[name]);kind='gem'
    elif name in TAIL_METALS:pal=P.ramp(TAIL_METALS[name]);kind='metal'
    elif name in skins:pal=P.ramp(skins[name][0]);kind=skins[name][1]
    elif name in shells:pal=P.ramp(shells[name][0]);kind=shells[name][1]
    else:pal=P.ramp(claw_materials[name]);kind='darkness'
    marks=np.array([pr.get('tail_finish','') for pr in model['prims']]+[''])
    finish=marks[np.clip(c['pid'],-1,len(marks)-1)]
    # The tiny eye remains a functional contrast feature, even when the serpent tail is gemstone.
    m=c['cov']&(p['owner']=='tail')&(finish!='serpent_eye'); ink=c['border']|c['crease']
    if not m.any():return p
    raw=c['light'];t=P.tones(raw)
    if kind=='gem':t=gem_body_tones(c,p)
    elif kind=='metal':
        # Polished bands on hard edges, local normal response on flexible shaft.
        t=np.clip(np.floor(2.3+4.4*(raw-.35)).astype(int),1,5)
        t[(raw>.79)&(finish!='')]=6
    elif kind=='darkness':
        x,y,z=np.moveaxis(c['loc'],-1,0); field=np.sin(.65*z+.58*x+1.5*np.sin(.55*y-.35*z))
        t=np.clip(np.floor(1.0+2.9*raw+1.4*(field>.63)).astype(int),1,5)
    hard=np.isin(finish,('carapace','obsidian','briar'))
    bright=np.isin(finish,('brass','silver','venom','dragon','amethyst','cyan_crystal','flame','spirit','leaf')) | ((c['grp']==A.CLAW)&(finish==''))
    # Contrast is tonal, not an unrelated hue: tip remains legible in the same material family.
    t=np.where(hard,np.maximum(1,t-1),t)
    t=np.where(bright,np.minimum(len(pal)-1,t+1),t)
    t=np.clip(t,1,len(pal)-1)
    p['rgb'][m]=pal[t[m]]
    p['rgb'][m&ink]=pal[0]
    return p

def gem_body_tones(c, p):
    # Broad optical cuts defined in anatomical rest coordinates. Preserve actual wrinkle lighting.
    x,y,z=np.moveaxis(c['loc'],-1,0)
    a=np.arctan2(y+.18*z,x+.12*z)
    sector=np.floor((a+np.pi)*3/np.pi)
    f=np.cos((sector+.5)*np.pi/3-1.1)
    band=(z+.42*x-.25*y)/8.; u=band-np.floor(band)
    raw=c['light']; t=p['tone']
    v=2.55+3.1*(raw-.45)+1.25*f+.42*np.where(u>.58,1.,-1.)+.30*(t-3)
    tone=np.clip(np.floor(v).astype(int),1,5)
    tone[(f>.65)&(raw>.64)&(u>.49)&(u<.78)&(t>=4)]=6
    return tone

def paint_claw_material(c, p, material):
    if material is None: return p
    mask=c['cov']&(c['grp']==A.CLAW)
    ink=c['border']|c['crease']; pal=P.ramp(claw_materials[material])
    if material=='darkness':
        # Violet currents fixed to foot-local surface, no change to claw geometry.
        x,y,z=np.moveaxis(c['loc'],-1,0)
        field=np.sin(.65*z+.58*x+1.5*np.sin(.55*y-.35*z))
        t=np.clip(np.floor(1.1+2.15*c['light']+1.65*(field>.63)+.45*(field>.91)).astype(int),1,5)
    else: t=gem_body_tones(c,p)
    p['rgb'][mask]=pal[t[mask]]
    p['rgb'][mask&ink]=pal[0]
    return p

combos=[('01','Reeves pond turtle','reeves','reeves'),('02','Golden coin turtle','coin','coin'),('03','Eastern box inspired','wood','box'),('04','Diamondback terrapin','terrapin','terrapin'),('05','Painted turtle','painted','painted'),('06','Radiated tortoise','radiated','radiated'),('07','Coin × diamondback','coin','terrapin'),('08','Reeves × spotted','reeves','spotted'),('09','Diamondback × coin','terrapin','coin'),('10','Reeves × eastern box','reeves','box')]
def spots(q,spacing,r):
    v=q/spacing; cell=np.floor(v); d=np.full(q.shape[:-1],99.)
    for i in (-1,0,1):
      for j in (-1,0,1):
       for k in (-1,0,1):
        cc=cell+np.array([i,j,k]); phase=cc@np.array([127.1,311.7,74.7]); h=np.stack([np.sin(phase*1.0),np.sin(phase*1.31+8),np.sin(phase*1.71+3)],-1)*43758.5453; off=h-np.floor(h); d=np.minimum(d,np.linalg.norm(v-cc-.2-.6*off,axis=-1))
    return d<r/spacing

def gem_rim_mask(c,model):
    S=model['shell']; ids=c['scute']
    return (c['rim']<0)|((ids>=S.ni)&(ids<S.ni+S.nm))|((not bool(S.rimseg))&(c['rim']>=0)&(c['rim']<=S.mw))

def paint_natural(c,model,skin,shell):
    s,stype,saccent=skins[skin] if skin else (None,None,None); sh,htype,haccent=shells[shell] if shell else (None,None,None); sr=P.ramp(s) if s else P.PAL['skin']; hr=P.ramp(sh) if sh else P.PAL['shell']
    pal=dict(P.PAL,skin=sr,shell=hr)
    if skin: pal.update(beak=sr[[0,1,2,2,3,3,3]],horn=P.ramp('211d16 776b51 b2a17a dfcfa5 e6d7b2 f1e4c5 f1e4c5'))
    p=P.paint(c,model,pal); rgb=p['rgb']; t=p['tone']; own=p['owner']; g=c['grp']; q=c['loc']; x,y,z=np.moveaxis(q,-1,0); cov=c['cov']; ink=c['border']|c['crease']; sk=cov&(g==A.SKIN)&~ink; hd=np.isin(own,['head','jaw','beak']); neck=own=='neck'; leg=np.char.endswith(own.astype(str),'_leg'); mask=np.zeros(cov.shape,bool)
    if stype=='stripe':
      a=np.arctan2(y,x); mask=sk & (((neck|leg)&(np.cos(5*a+.20*np.sin(z*.25))>.72)) | (hd&(np.cos(y*1.0+.15*z)>.77)&(np.abs(x)>3)))
    elif stype=='goldhead': mask=sk & (hd & ((y>2.2)|(y<-1.6)|((np.abs(x)>4)&(np.abs(y)<.8))))
    elif stype=='speckle': mask=sk&spots(q,4.8,1.35)
    elif stype=='redleg': mask=sk&((neck&(y<1.4))|(leg&(np.cos(z*.21+y*.2)>.35)))
    elif stype=='darkcap': mask=sk&hd&(y>2.5)
    if stype=='gem':
      region=sk & np.any(rgb!=sr[0],axis=-1) & (p['which']=='skin')
      gt=gem_body_tones(c,p); rgb[region]=sr[gt[region]]
      # Eyelid skin inherits sapphire, but the iris and pupil keep their existing design.
      lids=cov&(g==A.EYE)&~ink&np.all(rgb==sr[t],axis=-1)
      rgb[lids]=sr[gt[lids]]
    # never recolor the original mouth/nostril/outline ink
    if saccent:
      mask &= np.any(rgb!=sr[0],axis=-1); rgb[mask]=P.ramp(saccent)[t[mask]]
    m=cov&(g==99)&~ink&(c['yl']>-.2); cen=c['cen']; accent=np.zeros(cov.shape,bool)
    if htype=='bands': accent=(np.abs(x)<3.4)|(np.abs(np.abs(x)-model['spec'].shell.W*.57)<2.3)
    if htype=='rings': accent=(np.cos(cen*2*np.pi*2.2)>.32)&(cen>.12)
    if htype=='edge': accent=(c['yl']<4.6)&(np.cos(z*.48)>.0)
    if htype=='maria':
      u=x/model['spec'].shell.W; v=z/model['spec'].shell.Lf
      field=np.sin(5.5*u+1.3*np.sin(5*v))+np.cos(6*v-2*u)+.38*np.sin(12*u+8*v)
      accent=(field>1.05)&(c['yl']>5)
    if htype=='lunar_terrain':
      # Broad, irregular basalt maria plus sparse smaller mottling. Shell-local pigment only.
      u=x/model['spec'].shell.W; v=z/model['spec'].shell.Lf; h=y/model['spec'].shell.H
      field=(.94*np.exp(-((u+.46)**2/.19+(v-.28)**2/.17))+.93*np.exp(-((u-.38)**2/.23+(v+.31)**2/.18))+.62*np.exp(-((u-.18)**2/.07+(v-.72)**2/.11)))
      field+=.11*np.sin(17*u+7*v+2*h)+.10*np.sin(11*v-9*u)+.065*np.cos(29*u-13*v+3*h)
      accent=(field>.62)&(c['yl']>3)
      # Recover actual small-scale crater lighting lost to the normal plate smoothing.
      S=model['shell']; crater_zone=np.zeros(cov.shape,bool)
      for i in range(S.crater_count):
          a=np.array(S.craters[i]); d=q-a[:3]; dn=d@a[4:]; rr=np.sqrt(np.maximum(0,(d*d).sum(-1)-dn*dn))/a[3]
          crater_zone|=(rr<1.14)&(np.abs(dn)<8.)
      detail=crater_zone&m&(t>1)
      raw=P.tones(np.clip((c['light']-.5)*1.65+.40,0,1))
      t=t.copy(); t[detail]=np.clip(raw[detail],1,5); rgb[detail]=hr[t[detail]]
      # Dim a few highland patches one tone; no painted crater outlines.
      mottled=(np.sin(21*u+9*v)*np.cos(17*v-6*u)>.66)&~accent&m&(t>2)
      rgb[mottled]=hr[t[mottled]-1]
    if htype=='spots': accent=spots(q,11.,2.1)
    if htype in ('box','rays'):
      S=model['shell']; seed=np.array([list(S.s[i]) for i in range(S.ni)]); idx=np.clip(c['scute'],0,S.ni-1); d=q-seed[idx]; dx,dy,dz=np.moveaxis(d,-1,0); ang=np.arctan2(dz,np.sign(x)*np.sqrt(dx*dx+dy*dy));
      if htype=='box': accent=((np.cos(4*ang+idx*1.9)>.40)&(cen>.19))|(cen>.75)
      else: accent=(np.cos(7*ang+idx*.31)>.55)|(cen>.82)
    if htype in ('rings','box','rays') and not model['spec'].shell.scutes: accent=np.zeros(cov.shape,bool)
    if htype=='gem':
      # Every shell surface shares the gem finish; classify the blades separately
      # from marginal scutes because the blade reports the first marginal ID.
      S=model['shell']; seeds=np.array([list(S.s[i]) for i in range(S.ni+S.nm)])
      idx=np.clip(c['scute'],0,len(seeds)-1); d=q-seeds[idx]; dx,dy,dz=np.moveaxis(d,-1,0)
      theta=np.arctan2(dz,dx+.28*dy)+idx*.73
      sector=np.floor((theta+np.pi)*3/np.pi).astype(int)%6
      facet=np.cos((sector+.5)*np.pi/3-1.1)
      raw=c['light']; blade=(c['rim']<0)&m
      rim=gem_rim_mask(c,model)&m&~blade
      inner=m&~blade&~rim&(c['scute']>=0)&(c['scute']<S.ni)&(cen>.12)
      # Stronger contrast and selective near-white specular facets.
      shade=np.clip(np.floor(2.35+3.5*(raw-.40)+1.55*facet+.50*(cen>.66)).astype(int),1,5)
      rgb[inner]=hr[shade[inner]]
      glint=inner&(facet>.63)&(raw>.63)&(cen>.34)&(cen<.72)
      rgb[glint]=hr[6]
      # Marginal plates have their own small cut faces. On a smooth rim,
      # use broad angular cuts instead of introducing false scute seams.
      ang=np.arctan2(x,z)
      phase=(ang+np.pi)*12/np.pi; u=phase-np.floor(phase)
      smooth=not bool(S.rimseg)
      rf=np.where(u<.44,-.85,np.where(u<.79,.95,.15)) if smooth else facet
      rc=np.clip(c['rim']/max(S.mw,1.),0,1)
      rshade=np.clip(np.floor(2.5+3.2*(raw-.42)+1.5*rf+.35*(rc>.45)).astype(int),1,5)
      rgb[rim]=hr[rshade[rim]]
      rglint=rim&(rf>.6)&(raw>.64)&((u>.48)&(u<.72) if smooth else (cen>.28)&(cen<.69))
      rgb[rglint]=hr[6]
      # Blade facets follow the actual tooth angular phase and bevel distance.
      # Virtual optical facet normals are a material effect, not added geometry.
      if S.blade_width>0:
        phase=(ang+np.pi)*S.blade_count/(2*np.pi); f=phase-np.floor(phase)
        side=np.where(f<S.blade_sweep, -1., 1.)
        wing=np.where(f<S.blade_sweep,f/S.blade_sweep,(1-f)/(1-S.blade_sweep))
        edge=np.clip(-c['rim']-1,0,1)
        # Keep the two faces anchored to the tooth, with a third narrow bevel cut.
        tangent=np.stack([np.cos(ang),np.zeros_like(ang),-np.sin(ang)],-1)
        radial=np.stack([np.sin(ang),np.zeros_like(ang),np.cos(ang)],-1)
        vn=.82*np.array([0.,1.,0.])+.65*side[...,None]*tangent+.30*radial
        vn=np.where((edge<.88)[...,None],.50*np.array([0.,1.,0.])+.40*side[...,None]*tangent+.80*radial,vn)
        vn/=np.maximum(np.linalg.norm(vn,axis=-1,keepdims=True),1e-6)
        frame=model['frames']['body']; world=vn@frame.R.T
        cam=c['cam']; camera=np.stack([world@cam.right,world@cam.up,-world@cam.fwd],-1)
        reflect=camera@P.N.S3.LIGHT
        value=2.4+2.8*reflect+1.5*(raw-.55)+.45*side
        bshade=np.clip(np.floor(value).astype(int),1,5)
        rgb[blade]=hr[bshade[blade]]
        # Narrow broken edge highlights and one bright face near each tooth tip.
        shine=blade&(reflect>.56)&(raw>.44)&(((edge<.48)&(wing>.25))|((edge>.88)&(wing>.63)&(wing<.90)&(reflect>.83)))
        rgb[shine]=hr[6]
    if haccent:
      m &= accent & (t>1); rgb[m]=P.ramp(haccent)[t[m]]
    return p


def material_ids():
    """Stable IDs, not probabilities. Callers may select either slot independently."""
    return {"skin": tuple(skins), "shell": tuple(shells), "claw": tuple(claw_materials), "tail":tail_materials}

def paint_selected(c, model):
    """Species-wide selection; no geometry changes, no implicit random pairing."""
    spec = model['spec']
    skin, shell = spec.skin_material, spec.shell_material
    scute, rim = spec.scute_material, spec.rim_material
    claw = spec.claw_material
    for slot, value, registry in [('skin',skin,skins),('shell',shell,shells),('scute',scute,shells),('rim',rim,shells),('claw',claw,claw_materials)]:
        if value is not None and value not in registry:
            raise ValueError(f'Unknown tortoise {slot} material: {value}')
    if not any((skin,shell,scute,rim)):
        return paint_claw_material(c,P.paint(c,model),claw)
    # A None slot uses the original palette. Scutes/rim inherit shell by default.
    p = paint_natural(c,model,skin,shell)
    # Original beak/claw colours retained for study parity when a material is selected.
    rim_region=gem_rim_mask(c,model)
    for override, mask in ((scute, (c['scute']>=0)&(c['scute']<model['shell'].ni)&~rim_region),
                           (rim, rim_region)):
        if override is not None and override != shell:
            region = c['cov'] & (c['grp']==99) & mask
            other = paint_natural(c,model,skin,override)
            p['rgb'][region] = other['rgb'][region]
    return paint_claw_material(c,p,claw)
