"""Surface materials.

Two original pipelines coexist, and each material keeps the one it was authored in:

INDEXED   gold, silver, bronze, ruby, sapphire, amethyst, jade, stone_slab, pure_ice,
          living_flame, chitin. These repaint the finished five-tone sprite index using a
          world/rest-space field. Constants were recovered from the original boards.
SAMPLED   every material-gallery hide. These shade each of the four rays per pixel and
          keep the most representative one. Source survived and is used verbatim.
"""
import numpy as np
from . import natural_chitin as NC
import mantis_material_gallery as G
import mantis_living_darkness, mantis_living_ink, mantis_thicket_large_blossoms
for _m in (mantis_living_darkness, mantis_living_ink, mantis_thicket_large_blossoms): _m.install_shader()
G.P['bone_living'] = G.pal('49352b','8e7459','ac9069','c0a477','dfc79c','f3e3bd','fff4d9')   # final six-form Living Bone palette
G.P['bone_study'] = G.pal('49352b','6f523b','977b58','c0a477','dfc79c','f3e3bd','fff4d9')     # palette of the original Living Bone board
G.P['flower_center'] = G.pal('795035','9a6537','bf8642','e2ac55','f0c86c','ffe49c','fff1bf')
G.P['wing'] = G.pal('263523','455a36','627746','82965b','a7b67b','d3dca9','eef2cf')
G.P['shell'] = G.pal('242c15','424d25','65743b','85984d','b0bd69','d2d98b','ecefba')
G.P['guard'] = G.pal('263119','43512a','66753b','87964e','b3bc70','d3db97','f0f3c1')
G.P['violet_hide'] = G.pal('251830','3e2849','5a3865','754c7e','956597','b684ae','b684ae')

def _pal(s):
    c = s.split(); c += [c[-1]]*(7-len(c)); return G.pal(*c)
# outline, five tones, sheen. Exact swatches read from the original boards.
RAMPS = {
 'chitin':   _pal('251e0b 394e22 4d602c 627337 768543 88974f'),
 'arm_chitin': _pal('2f2510 4c612f 65783c 808f4b 99a65a b0bc69'),
 'pale_chitin': _pal('341a17 6c5c40 85784f 9f9660 b8b172 d2c985'),
 'gold':     _pal('372313 684019 a76b20 d7a12d f6ce57 fff0a2 fffce3'),
 'bronze':   _pal('302220 593526 8b573a b67e48 e3ae72 f8d7a0 fff0c9'),
 'silver':   _pal('252b39 48546c 79899d aebbc8 dae3e9 f3f8ff ffffff'),
 'ruby':     _pal('330e20 66142f 9e1d43 cc2b50 ef526e ff92a2 ffe3df'),
 'sapphire': _pal('111d3a 19396b 2657a0 387fcd 6aace9 a9d9ff e4f7ff'),
 'royal_sapphire': _pal('101932 142b61 1f4194 2b59bd 427be2 73a1f2 b9d5ff'),
 'amethyst': _pal('291c42 49316e 6c489a 9863c4 c18ce4 e0bdf5 f9e8ff'),
 'jade':     _pal('102420 1c4536 276548 358f63 59b881 94daa9 dafbda'),
 'stone_slab':  _pal('2e2624 595049 70665b 857b70 999083 aca69a'),
 'pure_ice':    _pal('2d3b5a 687f91 84a0b4 9fc1d4 bde6f9 c4f0fd e6f9ff'),
 'living_flame': _pal('251e0b 461a18 702115 a02f10 c24416 e9681e fecf55'),
 'steel':    _pal('333944 78848d 97a5ae b6c6cf d6e8f0 e5faff'),
 'brass':    _pal('3d1012 7e5433 9c7243 b99454 d7b166 f4cb78'),
 'brass_regent': _pal('411315 885e3a a77f4c c7a35f e7c373 ffd883'),
 'cord':     _pal('160c0e 3e2f28 4c3c34 5b4a40 6a584c 6a584c'),
 'blade_gold': _pal('490808 986027 bb8636 dfb146 ffd256 ffd35c'),
 'blade_ruby': _pal('330e20 841735 ad1e3d c12543 d8314d eb485b'),
}
RAMPS.update({k:v[0] for k,v in NC.PALETTES.items()})
METAL, GEM = ('gold','silver','bronze'), ('ruby','sapphire','amethyst','royal_sapphire')
PLAIN = ('chitin','arm_chitin','pale_chitin','steel','brass','brass_regent','cord','blade_gold','blade_ruby')
INDEXED = METAL+GEM+('jade','stone_slab','pure_ice','living_flame')+PLAIN+NC.NAMES
# public name -> gallery key
ALIAS = {'natural':'natural','stone':'stone','ice':'ice','fire':'fire','thunder':'thunder','mist':'mist','plague':'plague','ghost':'ghost','vampire':'vampire',
         'thicket':'thicket','living_wood':'living_wood','blossoming_thicket':'living_wood','living_ink':'wet_ink','heartless':'eclipse','living_darkness':'shadow_flow',
         'hollow_night':'hollow_night','living_bone':'bone_living','living_bone_study':'bone_study','thousand_eyed':'void','thousand_eyed_study':'violet_hide',
         'ink_gallery':'ink','darkness_gallery':'darkness','bone_gallery':'bone','jade_gallery':'jade','gold_gallery':'gold','silver_gallery':'silver','bronze_gallery':'bronze',
         'ruby_gallery':'ruby','sapphire_gallery':'sapphire','amethyst_gallery':'amethyst'}

