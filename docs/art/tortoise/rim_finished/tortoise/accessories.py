"""Shell-local, selectable accessory geometry. No sprites pasted onto the shell."""
from . import engine as E, shell as SH
from .anatomy import rx,ry,rz
import numpy as np

TREES=('lush_tree','ancient_grove','ancient_grove_thick','ancient_wagon_tree','ancient_sprite_tree')
ACCESSORIES={
    'volcano': 'Volcano',
    'crystal_outcrop':'Crystal Outcrop',
    'mushroom_colony':'Mushroom Colony',
    'lotus_garden':'Lotus Garden',
    'fossil_ribs':'Fossil Ribcage',
    'coral_reef':'Coral Reef',
    'standing_stones':'Standing Stones',
}
OPTIONS=('none',*TREES,*ACCESSORIES)
# Explicit no-accessory is always the default. For an optional random roll,
# tree variants share a single rare category, not five competing common slots.
def random_accessory(rng):
    roll=rng.random()
    if roll<.40:return None
    if roll<.45:return rng.choice(TREES)
    return rng.choice(tuple(ACCESSORIES))

COLORS={
 'shell':None,
 'lava':'40151d 892129 c33c21 f26b1b ff9c2a ffd05d fff1ad',
 'crystal':'231a3d 4d3583 7856b3 a77ddd d7b1fa f1dcff fff5ff',
 'stem':'32291e 64523a 907755 bba47a e0cea1 eadbb7 f2e9ce',
 'mushroom':'321722 672735 a1443a c96542 e98c52 f3b173 ffdb97',
 'spot':'482b21 927b5b c2aa85 e4d0a1 f2e5c9 fff3dd fff9eb',
 'leaf':'172c27 284e3d 3c7650 5c985a 8bb66d b9ca88 dbe1a4',
 'moss':'182d25 293e2c 48603a 627c42 829c52 aab86b d2d69a',
 'coral2':'2f3b50 4d5870 696f94 8e8bb1 bbb0d2 d8c8e1 f3e9ed',
 'petal':'4b2047 8d3b76 b963a0 e49ecb f4c2df ffe1ea fff4e4',
 'water':'183a44 28586b 33788a 479b9e 6bb9b5 9fded4 cdeee1',
 'stone':'292a2c 49494a 6a6a65 92918a b7b6ac d5d4c9 f0eee3',
 'roof':'3d2527 64403a 904f3b b8754e d49b65 f1c082 f9d4a2',
 'bronze':'382b1e 675032 957344 bb9658 e0bb74 f1da9c fff0bd',
 'lamp':'4c3031 945548 e3a051 f5c06d ffe49a fff2ca ffffed',
 'bone':'282820 5e5641 918264 c6b28b e4d3a8 f7e5c0 fff3d2',
 'coral':'532b3a 85465a c56b72 e89c8b ffc1a3 ffdcc0 fff0d8',
 'cloth':'252f3c 404e62 596d85 7d93a4 9eb2bd c8d4d7 e3ebeb',
 'leather':'30221c 543827 80543b a77247 ca985e e3b87f f1d6a4',
 'storm':'203549 3c6890 609cca 83c4e3 bbe9f1 e6faff ffffff',
}
class Sculpt:
    def __init__(self,model,name):
        self.m=dict(model,prims=list(model['prims']),owner=list(model['owner']))
        self.f=model['frames']['body'];self.sp=model['spec'].shell
        self.s=float(np.clip(self.sp.W/29,.83,1.15))
        self.name=name;self.anchors=[]
    def at(self,u,v):
        sp=self.sp; x=u*sp.W; z=v*(sp.Lf if v>=0 else sp.Lb)
        def d(y):return SH.sample(E.lib(),self.m['shell'],self.f.at((x,y,z))[None])[0][0]
        top=sp.H+sp.liftf+sp.liftb+18.;hi=top
        for y in np.arange(top,-1.,-.75):
            if d(y)<0:
                lo=y;break
            hi=y
        else:raise ValueError(f'No shell surface beneath {self.name} at {u},{v}')
        for i in range(16):
            mid=(lo+hi)/2
            if d(mid)<0:lo=mid
            else:hi=mid
        a=np.array([x,(lo+hi)/2,z]);self.anchors.append(a.tolist());return a
    def around(self,a,x,z):
        # Sample the finished shell at a local planar offset, rather than
        # transplanting absolute Y from a different profile or chute.
        x,z=a[[0,2]]+np.array([x,z])*self.s
        sp=self.sp
        return self.at(x/sp.W,z/(sp.Lf if z>=0 else sp.Lb))
    def drape(self,a,rx,rz,n=12):
        return [self.around(a,rx*np.cos(th),rz*np.sin(th)) for th in np.arange(n)*2*np.pi/n]
    def point(self,anchor,p):return np.asarray(anchor)+np.asarray(p)*self.s
    def add(self,kind,a,b,mat,r1=0.,r2=0.,rot=None,blend=0.):
        rot=np.eye(3) if rot is None else rot
        # Independent pigment tags, shell-local surface coordinates, unified owner.
        group=6 if mat not in ('lava','lamp','storm','water') else 7
        self.m['prims'].append(dict(kind=kind,grp=group,a=self.f.at(a),b=self.f.at(b) if kind==1 else np.asarray(b),r1=r1,r2=r2,blend=blend,E=(self.f.R@rot).T,R=self.f.R.T,o=np.asarray(a),pat=0,accessory_finish=mat))
        self.m['owner'].append('shell_accessory')
    def ell(self,a,p,r,mat,rot=None,blend=.1): self.add(0,self.point(a,p),np.array(r)*self.s,mat,rot=rot,blend=blend)
    def cap(self,a,p,q,r,t,mat,blend=.15):
        assert np.linalg.norm(np.array(p)-q)>abs(r-t)
        self.add(1,self.point(a,p),self.point(a,q),mat,r*self.s,t*self.s,blend=blend)
    def box(self,a,p,r,mat,rot=None,bevel=.45): self.add(3,self.point(a,p),np.array(r)*self.s,mat,r1=bevel*self.s,rot=rot)
    def crystal(self,a,p,r,h,mat,rot=None): self.add(4,self.point(a,p),np.array([r,h,r])*self.s,mat,rot=rot)
    def finish(self):
        self.m['shell_center_accessory']=self.name
        self.m['accessory_anchors']=self.anchors
        return self.m

