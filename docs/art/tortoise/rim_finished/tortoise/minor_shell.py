"""Optional minor shell layer. Solid growths attach to the actual carapace SDF;
thin colonization/veins use the shell-local resolved surface, not screen decals."""
import ctypes as ct
import numpy as np
from . import shell as SH,engine as E
from .anatomy import rx,ry,rz
MINOR_SHELL={
 'velvet_moss':'Velvet Moss',
 'silver_lichen':'Silver Lichen',
 'creeping_ivy':'Creeping Ivy',
 'wildflower_meadow':'Wildflower Patches',
 'shelf_fungi':'Shelf Fungi',
 'gem_inclusions':'Gem Inclusions',
 'golden_veins':'Golden Mineral Veins',
}
OPTIONS=('none',*MINOR_SHELL)
PALETTES={
 'moss':'16251b 263f23 35542b 46672e 648038 819947 a5b65c',
 'moss_tip':'253320 354b29 49652d 658038 819a45 a2b45a c1cd7d',
 'lichen':'46514a 647265 819081 9ca993 b0bda5 c4cdb7 d7dbc9',
 'vine':'202f1c 304327 415a2d 536e35 6c8741 88a253 acc37a',
 'leaf':'142c1d 25462a 356535 4d8241 70a94e 96c56a c3e29c',
 'leaf_light':'283b21 49632e 5d803b 81a14a 98b759 b6cd7b dce8ad',
 'petal':'642b47 994668 c47191 e698b2 f3b9ce f9dbe6 fff5f4',
 'petal2':'44305e 69518a 987ab7 b9a3d4 d0bfe8 e8def7 f7f0ff',
 'pollen':'634f25 a4802e d3ad46 f1ce63 ffe48b ffeebb fff6d6',
 'shelf':'372829 69413a 9d6050 c77e57 e69c6c f2c097 ffe2bf',
 'shelf_edge':'53412e 8f6b48 b7956a d2b68a e5cda6 f6e2c2 fff2de',
 'ruby':'260e1b 59152a 90273a c83c52 f16a79 ffa9a3 ffe3d5',
 'jade':'102c29 1b5141 2f8261 51ac7f 83d5a1 b7ecc2 e2ffe5',
 'sapphire':'101a35 1b3468 2854a1 417fd1 77b9fa b5e3ff e6f7ff',
 'gold':'3d2b1a 745021 a1762f c39535 d5ac4a e8c66a ffe192',
}

