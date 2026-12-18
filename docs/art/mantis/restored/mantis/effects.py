"""Physical secondary geometry and participating media, each primitive tagged with the part that owns it."""
import numpy as np
import mantis_material_gallery as G
import mantis_living_ink as Ink, mantis_thicket_large_blossoms as Th, mantis_compound_refine as Eyes
import mantis_accessory_review as A1, mantis_accessory_review_2 as A2, mantis_scythe_accessories as A3, mantis_accessory_fit as A4
import mantis_volumetric_mist as Mist, mantis_mist_darkness as Both, mantis_bone_darkness as BoneDark
from render_accepted_blossoms import blossom_centers
from sdf3d import Camera, layer_sdf
from scipy.special import erf

class Layer:
    """Opaque or translucent solid effect. owner[i] is the part that primitive i is attached to."""
    def __init__(self,name,prims,material,alpha=1.,owner=None,shader=None,bias=0.):
        self.name,self.prims,self.material,self.alpha,self.shader = name,prims,material,alpha,shader
        self.owner,self.bias = owner,bias   # bias: how far behind its root the effect is seated along the view ray
def own(prims, parts):
    """Attach each primitive to the part its root is seated in."""
    keys = [k for k in parts if parts[k]]; P = np.array([np.asarray(p.args[0],float) for p in prims])
    d = np.stack([layer_sdf(parts[k],P) for k in keys]); return [keys[i] for i in d.argmin(0)]
def _chained(prims, owner, n):
    for i in range(0,len(prims),n): owner[i:i+n] = [owner[i]]*len(owner[i:i+n])   # droplets stay with the neck they hang from
    return owner

def flames(rig, anim, frame, body=False):
    """Teardrop flames of the Fire study: deep red rim, orange body, pale core. Each is rooted just behind an elbow or the abdomen
    crest, the whole creature is in front of it, and the root shows only as a hot stain on the nearest plate."""
    a = G.anchors(rig,anim,frame); ph = 2*np.pi*frame/6; out = []; up = G.v(0,3.4,0); R = [(a[2][0]+G.v(0,0,2.),7.,2.5),(a[4][0]+up,7.2,2.9),(a[5][0]+up,11.4,3.3)]
    if body: R.append((a[0][0]+G.v(0,0,2.),6.5,2.1))
    for i,(p,h,w) in enumerate(R):
        s = (-1,1,1,-1)[i]; h = h*(1+.08*np.sin(ph+i*2.1)); sway = .7*np.sin(ph+i*1.7)
        m = p+G.v(s*.1+sway*.2,h*.36,0); t = p+G.v(s*.35+sway,h,.1)
        out.append(([G.C('flame',p,m,w,w*.72),G.C('flame',m,t,w*.72,.10)],p,h,w,t+G.v(1.4+sway*.5,5.5+1.8*(frame%3)/3,0)))
    return out

def solids(kind, parts, rig, anim, frame, yaw, dominant):
    """Effect layers for a material. `dominant` = the material is the hide itself."""
    gal = {'jade':'jade_gallery','gold':'gold_gallery','bone':'bone_gallery','ink':'ink_gallery','darkness':'darkness_gallery'}   # gallery groups name gallery palettes
    R = lambda t: [(n,p,gal.get(m,m),a) for n,p,m,a in G.effects_refined(rig,anim,frame,t)]
    if kind in ('fire','living_flame'):
        L = []
        for i,(ps,p,h,w,sp) in enumerate(flames(rig,anim,frame,kind=='living_flame')):
            L.append(Layer('flames',ps,'flame_study',1.,own(ps[:1],parts)*2,shader=(p,h,w),bias=60.))
            q = [G.E('spark',sp,(.42,.42,.42))]; L.append(Layer('sparks',q,'spark',1.,own(ps[:1],parts),bias=60.))
        return L
    if kind == 'fire_gallery': return [Layer('flames',p,m,a) for _,p,m,a in R('fire')]
    if kind == 'frost': return [Layer('icicles',p,m,a) for _,p,m,a in R('frost')]
    if kind == 'thunder': return [Layer('arcs',p,m,a) for _,p,m,a in R('thunder')]
    if kind == 'plague': return [Layer('boils',p,m,a) for _,p,m,a in R('plague')]
    if kind == 'stone': return [Layer('rocks',p,m,a) for _,p,m,a in R('stone')]
    if kind == 'thicket_gallery': return [Layer(n,p,m,a) for n,p,m,a in R('thicket')]
    if kind in ('mist_gallery','darkness_gallery','ink_gallery'): return [Layer('puffs',p,m,a) for _,p,m,a in R(kind.split('_')[0])]
    if kind == 'ink':
        drops,pools = Ink.liquid_geometry(rig,anim,frame,dominant)
        return [Layer('ink_pools',pools,'living_ink',1.,['environment']*len(pools)),Layer('ink_drips',drops,'living_ink',1.,_chained(drops,own(drops,parts),3))]
    if kind in ('thicket','blossom'):
        g = Th.foliage(rig,anim,frame,'bloom' if kind=='blossom' else 'leaves',dominant)
        if kind == 'blossom': g.append((blossom_centers(g[-1][0]),'flower_center'))
        return [Layer(m,p,m) for p,m in g]
    if kind == 'thousand_eyed':
        cam = Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=2); so,ey = Eyes.eye_geometry(rig,anim,frame,dominant,-cam.fwd)
        return [Layer('eye_sockets',so,'@hide'),Layer('extra_eyes',ey,'@eye')]
    raise ValueError(kind)