# ---------------------------------------------------------------- recovered fields
_A = np.array([12.9898,78.233,37.719])
def _h(c):
    x = np.sin(c@_A)*43758.5453; return x-np.floor(x)
def cells(X, size):
    """Original facet/slab cells: nearest, second nearest seed distance and the cell's own value."""
    g = np.floor(X/size); f1 = np.full(len(X),1e9); f2 = f1.copy(); cid = np.zeros((len(X),3))
    for i in (-1,0,1):
        for j in (-1,0,1):
            for k in (-1,0,1):
                c = g+np.array([i,j,k],float); d = np.linalg.norm(X-(c+np.stack([_h(c),_h(c+17.3),_h(c+41.7)],1))*size,axis=1); m = d<f1
                f2 = np.where(m,f1,np.minimum(f2,d)); cid = np.where(m[:,None],c,cid); f1 = np.where(m,d,f1)
    return f1,f2,_h(cid+3.1)
def reflection(X):
    """Broad reflected band shared by all polished metals and gems."""
    x,y,z = X.T; return np.sin(.19*x+.24*y+.19*z+.35*np.sin(.15*y-.13*z))
def nephrite(X):
    x,y,z = X.T; return np.sin(.22*y+.16*z+.25*np.sin(.31*x))+.55*np.sin(.31*x-.19*z+.35*np.sin(.29*y))
def nephrite_glint(X):
    x,y,z = X.T; return np.sin(.394*y-.447*z+1.09+.78*np.sin(.338*x-.744))

def slots(mat, I, X, owner='body', xy=None):
    """I: base tone 2..6 per covered pixel. X: rest-space surface point. Returns palette slots (8 = hot seam, 9 = core)."""
    I = np.asarray(I); s = I.copy()
    if not len(I): return s
    if mat in METAL:
        w = reflection(X); s = np.where(I==3,2,I)
        mid = (I==4)|(I==5); s = s-(mid&(w<-.5))+(mid&(w>.55))+((I==4)&(w>.55)&(w<.86))+((I==6)&(w>.6))
    elif mat in GEM:
        w = reflection(X); v = cells(X,8.5)[2]
        s = np.clip(I+(v>.68).astype(int)-(v<.235)-((I<5)&(w<-.65)),2,7); s = np.where((I==5)&(v>.865)&(w>.35),7,s)
    elif mat=='jade':
        q = nephrite(X); g = (q>.45)&(nephrite_glint(X)>.8)
        s = I-((q<-.55)&(I>2))+((q>.73)&(I<6))+(g&(I>3)); s = np.clip(s,2,7)
    elif mat=='stone_slab':
        f1,f2,v = cells(X,5.2); s = np.clip(I+(v>.68).astype(int)-(v<.28),2,6); s = np.where(f2-f1<.48,2,s)
    elif mat=='pure_ice':
        f1,f2,v = cells(X,5.6); s = np.clip(np.where(v>.51,I+1,I-1),2,6); s = np.where(f2-f1<.40,7,s)
    elif mat=='living_flame':
        s = np.where(hot_seam(X,owner),np.where(_dither(xy),9,8),I)
    return s