def attach_accessory(model,name):
    if name in (None,'none'):return model
    if name in TREES:
        from .plants import attach_plant
        return attach_plant(model,name)
    if name not in ACCESSORIES:raise ValueError(name)
    t=Sculpt(model,name); ell,cap,box,cr=t.ell,t.cap,t.box,t.crystal
    if name=='volcano':
        a=t.at(0,-.10)
        # Wider organic skirt; sample its perimeter so the base stays buried
        # across both broad flat plates and steep rounded domes.
        edge=t.drape(a,19,19)
        low=min(q[1] for q in edge)
        buried=max(8.,(a[1]-low)/t.s+2.0)
        high=19.
        half=(high+buried)/2; mid=(high-buried)/2
        t.add(2,t.point(a,(0,mid,0)),np.array([22.,half,22.])*t.s,'shell',r1=8.1*t.s,r2=5.9*t.s)
        ell(a,(0,high-1.6,0),(5.05,.95,5.05),'lava',blend=0)
        for ang,ys in [(1.8,[high-.25,high-2.5,high-5.8,high-9.,high-12.5]),(3.45,[high-.35,high-3.2,high-6.5])]:
            pts=[]
            for i,y in enumerate(ys):
                phase=ang+.07*np.sin(i*1.25); f=np.clip((y+buried)/(high+buried),0,1)
                r=8.1+(22-8.1)*(1-f)**1.40+.65*np.cos(7*phase+.35*f)+.38*np.sin(11*phase-2*f)
                pts.append((r*np.cos(phase),y,r*np.sin(phase)))
            for i,(p,q) in enumerate(zip(pts,pts[1:])):
                cap(a,p,q,1.32-i*.10,1.22-i*.10,'lava',.11)
        # Uneven mineral shoulders rise out of neighboring chutes.
        for x,z,r in [(-12,-4,5.4),(11,-7,4.7),(5,12,4.5),(-6,12,3.5)]:
            b=t.around(a,x,z);ell(b,(0,-1.0,0),(r,3.15,r*.80),'shell',blend=.5)
    elif name=='crystal_outcrop':
        # Shards penetrate the actual surface; no gray display pedestal.
        for u,v,r,h,ro in [(0,-.16,4.4,11.2,rz(-9)),(-.24,-.09,3.5,7.9,rz(23)),(.24,-.24,3.2,8.2,rz(-22)),(.06,.18,3.0,6.6,rx(17)),(-.17,-.39,3.2,6.8,rx(-23)),(.34,.09,2.4,4.5,rz(-23)),(-.40,.22,2.2,4.0,rz(22)),(.17,-.53,2.1,4.,rx(-28))]:
            a=t.at(u,v)
            ell(a,(0,-1.7,0),(r*1.35,2.7,r*1.2),'shell',blend=.35)
            cr(a,(0,h-2.6,0),r,h,'crystal',ro)
        # A few low glinting crystal veins growing around the main outcrop.
        for u,v,ang in [(-.36,-.34,35),(.37,-.36,-35),(-.12,.36,20)]:
            a=t.at(u,v);cr(a,(0,1,0),1.95,3.1,'crystal',rz(ang))
    elif name=='mushroom_colony':
        # Shell-hugging patches and thick curving stems make a living colony.
        for u,v,h,r,dx in [(-.39,.10,10,5.2,-1.3),(-.20,-.22,15,7.2,-1.1),(.09,-.02,12,6.0,1.4),(.34,-.28,9,5.0,1.1),(.15,.30,6.4,4.2,.6),(-.38,-.46,7,4.6,-1.),(.39,.28,4.8,3.4,1.)]:
            a=t.at(u,v)
            ell(a,(0,-.9,0),(r*.86,1.75,r*.75),'moss',blend=.18)
            cap(a,(0,-1.6,0),(dx*.20,h*.46,0),2.2,1.65,'stem')
            cap(a,(dx*.20,h*.46,0),(dx,h,0),1.65,1.2,'stem')
            ell(a,(dx,h-.05,0),(r,1.28,r),'stem')
            ell(a,(dx,h+1.0,0),(r,3.05,r*.94),'mushroom',rot=rz(dx*6))
            for j,ang in enumerate((.25,1.9,3.55,5.0)):
                ell(a,(dx+r*.56*np.cos(ang),h+3.15,r*.54*np.sin(ang)),(1.0 if j%2 else 1.25,.60,1.1),'spot')
        # Low shelf fungi on the slope, fused at their roots instead of more stalks.
        for u,v,sg in [(-.55,-.14,-1),(.53,.02,1),(-.43,.40,-1),(.36,-.50,1)]:
            a=t.at(u,v);ell(a,(0,-.4,0),(4,1.4,3),'moss')
            ell(a,(sg*.9,1.2,0),(4.0,1.7,3.0),'mushroom',rot=rz(-sg*12))
    elif name=='lotus_garden':
        # A wide shell-grown terrace with an actual recessed lake, not a saucer.
        a=t.at(0,-.12); rx_=18.0;rz_=21.0
        perimeter=t.drape(a,rx_,rz_); inner=t.drape(a,rx_*.7,rz_*.7)
        top=(np.median([q[1] for q in perimeter])-a[1])/t.s+3.4
        # Lower the water to the surrounding terrain, even on the peaked shell.
        low=(min(q[1] for q in perimeter)-a[1])/t.s-2.2
        half=(top-low)*.5; mid=(top+low)*.5
        # Primitive 5: broad elliptical shell terrace with a real inset centre.
        t.add(5,t.point(a,(0,mid,0)),np.array([rx_,half,rz_])*t.s,'shell',r1=.765,r2=2.8*t.s)
        water=top-1.65
        ell(a,(0,water,0),(rx_*.775,.84,rz_*.775),'water',blend=0)
        # Moss and reeds climb directly out of the irregular surrounding shell.
        for x,z,r in [(-14,-5,4.1),(12,-11,4.1),(9,14,3.4),(-11,12,3.9),(1,-18,3.1)]:
            b=t.around(a,x,z)
            level=max((b[1]-a[1])/t.s,water-.8)
            ell(a,(x,level-1.2,z),(r,1.9,r*.68),'moss')
        for x,z,r in [(-10,3,4.6),(-3,10,4.3),(8,8,4.8),(10,-5,3.9),(-6,-10,4.6),(2,-12,3.4),(0,0,3.4)]:
            ell(a,(x,water+.82,z),(r,.70,r*.86),'leaf',ry(x*3))
            # raised central veins (model-local).
            cap(a,(x-r*.52,water+1.15,z),(x+r*.50,water+1.15,z),.37,.37,'moss',.0)
        for x,z,h,r in [(-7,3,8.8,4.1),(5,-5,10.1,4.7),(6,8,6.7,3.5),(-4,-9,6.5,3.35),(0,12,4.7,2.7)]:
            y=water+h
            cap(a,(x,water,z),(x,y,z),1.03,.81,'leaf')
            for k in range(7):
                ang=k*2*np.pi/7
                ell(a,(x+r*.57*np.cos(ang),y,z+r*.57*np.sin(ang)),(2.05,r*.56,1.42),'petal',ry(-ang)@rz(-43))
            for k in range(5):
                ang=(k+.3)*2*np.pi/5
                ell(a,(x+r*.29*np.cos(ang),y+.58,z+r*.29*np.sin(ang)),(1.3,r*.52,1.15),'petal',ry(-ang)@rz(-20))
            ell(a,(x,y+.2,z),(1.45,1.18,1.45),'lamp')
        # Shallow carve of the peaks under the pond. The surrounding normal
        # chutes retain their original geometry and identities. Copy the
        # shell struct; never mutate the caller's regular shell.
        original=SH.CShell.from_buffer_copy(bytes(t.m['shell']))
        t.m['accessory_shell_before']=original
        pond=SH.CShell.from_buffer_copy(bytes(original))
        pond.pond_rx=rx_*.80*t.s;pond.pond_rz=rz_*.80*t.s
        pond.pond_cx=a[0];pond.pond_cz=a[2];pond.pond_floor=a[1]+(water-.85)*t.s
        t.m['shell']=pond
    elif name=='fossil_ribs':
        # Five giant paired ribs emerge from the flank, follow the specific
        # shell relief, then arch up into a raised vertebral spine.
        for i,(v,arch) in enumerate([(-.56,6.2),(-.31,10.5),(-.05,13.2),(.22,11.5),(.46,7.8)]):
            spine=t.at(0,v)
            # Each rib has a real attachment at both ends of the curved chain.
            for sg in (-1,1):
                root=t.at(sg*.70,v-.105)
                ell(root,(0,-1.1,0),(4.5,2.5,3.4),'shell',blend=.35)
                path=[root+np.array([0,-2.3*t.s,0])]
                for u,dv,lift in [(.61,-.13,4.0),(.46,-.105,7.7),(.28,-.055,arch*.94),(.12,-.015,arch)]:
                    q=t.at(sg*u,v+dv);q=q+np.array([0,lift*t.s,0]);path.append(q)
                path.append(spine+np.array([0,(arch-.1)*t.s,0]))
                rr=[3.1,3.0,2.75,2.5,2.25,1.85]
                # Convert real body-space path into units relative to root.
                for j in range(len(path)-1): cap(root,(path[j]-root)/t.s,(path[j+1]-root)/t.s,rr[j],rr[j+1],'bone',.38)
            ell(spine,(0,arch-.5,0),(3.0,3.25,3.15),'bone',blend=.35)
            ell(spine,(0,arch+2.2,-.9),(1.65,2.65,1.8),'bone',rot=rx(-18),blend=.25)
    elif name=='coral_reef':
        # Reef roots plate into the carapace; irregular antler, fan and
        # cauliflower coral silhouettes all remain visibly connected.
        for u,v,h,mat,turn in [(-.35,-.15,13,'coral',.3),(.11,-.33,18,'coral',-.25),(.36,.20,11,'coral2',.7),(-.20,.31,10,'coral2',-.5),(.38,-.42,7.5,'coral',.2)]:
            a=t.at(u,v)
            ell(a,(0,-1,0),(5.1,2.9,4.6),mat,blend=.6)
            cap(a,(0,-1.8,0),(.7,h*.42,.4),2.7,2.05,mat,.55)
            cap(a,(.7,h*.42,.4),(.8,h,1.2),2.05,1.1,mat,.46)
            for sg in (-1,1):
                x=sg*4.2;z=sg*2.0+turn
                cap(a,(.6,h*.28,.2),(x,h*.59,z),2.05,1.65,mat,.4)
                cap(a,(x,h*.59,z),(x*1.33,h*.89,z*1.38),1.65,.95,mat,.33)
                cap(a,(x,h*.59,z),(x*1.05,h*.84,z-3.2),1.4,.83,mat,.28)
                cap(a,(.65,h*.55,.4),(sg*2.55,h*.78,-sg*3.7),1.45,1.05,mat,.3)
                ell(a,(x*1.33,h*.89,z*1.38),(1.35,1.6,1.35),mat,blend=.33)
        # Rounded brain coral grows along lower neighboring chutes.
        for u,v,mat in [(-.52,-.34,'coral2'),(.50,.02,'coral'),(-.43,.46,'coral')]:
            a=t.at(u,v)
            for j in range(5):
                th=j*2*np.pi/5
                ell(a,(2.2*np.cos(th),.5,2.0*np.sin(th)),(2.5,2.45,2.4),mat,blend=.6)
            ell(a,(0,1.5,0),(3.0,2.8,3.0),mat,blend=.55)
    elif name=='standing_stones':
        # Mineral spires, chipped and naturally angled, growing out of the
        # shell material rather than arranged like rectangular monuments.
        for u,v,h,r,rot in [(-.30,.18,9.5,4.0,rz(13)),(.26,.00,12.6,4.6,rz(-10)@rx(6)),(-.07,-.27,15.0,5.3,rz(8)@rx(-9)),(-.38,-.43,6.2,3.7,rz(24)),(.41,-.38,7.5,3.5,rz(-20)),(.05,.37,4.5,2.8,rx(25))]:
            a=t.at(u,v)
            ell(a,(0,-1.8,0),(r*1.6,3.0,r*1.35),'shell',blend=.5)
            # Hexagonal tapered solid reads as rough stone, not purple crystal.
            cr(a,(0,h*.46,0),r,h*.66,'shell',rot@ry(16))
            ell(a,(0,-.2,0),(r*1.2,2.4,r*.86),'shell',blend=.4)
    return t.finish()