class Surface:
    def __init__(self,model,name):
        self.model=dict(model,prims=list(model['prims']),owner=list(model['owner']))
        self.name=name;self.f=model['frames']['body'];self.s=model['spec'].shell
        self.k=float(np.clip(self.s.W/29,.86,1.16));self.anchors=[]
        # Only previous accessory masses, not body components. Prevent new
        # raised detail from rooting inside the major accessory.
        prims=[p for p,o in zip(model['prims'],model['owner']) if o=='shell_accessory' or o.startswith('plant_')]
        self.pr=E.pack(prims) if prims else None;self.n=len(prims)
    def xyz(self,u,v):return np.array([u*self.s.W,0.,v*(self.s.Lf if v>=0 else self.s.Lb)])
    def shell(self,pts):
        return SH.sample(E.lib(),self.model['shell'],np.asarray(pts)@self.f.R.T+self.f.c)
    def sample(self,uv):
        # Batch the vertical ray search, taking the first actual shell root.
        pts=np.array([self.xyz(*q) for q in uv]);hi=np.full(len(pts),self.s.H+self.s.liftf+self.s.liftb+18.);lo=hi.copy();ok=np.zeros(len(pts),bool)
        for delta in np.arange(0,hi[0]+1.,.85):
            pts[:,1]=hi-delta
            ds,_=self.shell(pts);hit=(ds<0)&~ok;lo[hit]=pts[hit,1];ok|=hit
            if ok.all():break
        top=lo+.85
        for _ in range(13):
            pts[:,1]=(lo+top)/2;ds,_=self.shell(pts);lo=np.where(ds<0,pts[:,1],lo);top=np.where(ds<0,top,pts[:,1])
        pts[:,1]=(lo+top)/2
        d,o=self.shell(pts)
        # Avoid exposed blade edges and root socket holes. Inner or marginal scutes OK.
        ok&=(pts[:,1]>3.0)&(o[:,4]>1.1)&(np.abs(d)<.07)
        axes=np.eye(3)*.14
        grad=np.stack([self.shell(pts+a)[0]-self.shell(pts-a)[0] for a in axes],axis=-1)
        normals=grad/np.maximum(np.linalg.norm(grad,axis=-1,keepdims=True),1e-8)
        ok&=(normals[:,1]>.16)
        return pts,normals,ok,o
    def occupied(self,pts,radius=1.):
        if self.pr is None:return np.zeros(len(pts),bool)
        world=np.ascontiguousarray(np.asarray(pts)@self.f.R.T+self.f.c,float);out=np.empty(len(pts));ptr=lambda a:a.ctypes.data_as(ct.c_void_p)
        E.lib().scene_sample(ptr(self.pr),self.n,int(self.pr['grp'].max())+1,None,0,ptr(world),len(world),ptr(out))
        return out<radius
    def roots(self,uv,margin=2.,height=1.0):
        p,n,valid,o=self.sample(uv)
        valid &= ~self.occupied(p+n*height,margin)
        return p,n,valid,o
    def record(self,p):self.anchors.append(np.asarray(p).tolist())
    def add(self,kind,a,b,finish,r1=0.,r2=0.,rot=None):
        rot=np.eye(3) if rot is None else rot
        self.model['prims'].append(dict(kind=kind,grp=9,a=self.f.at(a),b=self.f.at(b) if kind==1 else np.asarray(b),r1=r1,r2=r2,blend=.06,E=(self.f.R@rot).T,R=self.f.R.T,o=np.asarray(a),pat=0,minor_finish=finish))
        self.model['owner'].append('minor_shell')
    def orient(self,n,ang=0.):
        x=np.cross(n,[0,0,1.])
        if np.linalg.norm(x)<.01:x=np.cross(n,[1.,0,0])
        x/=np.linalg.norm(x);z=np.cross(x,n)
        return np.stack((x,n,z),1)@ry(ang)
    def ell(self,a,r,finish,rot=None):self.add(0,a,np.asarray(r)*self.k,finish,rot=rot)
    def cap(self,a,b,r,t,finish):
        r*=self.k;t*=self.k
        if np.linalg.norm(np.asarray(a)-b)>abs(r-t)+.01:self.add(1,a,b,finish,r,t)
    def crystal(self,a,r,h,finish,rot):self.add(4,a,np.array([r,h,r])*self.k,finish,rot=rot)
    def finish(self):
        self.model['minor_shell_accessory']=self.name;self.model['minor_shell_anchors']=self.anchors
        return self.model

