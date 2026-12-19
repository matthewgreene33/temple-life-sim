"""Independent SDF tail-tip anatomy. No change to an unadorned specimen.
Local +Z points away from the body, +Y is gravity-aware dorsal/up.
"""
import numpy as np
NAMES={'none':'Bare tail','rattle':'Rattlesnake rattle','stinger':'Scorpion stinger','mace':'Spiked mace','crescent':'Crescent blade','barb':'Venomous barb','crystal':'Crystal growth','fork':'Forked tail'}
TYPES=tuple(NAMES)
# Design-specific lift in degrees; picked by validating conservative floor clearance.
LIFT={'none':0,'rattle':22,'stinger':30,'mace':33,'crescent':28,'barb':24,'crystal':28,'fork':20}
def unit(v):return np.asarray(v,float)/max(np.linalg.norm(v),1e-10)
def smooth(t):t=np.clip(t,0,1);return t*t*(3-2*t)
def lift_spine(q,arc,kind,anim="idle"):
    if kind=='none':return q
    Q=q.copy();n=int(np.searchsorted(arc,30))
    for j in range(n-1,-1,-1):
        d=q[j]-q[j+1];L=np.linalg.norm(d);h=np.linalg.norm(d[[0,2]])
        angle=np.arctan2(d[1],h)+np.deg2rad(LIFT[kind])*smooth(1-(arc[j]+arc[j+1])/60)
        yaw=np.deg2rad(12 if anim=='move' else 52)*smooth(1-(arc[j]+arc[j+1])/60)
        co,si=np.cos(yaw),np.sin(yaw)
        dx,dz=co*d[0]+si*d[2],-si*d[0]+co*d[2]
        Q[j]=Q[j+1]+L*np.array([dx/h*np.cos(angle),np.sin(angle),dz/h*np.cos(angle)])
    return Q
def socket(q):
    T=unit(q[0]-q[1]);X=unit(np.cross([0,1,0],T));Y=unit(np.cross(T,X))
    return q[0],np.column_stack([X,Y,T])
