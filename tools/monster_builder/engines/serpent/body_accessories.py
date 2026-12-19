"""First optional Serpent silhouette layer, real spine-mounted SDF geometry.
Each design follows body arc, tangent and dorsal/lateral orientation in every
pose. Nothing modifies the approved body radius, coil, skull, neck or tail.
"""
import numpy as np
import serpent_motion as SM
NAMES={'none':'Bare body','carapace':'Imperial Lamellar','sail':'River Dragon Sail','razor':'Razorback Blades','frills':'Abyssal Frills'}
TYPES=tuple(NAMES)
def unit(x):return np.asarray(x,float)/max(np.linalg.norm(x),1e-10)
def smooth(x):x=np.clip(x,0,1);return x*x*(3-2*x)
def frame(q,r,arc,bell,tan,t):
    d=t*arc[-1];j=np.clip(np.searchsorted(arc,d)-1,0,len(arc)-2);f=(d-arc[j])/(arc[j+1]-arc[j])
    mix=lambda x:(1-f)*x[j]+f*x[j+1]
    C=mix(q);R=float(mix(r));T=unit(mix(tan));A=-mix(bell);D=unit(A-T*np.dot(A,T));X=unit(np.cross(D,T))
    # The dorsum is transported with the serpent. Close to the ground it
    # is also gravity-aware, especially during a coil crossing.
    U=np.array([0.,1.,0.]);U=unit(U-T*T[1])
    if C[1]<R+4 and np.dot(D,U)<.65:
        D=unit(.35*D+.65*U);X=unit(np.cross(D,T))
    return C,R,T,D,X