# Non-mirrored organic distribution around shoulder and side plates; not a central ornament.
PATCHES=[(-.48,.53),(.59,.42),(-.67,.0),(.62,-.06),(-.51,-.49),(.37,-.67),(.12,.66),(-.14,-.70),(.24,.28)]
def attach_minor(model,name):
    if name in (None,'none'):return model
    if name not in MINOR_SHELL:raise ValueError(name)
    t=Surface(model,name);rng=np.random.default_rng(1031)
    # Flat coatings (moss, lichen, metal) are grounded material treatments.
    # Low relief is added only for moss with distinct thicker tufts.
    if name=='velvet_moss':
        uv=[(u+du,v+dv) for u,v in PATCHES for du,dv in [(0,0),(.07,-.05),(-.06,.04),(.05,.07)]]
        p,n,ok,o=t.roots(uv,1.65,.8)
        for i,(q,nm) in enumerate(zip(p,n)):
            if not ok[i]:continue
            # A thick felt-like cushion, less than 2 units above the local surface.
            t.record(q);rot=t.orient(nm,float(rng.uniform(0,180)))
            t.ell(q-nm*.28,(2.6+rng.random()*1.1,1.45,2.2+rng.random()),'moss',rot)
            if i%3==0:t.ell(q+nm*.58,(1.3,.96,1.5),'moss_tip',rot)
    elif name=='creeping_ivy':
        # Three meandering creepers, parallel to the shell flanks, never over the central major ornament.
        for side,phase in [(-1,.25),(1,1.8),(-1,3.3)]:
            v=np.linspace(.67,-.72,18) if phase<3 else np.linspace(.16,-.68,11)
            u=side*((.53 if phase<3 else .32)+.13*np.sin(v*7+phase))
            p,n,ok,o=t.roots(list(zip(u,v)),1.5,1.)
            for i in range(len(p)):
                if not ok[i]:continue
                a=p[i]+n[i]*.74;t.record(p[i])
                if i and ok[i-1]:
                    b=p[i-1]+n[i-1]*.74
                    if not t.occupied([(a+b)*.5],1.1)[0] and np.linalg.norm(a-b)<7:
                        t.cap(b,a,.91,.85,'vine')
                if i%2==0:
                    # broad pointed leaves are surface-tangent overlapping leaf lobes, not tall branches
                    for s in (-1,1):
                        R=t.orient(n[i],30+s*44);dx=R[:,0]*s
                        t.ell(a+dx*1.65+n[i]*.12,(2.8,.80,1.55),'leaf' if (i+s)%3 else 'leaf_light',R)
    elif name=='wildflower_meadow':
        uv=[(u+du,v+dv) for u,v in PATCHES[:7] for du,dv in [(0,0),(.085,.04),(-.07,-.07)]]
        p,n,ok,o=t.roots(uv,2.0,2.4)
        for i,(a,nm) in enumerate(zip(p,n)):
            if not ok[i]:continue
            t.record(a);R=t.orient(nm,i*71);height=(2.65+1.15*rng.random())*t.k
            stem=a+nm*height
            t.cap(a-nm*.45,stem,.67,.55,'vine')
            t.ell(a+nm*.55,(1.85,.70,1.45),'leaf',R)
            # broad four-lobed blooms with high contrast gold centre
            for j in range(4):
                ang=j*np.pi/2;v=R[:,0]*np.cos(ang)+R[:,2]*np.sin(ang)
                t.ell(stem+v*1.12*t.k,(1.19,.67,1.15),'petal' if i%3 else 'petal2',R)
            t.ell(stem+nm*.58,(.92,.53,.92),'pollen',R)
    elif name=='shelf_fungi':
        uv=[(u+du,v+dv) for u,v in PATCHES[:7] for du,dv in [(0,0),(.10,-.055),(-.055,.085)]]
        p,n,ok,o=t.roots(uv,2.0,1.6)
        for i,(a,nm) in enumerate(zip(p,n)):
            if not ok[i]:continue
            t.record(a);R=t.orient(nm,i*39);r=2.35+.65*rng.random()
            # Half-buried stemless brackets layered along a scute.
            t.ell(a+nm*.27,(r,1.1,r*.72),'shelf_edge',R)
            t.ell(a+nm*.92,(r*.93,1.02,r*.69),'shelf',R)
            if i%3==0:t.ell(a+nm*1.35+R[:,2]*1.3,(r*.67,.78,r*.58),'shelf_edge',R)
    elif name=='gem_inclusions':
        uv=[(u+du,v+dv) for u,v in PATCHES for du,dv in [(0,0),(.07,-.07),(-.04,.05)]]
        p,n,ok,o=t.roots(uv,1.8,1.9)
        for i,(a,nm) in enumerate(zip(p,n)):
            if not ok[i]:continue
            t.record(a);R=t.orient(nm,float(rng.uniform(0,180)))@rz(float(rng.uniform(-15,15)))
            h=1.4+.8*rng.random();r=1.35+.45*rng.random()
            # Small faceted insets with half their height seated inside the shell.
            t.crystal(a+nm*(h*.28),r,h,'jade' if i%7==0 else 'sapphire' if i%7==1 else 'ruby',R)
    # silver_lichen and golden_veins deliberately add no geometry: true shell-surface finishes.
    return t.finish()

def _field(x,z):
    return (.58*np.sin(x*.23+np.cos(z*.17)*1.8)+.44*np.cos(z*.27+np.sin(x*.31)*1.7)+.24*np.sin(x*.57-z*.44)+.17*np.cos(x*.84+z*.61))