def accessory(kind, parts, rig, anim, frame):
    if kind in A3.FORMS: ps = A3.accessory(rig,anim,frame,kind); mat = 'guard'
    else: ps = A4.accessory(rig,anim,frame,kind); mat = 'wing' if kind in ('Folded wings','Spread wings','Petal frills') else 'shell'
    o = own(ps,parts)
    if kind in A3.FORMS: o = ['arm_left' if i>=len(ps)//2 else 'arm_right' for i in range(len(ps))]
    elif kind == 'Shoulder guards': o = ['arm_right' if i<len(ps)//2 else 'arm_left' for i in range(len(ps))]
    else: o = ['body']*len(ps)
    return Layer(kind,ps,mat,1.,o)

# ---- participating media: true optical depth along each camera ray, clipped by solid depth
def keep(clouds, parts, gone):
    """A cloud leaves with the part it clings to."""
    k = list(parts); d = np.stack([layer_sdf(parts[i],np.array([c[0] for c in clouds])) for i in k]); return [c for c,i in zip(clouds,d.argmin(0)) if not gone(k[i])]
def media(parts, rig, depth, yaw, anim, frame, mist=0., shadow=0., bone=None, gone=None):
    """Composite bins for mist and shadow in depth order."""
    cam = Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=1); org,dirs = cam.rays(); dep = depth.ravel(); edges = np.arange(320.,485.,4.); out = []
    sh = [(c,r,k,np.eye(3)) for c,r,k in BoneDark.shadows(bone,frame)] if bone else Both.shadows(rig,anim,frame)
    W = Mist.wisps(rig,anim,frame)
    if gone: sh,W = keep(sh,bone or parts,gone),keep(W,bone or parts,gone)
    for on,clouds in ((mist,W),(shadow,sh)):
        bins = np.zeros((len(org),len(edges)-1),np.float32)
        if on:
            for c,r,k,R in clouds:
                q = ((org-c)@R)/r; d = (dirs@R)/r; A = np.sum(d*d,1); t = -np.sum(q*d,1)/A; n = q+d*t[:,None]; r2 = np.sum(n*n,1); m = r2<10
                if not m.any(): continue
                z = (np.minimum(edges[None,:],dep[m,None])-t[m,None])*np.sqrt(A[m,None]/2); bins[m] += (k*np.exp(-r2[m]/2)*np.sqrt(np.pi/(2*A[m])))[:,None]*np.diff(erf(z),axis=1)
        out.append(bins*on)
    return out
def mist_alpha(rig, depth, yaw, anim, frame, parts=None, gone=None):
    """Drifting Mist exactly as approved on its board: stepped, translucent ribbons."""
    cam = Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=1); org,dirs = cam.rays(); opt = np.zeros(G.H*G.W); dep = depth.ravel()
    W = Mist.wisps(rig,anim,frame)
    for c,r,k,R in (keep(W,parts,gone) if gone else W):
        q = ((org-c)@R)/r; d = (dirs@R)/r; A = np.sum(d*d,1); t = -np.sum(q*d,1)/A; n = q+d*t[:,None]; r2 = np.sum(n*n,1); m = r2<10
        if m.any(): opt[m] += k*np.exp(-r2[m]/2)*np.sqrt(2*np.pi/A[m])*(1+erf((dep[m]-t[m])*np.sqrt(A[m]/2)))*.5
    a = np.round(np.minimum(1-np.exp(-opt*.80),.64)*18)/18; a[a<.07] = 0; return a.reshape(G.H,G.W)