def primitives(kind,q):
    if kind=='none':return [],[]
    O,B=socket(q);ps=[];tags=[]
    def add(p,tag):ps.append(p);tags.append('tailtip_'+tag)
    def w(p):return O+B@np.asarray(p,float)
    def ell(c,r,tag='skin',blend=.25,basis=None):
        p=w(c);add(dict(kind=0,a=p,b=np.array(r,float),blend=blend,hasx=1,X=B if basis is None else B@basis,c=p),tag)
    def cone(a,b,r1,r2,tag='skin',blend=.22):
        add(dict(kind=1,a=w(a),b=w(b),r1=r1,r2=r2,blend=blend),tag)
    def flat(a,b,r1,r2,flatness=.24,tag='edge',blend=.16):
        roll=np.deg2rad(35);cr,sr=np.cos(roll),np.sin(roll)
        R=np.array([[cr,-sr,0],[sr,cr,0],[0,0,1]])
        A=w(R@a);D=w(R@b);T=unit(D-A);N=B@R[:,0];X=unit(np.cross(N,T))
        add(dict(kind=2,a=A,b=D,r1=r1,r2=r2,blend=blend,X=np.r_[X,N,[0,0,0]],c=[flatness,0,0]),tag)
    # A short socket collar overlaps the actual curved tail, so the
    # optional part doesn't appear suspended from the fine terminal point.
    if kind=='rattle':
        cone((0,0,-4.2),(0,0,1.8),1.20,2.65,'skin',.32)
        for i,(z,rad) in enumerate([(1.2,2.85),(4.1,3.30),(7.0,3.00),(9.8,2.50),(12.1,1.60)]):
            ell((0,0,z),(rad,.83*rad,1.64 if i<4 else 1.42),'ring',.08)
    elif kind=='stinger':
        cone((0,0,-4.5),(0,0,2.1),1.25,2.5,'skin',.35)
        ell((0,.4,3.7),(2.8,2.5,3.5),'skin',.40)
        chain=[((0,.65,4.2),2.1),((0,2.1,7.2),1.85),((0,2.3,10.4),1.25),((0,.4,13.0),.76),((0,-4.4,12.6),.24)]
        for (a,ra),(b,rb) in zip(chain,chain[1:]):cone(a,b,ra,rb,'edge',.23)
    elif kind=='mace':
        cone((0,0,-4.5),(0,0,4.0),1.25,3.4,'skin',.35)
        ell((0,0,5.0),(4.2,4.0,4.4),'edge',.38)
        # Radial heavy barbs and the terminal point; no flat floating spikes.
        for j in range(5):
            t=2*np.pi*j/5
            radial=np.array([np.cos(t),np.sin(t),0]);a=np.array([0,0,4.5])+radial*2.8
            b=np.array([0,0,5.8])+radial*6.6;cone(a,b,1.55,.15,'edge',.16)
        cone((0,0,7.3),(0,0,12.2),2.3,.14,'edge',.18)
    elif kind=='crescent':
        cone((0,0,-4.2),(0,0,2.7),1.2,2.3,'skin',.32)
        # Offset crescent blade sweeps through the vertical plane; thickness
        # is true SDF flattened-cone geometry, not a sprite or overlay.
        path=[((0,1.1,1.6),.25),((0,-1.4,4.2),2.0),((0,-2.7,7.4),2.9),((0,-1.3,10.7),3.05),((0,2.2,12.8),2.3),((0,5.9,12.6),1.35),((0,8.2,9.5),.10)]
        for (a,ra),(b,rb) in zip(path,path[1:]):flat(a,b,ra,rb,.36,'edge',.25)
        ell((0,0,2.0),(1.7,2.7,2.5),'ring',.19)
    elif kind=='barb':
        cone((0,0,-4.4),(0,0,2),1.2,2.1,'skin',.32)
        ell((0,0,3.0),(2.3,2.1,2.6),'skin',.30)
        # Three-pronged venom lance: central long fang and swept-back hooks.
        cone((0,0,3),(0,.9,13.8),2.1,.23,'edge',.22)
        for sg in (-1,1):
            a=(0,0,5);b=(sg*3.4,sg*2.0+1.1,7.0);c=(sg*5.3,sg*2.4+.7,2.5)
            cone(a,b,1.5,1.1,'edge',.20);cone(b,c,1.1,.22,'edge',.20)
    elif kind=='crystal':
        cone((0,0,-4.2),(0,0,3),1.2,2.85,'skin',.28)
        ell((0,0,3.0),(3.2,2.5,3.1),'skin',.3)
        # Multi-prism crystal cluster, each shaft and pointed cap is a real
        # flattened SDF volume. Offset sizes produce an asymmetric silhouette.
        for a,d,r,l in [((0,0,2),(0,.26,1),2.4,12.0),((-1.5,.2,2.5),(-.62,.23,.72),1.9,8.6),((1.3,.1,3.1),(.60,.60,.65),1.65,7.6),((0,-1.4,3),(0,-.58,.80),1.45,6.5)]:
            A=np.array(a);D=unit(d);mid=A+D*l*.64;tip=A+D*l;cone(A,mid,r*.8,r,'crystal',.12);cone(mid,tip,r,.08,'crystal',.07)
    elif kind=='fork':
        cone((0,0,-4.5),(0,0,1.4),1.25,1.85,'skin',.40)
        for sg in (-1,1):
            path=[((0,0,.6),1.55),((sg*2.8,sg*1.5+.5,4.1),1.45),((sg*4.9,sg*2.4+1.8,7.9),.95),((sg*5.4,sg*3.0+3.6,12.5),.12)]
            for (a,ra),(b,rb) in zip(path,path[1:]):cone(a,b,ra,rb,'skin',.34)
    return ps,tags

def clearance(ps,q,r,arc):
    """Conservative floor and nonlocal body broad phase. Ellipsoids use
    exact y-support, cone/flatcone use endpoint bounding spheres."""
    floor=np.inf;body=np.inf;far=arc>=30
    for p in ps:
        blend=p['blend']
        if p['kind']==0:
            a=p['a'];extent=np.linalg.norm(p['X'][1,:]*p['b']);rad=max(p['b'])
            floor=min(floor,a[1]-extent-blend)
            body=min(body,float(np.min(np.linalg.norm(q[far]-a,axis=1)-r[far]-rad-blend)))
        else:
            a,b=p['a'],p['b'];ra,rb=p['r1'],p['r2'];floor=min(floor,a[1]-ra-blend,b[1]-rb-blend)
            # Segment sampling; allow socket's deliberate local overlap.
            for t in np.linspace(0,1,17):
                c=a+(b-a)*t;radius=(1-t)*ra+t*rb
                body=min(body,float(np.min(np.linalg.norm(q[far]-c,axis=1)-r[far]-radius-blend)))
    return floor,body