def paint_minor(c,p,m):
    from .paint import ramp,tones
    from .materials import gem_body_tones
    k=m.get('minor_shell_accessory')
    if k not in MINOR_SHELL:return p
    x,y,z=np.moveaxis(c['loc'],-1,0);shell=c['cov']&(c['grp']==99)&(c['yl']>1.2)&(c['rim']>-1.)
    # True shell surface coordinates ensure camera and body poses do not slide the texture.
    v=_field(x,z);seam=np.maximum(0,c['seam']);raw=c['light']
    if k=='velvet_moss':
        f=v+.54*np.exp(-seam/2.)
        # Small-scale speckled carpet edges instead of a smooth bright paint patch.
        grit=np.sin(x*1.7+z*.95)+.65*np.cos(z*1.94-x*.73)+.45*np.sin(y*1.92+x*.5)
        mask=shell&((f>.38+.15*grit)|((f>.15)&(seam<.75)&(grit>1.05)))
        for a in m.get('minor_shell_anchors',[]):
            dist=np.sqrt((x-a[0])**2+(z-a[2])**2)
            mask|=shell&(dist<2.8+.6*grit)
        t=np.clip(tones(raw)-1+np.where(f>.92,1,0)+np.where(grit>1.1,1,0)-np.where(grit<-.8,1,0)-np.where(seam<.8,1,0),1,5)
        p['rgb'][mask]=ramp(PALETTES['moss'])[t[mask]]
        p['rgb'][mask&c['border']]=ramp(PALETTES['moss'])[0]
    elif k=='silver_lichen':
        # Irregular clustered small rosettes; peripheral ring & speckled interior.
        strength=np.full(x.shape,-10.)
        for u,w in PATCHES:
            cx=u*m['spec'].shell.W;cz=w*(m['spec'].shell.Lf if w>=0 else m['spec'].shell.Lb)
            dist=np.sqrt((x-cx)**2+(z-cz)**2)
            strength=np.maximum(strength,1-dist/5.1+.22*_field(x+12,w+z))
        micro=(np.cos(x*1.81+np.cos(z*1.4))+.73*np.sin(z*1.92-x*.33))
        mask=shell&(strength>.06)&((strength>.35)|(micro>.12))
        t=np.clip(tones(raw)+np.where(strength<.26,-1,0)+np.where(micro>.72,1,0),1,5)
        p['rgb'][mask]=ramp(PALETTES['lichen'])[t[mask]]
        p['rgb'][mask&c['border']]=ramp(PALETTES['lichen'])[0]
    elif k=='golden_veins':
        # Mineral deposits occupy selected natural scute grooves, preserving the plate faces.
        # On a smooth shell, model-space branching seams supply the mineral path.
        if m['spec'].shell.scutes: vein=(seam<.79+.24*np.sin(z*.43+x*.32))&(v>-.32)
        else:vein=(np.abs(np.sin(x*.18+np.sin(z*.18)*1.8))<.14)&(v>-.70)
        mask=shell&vein&~c['border']
        t=np.clip(tones(raw)+np.where((np.sin(z*.92+x*.45)>.86),1,0),2,6)
        p['rgb'][mask]=ramp(PALETTES['gold'])[t[mask]]
    tags=np.array([q.get('minor_finish','') for q in m['prims']]+['']);finish=tags[np.clip(c['pid'],-1,len(tags)-1)]
    for mat,col in PALETTES.items():
        mask=c['cov']&(p['owner']=='minor_shell')&(finish==mat)
        if not mask.any():continue
        t=gem_body_tones(c,p) if mat in ('jade','sapphire','ruby') else tones(raw)
        if mat in ('moss','moss_tip'):
            f=np.sin(x*1.8+z*.93)+.65*np.cos(z*1.9-y*1.1)
            t=np.clip(t-1+np.where(f>1.05,1,0)-np.where(f<-.9,1,0),1,5)
        pal=ramp(col)
        p['rgb'][mask]=pal[t[mask]]
        if mat not in ('moss','moss_tip','vine','leaf','leaf_light'):
            p['rgb'][mask&(c['border']|c['crease'])]=pal[0]
        else:p['rgb'][mask&c['border']]=pal[0]
    return p