def build(kind,q,r,arc,bell,tan,neck,anim,frame_index):
    if kind=='none':return [],[]
    out=[];tags=[];L=arc[-1]
    stop=.78 if neck=='hooded' else .94
    def add(p,tag):out.append(p);tags.append('bodyaccess_'+tag)
    def ell(c,rad,B,tag='surface',blend=.20):
        # y extent of oriented ellipsoid; preserve actual dorsal attachment
        # rather than translate it to a floating position.
        rad=np.asarray(rad,float);floor=c[1]-np.linalg.norm(B[1,:]*rad)-blend
        if floor<.14:
            # Avoid protrusion at low flank angles. Width/depth taper is
            # continuous; keep the original embedded centre.
            fac=np.clip((c[1]-.14-blend)/max(np.linalg.norm(B[1,:]*rad),1e-5),.15,1.)
            rad*=fac
        add(dict(kind=0,a=c,b=rad,blend=blend,hasx=1,X=B,c=c),tag)
    def cone(a,b,ra,rb,tag='rib',blend=.15,flat=None,N=None):
        # Short taper/point with conservative floor check.
        # Flattened cones use the same native SDF primitive as the muscles.
        v=b-a;T=unit(v)
        if flat is not None:
            N=unit(N-T*np.dot(N,T));X=unit(np.cross(N,T));extent=np.sqrt(X[1]**2+(N[1]*flat)**2)
            extent=max(.10,extent)
        else:extent=1.
        ra=min(ra,max(.10,(a[1]-.14-blend)/extent));rb=min(rb,max(.05,(b[1]-.14-blend)/extent))
        if flat is None:add(dict(kind=1,a=a,b=b,r1=ra,r2=rb,blend=blend),tag)
        else:add(dict(kind=2,a=a,b=b,r1=ra,r2=rb,blend=blend,X=np.r_[X,N,[0,0,0]],c=[flat,0,0]),tag)
    def get(t):return frame(q,r,arc,bell,tan,t)
    if kind=='carapace':
        # Broad overlapping dorsal rosettes with side lames, as articulated
        # armor rather than individual scattered armor decorations.
        for t in np.arange(.12,stop,.032):
            C,R,T,D,X=get(t);fade=.55+.45*smooth((t-.12)/.13)
            w=R*fade
            # Shallow paired plates arc around both flanks, their raised
            # leading edges meet at a coherent central ridge.
            for sg in (-1,1):
                a=sg*.32;N=D*np.cos(a)+X*np.sin(a);S=unit(np.cross(N,T))
                center=C+N*(.87*R)+T*.25
                ell(center,(.54*w,1.70*fade,5.6),np.column_stack([S,N,T]),'plate',.12)
                a=sg*.92;N=D*np.cos(a)+X*np.sin(a);S=unit(np.cross(N,T))
                center=C+N*(.92*R)-T*1.7
                ell(center,(.36*w,1.55*fade,4.65),np.column_stack([S,N,T]),'lamella',.11)
            # Central raised articulated vertebral plate, not a new spike row.
            ell(C+D*(.96*R)+T*.7,(.31*w,1.95*fade,5.2),np.column_stack([X,D,T]),'ridge',.11)
    elif kind=='sail':
        # A continuous ribbed membrane, broad in side profile, folding a
        # little during the slither rather than rigid individual spikes.
        fold=.72 if anim=='move' else (1.-.18*max(SM.BITE_COIL[frame_index],0)/.76 if anim=='bite' else 1.)
        start=.125
        for t in np.arange(start,stop,.0105):
            C,R,T,D,X=get(t);rel=(t-start)/(stop-start)
            env=smooth(rel/.22)*smooth((1-rel)/.20)
            h=(2.3+10.3*env*(.66+.34*(.5+.5*np.cos((t-start)*2*np.pi/.045))))*fold
            # Thin laterally, tall dorsally, actual SDF lobes overlap along
            # arc so a membrane/anatomical crest emerges from the same skin.
            cen=C+D*(.85*R+.40*h)
            ell(cen,(.92, .68*h+.7,3.65),np.column_stack([X,D,T]),'membrane',.30)
        for t in np.arange(start+.009,stop,.045):
            C,R,T,D,X=get(t);rel=(t-start)/(stop-start)
            env=smooth(rel/.22)*smooth((1-rel)/.20);h=(2.3+10.3*env*(.66+.34*(.5+.5*np.cos((t-start)*2*np.pi/.045))))*fold
            a=C+D*(.80*R);b=C+D*(.88*R+.98*h)-T*1.6
            cone(a,b,1.48,.42,'rib',.18)
    elif kind=='razor':
        # Twin rows of longer curved cutting blades. The upper edge is a
        # swept tapered shape, the broad root is embedded in the shoulder.
        for t in np.arange(.15,stop,.054):
            C,R,T,D,X=get(t);env=.72+.28*np.sin(np.pi*(t-.15)/(stop-.15));h=(6.8+4.3*env)*(1 if anim!='move' else .86)
            for sg in (-1,1):
                N=unit(.78*D+sg*.63*X);root=C+N*.75*R
                mid=C+N*(R+.40*h)-T*2.0
                tip=C+N*(R+.96*h)-T*6.4+D*1.0
                bladeN=unit(np.cross(N,T))
                cone(root,mid,3.75*env,2.75*env,'blade',.28,flat=.40,N=bladeN)
                cone(mid,tip,2.75*env,.22,'blade',.20,flat=.33,N=bladeN)
            # Smaller intervening central spikes make a serrated silhouette.
            cone(C+D*.84*R,C+D*(R+4.7*env)-T*3.0,2.2,.12,'spike',.27)
    elif kind=='frills':
        # Broad upper-flank web fans. Several discrete fins, not a second
        # hood. Each is a full membrane fan with stiff ray ridges.
        centers=(.22,.40,.58,.72) if neck=='hooded' else (.22,.40,.58,.77,.88)
        fold=.78 if anim=='move' else (1.-.07*max(SM.BITE_COIL[frame_index],0)/.76 if anim=='bite' else 1.)
        for t in centers:
            C,R,T,D,X=get(t);h=(8.2+3.2*np.sin(np.pi*t))*fold
            for sg in (-1,1):
                Out=unit(.50*D+sg*.866*X);N=unit(np.cross(Out,T))
                # A continuous membrane formed by overlapping flattened
                # cone rays that radiate from the same long body socket.
                for z in (-2,-1,0,1,2):
                    f=1-abs(z)*.105
                    root=C+Out*.74*R+T*(z*1.7)
                    tip=C+Out*(R+h*f)+D*2.1+T*(z*4.0-4.0)
                    cone(root,tip,4.1, .46 if abs(z)==2 else .86,'membrane',.36,flat=.31,N=N)
                    cone(root,tip,1.10,.25,'rib',.13)
    return out,tags

def floor_margin(ps):
    margin=np.inf
    for p in ps:
        if p['kind']==0:low=p['a'][1]-np.linalg.norm(p['X'][1,:]*p['b'])
        elif p['kind']==2:
            # flattened cone has rounded end caps; axial radius is not
            # squashed, so include full endpoint sphere conservatively.
            a,b=p['a'],p['b'];T=unit(b-a);X,N=p['X'][:3],p['X'][3:6]
            e=np.sqrt(X[1]**2+(N[1]*p['c'][0])**2+T[1]**2)
            low=min(a[1]-p['r1']*e,b[1]-p['r2']*e)
        else:low=min(p['a'][1]-p['r1'],p['b'][1]-p['r2'])
        margin=min(margin,low-p['blend'])
    return float(margin)