def seam(X): f1,f2,_ = cells(X,5.2); return f2-f1<.48
def hot_seam(X, owner): return seam(X) if owner.startswith(('body','arm')) else np.zeros(len(X),bool)
def _dither(xy, mat='living_flame'): return (xy[0]+xy[1])%4==3 if mat=='living_flame' else (xy[0]-xy[1])%3==0   # ordered dither between two hot tones
HOT = {'living_flame':{8:(0xf7,0x97,0x26),9:(0xfe,0xcf,0x55)},'stone':{8:(0xd7,0x4f,0x19),9:(0xf8,0x96,0x38)}}

def indexed(c, mat, owner='body', fill=''):
    """Colour tile for an INDEXED material; `fill` = fire or frost packs the stone seams."""
    yy,xx = c['px']; I = c['idx'][yy,xx]; m = I>1; X = c['R'][m]; xy = (xx[m]+c['x'],yy[m]+c['y']); s = np.ones(len(I),int); s[m] = slots(mat,I[m],X,owner,xy)
    col = RAMPS[mat][np.minimum(s,7)].copy()
    if mat in NC.NAMES: col[m] = NC.paint(mat,s[m],X,owner)
    for k,v in HOT.get(mat,{}).items(): col[s==k] = v
    if mat=='stone_slab' and fill and m.any():
        e = np.zeros(len(I),bool)
        if fill=='fire':
            e[m] = hot_seam(X,owner); d = np.zeros(len(I),bool); d[m] = _dither(xy,'stone'); col[e&~d] = HOT['stone'][8]; col[e&d] = HOT['stone'][9]
        else: e[m] = seam(X); col[e] = (0xde,0xf6,0xfb)
    rgb = np.zeros((*c['cov'].shape,3),np.uint8); rgb[yy,xx] = col; return rgb

def frost_dusting(c):
    """Exposed-surface deposits. Model-space approximation of the Chitin + Frost study (the original dusting field is not recovered)."""
    yy,xx = c['px']; I = c['idx'][yy,xx]; N = c['normal'][yy,xx]@c['cam'].cam_basis; v = cells(c['R']+7.7,4.2)[2]
    return (N[:,1]+.6*(v-.5)>.60)&(I>1), I

def surface(c, material, overlay='', pattern='', owner='body'):
    """Colour tile and depth for one captured layer. Dominant hide + secondary overlay + pattern."""
    if material in INDEXED:
        fill = overlay if material=='stone_slab' and overlay in ('fire','frost') else ''
        base = indexed(c,material,owner,fill)
        if overlay in ('','mist','darkness') or fill: ov = ''
        else: ov = overlay
        if overlay=='frost' and not fill:
            hit,I = frost_dusting(c); yy,xx = c['px']; pal = np.array([(0,0,0),(0,0,0),(0x8f,0xb0,0xc4),(0xa2,0xc1,0xce),(0xa2,0xc1,0xce),(0xbe,0xe9,0xf8),(0xbe,0xe9,0xf8)],np.uint8)
            base[yy[hit],xx[hit]] = pal[I[hit]]; ov = ''
        if not ov and not pattern: return base,c['dp']
        # Sampled overlays and patterns keep their own masks and colours over the polished hide.
        a,_ = G.shade(c,'natural',ov,pattern); b,_ = G.shade(c,'natural','',''); on = (a!=b).any(-1)
        shape,h = c['shape'],c['hit']; raw = np.repeat(base[:,:,None].astype(np.float32),4,axis=2).reshape(-1,3); sub = raw[h]; sub[on] = a[on]; raw[h] = sub; raw[~h] = 0
        raw = raw.reshape(*shape,3); h4 = h.reshape(shape); avg = raw.sum(-2)/np.maximum(h4.sum(-1)[...,None],1)
        dif = np.where(h4,((raw-avg[...,None,:])**2).sum(-1),np.inf); out = np.take_along_axis(raw,dif.argmin(-1)[...,None,None],2)[:,:,0].astype(np.uint8)
        out[c['outline']&c['cov']] = RAMPS[material][1]; return out,c['dp']
    if material in ('living_bone','living_bone_study'):      # same bone shader, body-form palette
        keep = G.P['bone']; G.P['bone'] = G.P[ALIAS[material]]
        try: return G.layer_image(c,'bone',overlay,pattern)
        finally: G.P['bone'] = keep
    return G.layer_image(c,ALIAS.get(material,material),overlay,pattern)

def swatch(material):
    return (RAMPS[material] if material in INDEXED else G.P[ALIAS.get(material,material)])[1:]