def paint_accessory(c,p,model):
    from .paint import ramp,tones,PAL
    from .materials import shells,gem_body_tones
    tags=np.array([q.get('accessory_finish','') for q in model['prims']]+[''])
    finish=tags[np.clip(c['pid'],-1,len(tags)-1)]
    mask=c['cov']&(p['owner']=='shell_accessory')
    ink=c['border']|c['crease']
    for n,col in COLORS.items():
        m=mask&(finish==n)
        if not m.any():continue
        raw=c['light']; tt=tones(raw)
        if n=='shell':
            selected=model['spec'].shell_material
            pal=ramp(shells[selected][0]) if selected else PAL['shell']
            if selected and shells[selected][1]=='gem':tt=gem_body_tones(c,p)
            # Rock ridges and tiny streaks remain in the same shell palette, never a separate hue.
            if model.get('shell_center_accessory')=='volcano':
                x,y,z=np.moveaxis(c['loc'],-1,0);a=np.arctan2(z+.10*model['spec'].shell.Lb,x)
                ridge=np.sin(a*9+.6*np.sin(y*.25));tt=np.clip(tt+np.where(ridge>.75,1,np.where(ridge<-.75,-1,0)),1,len(pal)-1)
        else:
            pal=ramp(col)
            if n=='crystal':tt=gem_body_tones(c,p)
            if n=='water':
                x,y,z=np.moveaxis(c['loc'],-1,0)
                rip=np.sin(z*1.06+.38*np.sin(x*.5))
                tt=np.clip(tt+np.where(rip>.89,1,0),1,len(pal)-1)
            if n in ('lava','lamp','storm'):tt=np.maximum(tt,3)
        p['rgb'][m]=pal[tt[m]]
        p['rgb'][m&ink]=pal[0]
    return p
