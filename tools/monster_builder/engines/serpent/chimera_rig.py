"""Optional Chimera socket/part adapter. No default geometry changes.

Body positions use normalized arc length (tail=0, neck=1); bases are
rotation-minimizing posed spine frames. All donor geometry is evaluated
before the same unified SDF raymarch, never pasted sprites.
"""
from dataclasses import dataclass
import numpy as np
from donor_sources import mantis_core as M
from donor_sources.tortoise.heads import build_head
from donor_sources.tortoise.fantasy_heads import FANTASY_HEADS,build_fantasy_design,FINISH
from sdf3d import rot_x,rot_y,rot_z

def unit(a):return a/max(np.linalg.norm(a),1e-10)
@dataclass(frozen=True)
class Socket:
    id:str;kind:str;origin:np.ndarray;basis:np.ndarray;radius:float;arc:float|None;side:int=0;parent:str='body'
    def at(self,p):return self.origin+self.basis@np.asarray(p,float)
    def json(self):return dict(id=self.id,kind=self.kind,origin=self.origin.tolist(),basis=self.basis.tolist(),radius=self.radius,arc=self.arc,side=self.side,parent=self.parent)
# Exact existing game kind IDs: arm, leg, head, wing, tail, fin, horn, eye, mouth, spines.
BODY_SLOTS=(
    ('arms','arm',.923,.88,.30),('legs_front','leg',.66,.82,.30),
    ('legs_mid','leg',.47,.82,.40),('legs_rear','leg',.26,.82,.40),
    ('wings','wing',.78,.68,-.35),('fins','fin',.57,.9,0.0),
)
DONORS={'mantis_classic_scythe':'arm','mantis_classic_head':'head','tortoise_triceratops':'head'}
def sample(model,t):
    arc=model['arc'];a=t*arc[-1];i=min(len(arc)-2,max(0,np.searchsorted(arc,a)-1));f=(a-arc[i])/(arc[i+1]-arc[i])
    mix=lambda v:v[i]*(1-f)+v[i+1]*f
    center=mix(model['q']);radius=float(mix(model['r']));T=unit(mix(model['tan']))
    B=mix(model['bell']);B=unit(B-T*np.dot(B,T));X=unit(np.cross(T,B));return center,radius,X,T,B
def sockets(m):
    all={}
    def add(name,kind,p,R,r,t,sg=0,parent='body'):all[name]=Socket(name,kind,np.asarray(p,float),np.asarray(R,float),r,t,sg,parent)
    for prefix,kind,t,x,b in BODY_SLOTS:
        c,r,X,T,B=sample(m,t)
        for side,name in ((1,'left'),(-1,'right')):
            # Upper arms use up/forward tangential neck frame; limb donors
            # have their own local articulation, not fixed world pixels.
            R=np.column_stack([X,T,B])
            if kind=='arm':
                # Arm shoulder follows arc and side but holds an upright,
                # gravity-aware thorax frame, with yaw from the actual head.
                F=unit(np.array([m['head_frame'][0,2],0,m['head_frame'][2,2]]));Y=np.array([0.,1.,0.]);A=unit(np.cross(Y,F));R=np.column_stack([A,Y,F])@rot_y(side*2)
            else:R=np.column_stack([X,-B,T])
            p=c+r*(side*x*X+b*B)
            add(f'{prefix}_{name}',kind,p,R,r,t,side)
    for name,t,kind in [('back',.70,'spines'),('tail',.045,'tail'),('dorsal_fin',.52,'fin')]:
        c,r,X,T,B=sample(m,t);add(name,kind,c-r*B,np.column_stack([X,-B,T]),r,t)
    Q=m['head_root'];R=m['head_frame'];h=m['head_scale']
    add('head','head',Q,R,float(m['r'][-1]),1.)
    for name,kind,p,side in [('jaw','mouth',(0,-1.7,-2),0),('eye_left','eye',(5.05,1.65,4.25),1),('eye_right','eye',(-5.05,1.65,4.25),-1),('horn_left','horn',(3.7,2.5,-1.1),1),('horn_right','horn',(-3.7,2.5,-1.1),-1),('crown','head_accessory',(0,3.0,.2),0),('muzzle','mouth',(0,-1.45,10.25),0)]:
        add(name,kind,Q+R@(np.array(p)*h),R,1.7,None,side,'head')
    return all
def normalize(rows):
    # Wire format: [{socket, donor, material?, scale?}] or tuple rows.
    return tuple((str(x['socket']),str(x['donor']),str(x.get('material','inherit')),float(x.get('scale',1.))) if isinstance(x,dict) else (str(x[0]),str(x[1]),str(x[2]),float(x[3])) for x in rows)
def validate(rows,materials):
    seen=set();kinds={f'{a}_{b}':k for a,k,*_ in BODY_SLOTS for b in ('left','right')};kinds['head']='head'
    for socket,donor,material,scale in rows:
        assert socket not in seen and socket in kinds and DONORS.get(donor)==kinds[socket],(socket,donor)
        assert material=='inherit' or material in materials
        assert .5<=scale<=1.6
        seen.add(socket)
    return rows
def apply(m,rows):
    rig=sockets(m);m['rig']=rig;m['donor_info']={};m['part_owners']=list(m['owners'])
    if not rows:return m
    ps=m['pr'];ow=m['owners'];meta=m['effects'];eyes=m['eyes']
    if any(x[0]=='head' for x in rows):
        # Replace only the native skull/jaw/eye/head accessory geometry. Body,
        # morphotype (hood etc.), tail, and independent dorsal layers remain.
        remove={'head','jaw','eye','horn','horns','fang','tongue','mouth_inside'}
        keep=[i for i,o in enumerate(ow) if o not in remove]
        ps[:]=[ps[i] for i in keep];ow[:]=[ow[i] for i in keep]
        new={j:meta[i] for j,i in enumerate(keep) if i in meta};meta.clear();meta.update(new);eyes.clear()
    owners=list(ow); info=m['donor_info']
    s=m['spec'];phase=2*np.pi*s.frame/({'idle':10,'move':8,'bite':8,'crush':6}[s.anim]);i=int(round(phase/(2*np.pi)*6))%6
    donor_anim='move' if s.anim=='move' else 'idle'
    core=M.model(donor_anim,i,anatomy=True)
    shift,pitch,yaw,flick=M.pose(donor_anim,i);turn=rot_y(yaw)@rot_x(pitch)
    skull=M.v(0,18,-4)+shift+turn@(M.v(0,46,14)-M.v(0,18,-4))
    for slot,donor,material,mult in rows:
        sock=rig[slot];asp=m['plan']['hide'] if material=='inherit' else material
        tag='chimera_'+slot
        base=sock.origin;basis=sock.basis
        def put(p,sub='skin',finish=None,eye=None):
            idx=len(ps);ps.append(p);ow.append(tag);owners.append(slot)
            info[idx]=dict(socket=slot,donor=donor,sub=sub,finish=finish,material=asp,origin=base,basis=basis,eye=eye)
            return p
        def ell(c,r,R,blend=.1,sub='skin',finish=None,eye=None):
            return put(dict(kind=0,a=c,b=np.array(r),blend=blend,hasx=1,X=R,c=c),sub,finish,eye)
        def cone(a,b,ra,rb,blend=.1,sub='skin',finish=None):
            return put(dict(kind=1,a=a,b=b,r1=ra,r2=rb,blend=blend),sub,finish)
        if donor=='mantis_classic_scythe':
            # Original articulated classic arm (including teeth and blade);
            # remove donor thorax transform, then mount in Serpent socket.
            segs=core['arm_left' if sock.side>0 else 'arm_right'];origin=segs[0].args[0]
            sc=1.18*mult
            def at(v):
                local=turn.T@(v-origin)
                local[0]*=.38  # nearly sagittal arm fold instead of lateral splay
                # Fit upper arm forward without translating the attachment root;
                # donor forearm/blade shape and idle articulation stay intact.
                reach=np.array([0.,-1.0,6.0])*(0. if np.linalg.norm(local)<1e-7 else 1.)
                return base+basis@(local+reach)*sc
            for n,p in enumerate(segs):
                u,v,ra,rb=p.args;cone(at(u),at(v),ra*sc,rb*sc,p.blend*sc,sub='blade' if n>=3 else 'skin')
            # Joint seat fills collar without modifying the underlying spine.
            ell(base,(2.6*sc,2.5*sc,2.6*sc),basis,.45)
        elif donor=='mantis_classic_head':
            sc=1.12*mult;base=sock.at((0,1.5,1.8));gaze=rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55)
            def at(v):return base+basis@(v-skull)*sc
            for name in ('head','eyes','mandibles','antennae'):
                for p in core[name]:
                    sub='eye' if name=='eyes' else 'head_detail' if name in ('mandibles','antennae') else 'skin'
                    if p.kind=='ellipsoid':
                        u,r=p.args;R=basis;center=at(u);rad=np.array(r)*sc
                        sg=np.sign((basis.T@(center-base))[0]);ee=(center,rad,R,sg) if sub=='eye' else None
                        ell(center,rad,R,p.blend*sc,sub,eye=ee)
                        if ee is not None:
                            eyes[len(ps)-1]=(center,rad,np.array([sg,0.,0.]));rig['eye_left' if sg>0 else 'eye_right']=Socket('eye_left' if sg>0 else 'eye_right','eye',center,R,float(rad[0]),None,int(sg),'head')
                    else:
                        u,v,ra,rb=p.args;cone(at(u),at(v),ra*sc,rb*sc,p.blend*sc,sub)
            rig['jaw']=Socket('jaw','mouth',base+basis@np.array([0,-4,4])*sc,basis,2.0,None,0,'head')
            rig['muzzle']=Socket('muzzle','mouth',base+basis@np.array([0,-7,5])*sc,basis,2.,None,0,'head')
            rig['crown']=Socket('crown','head_accessory',base+basis@np.array([0,4.8,0])*sc,basis,2.,None,0,'head')
            for side,sg in [('left',1),('right',-1)]:
                p=base+basis@np.array([sg*3,3,1])*sc;rig['horn_'+side]=Socket('horn_'+side,'horn',p,basis,1.1,None,sg,'head')
                rig['antenna_'+side]=Socket('antenna_'+side,'head_accessory',p,basis,1.1,None,sg,'head')
        else:
            # Tortoise exact Triceratops head geometry including brow horns,
            # frill, beak and original eye seats. Use original callbacks.
            face=FANTASY_HEADS['triceratops'];sc=1.35*mult;base=sock.at((0,1.2*sc,3.2*sc))
            hinge=np.array([0,face['mouth']-.25,-3.6])*sc;J=rot_x(m['gape'])
            def owner_frame(own):
                return (base+basis@(hinge-J@hinge),basis@J) if own=='jaw' else (base,basis)
            def E(c,r,own='head',rot=None,**kw):
                o,B=owner_frame(own);center=o+B@(np.asarray(c)*sc);rad=np.asarray(r)*sc;R=B if rot is None else B@rot
                sg=np.sign(c[0]);ee=(center,rad,R,sg) if own=='eyes' else None
                p=ell(center,rad,R,kw.get('blend',0)*sc,'eye' if own=='eyes' else 'beak' if own=='beak' else 'skin',eye=ee)
                if ee is not None:
                    eyes[len(ps)-1]=(center,rad,np.array([sg,0.,0.]));rig['eye_left' if sg>0 else 'eye_right']=Socket('eye_left' if sg>0 else 'eye_right','eye',center,R,float(rad[0]),None,int(sg),'head')
                return p
            def C(a,b,r1,r2,own='head',**kw):
                o,B=owner_frame(own);return cone(o+B@(np.array(a)*sc),o+B@(np.array(b)*sc),r1*sc,r2*sc,kw.get('blend',0)*sc,'beak' if own=='beak' else 'skin')
            first=len(ps);build_head(face,E,C,2);build_fantasy_design(face,E,C)
            for idx in range(first,len(ps)):info[idx]['finish']=ps[idx].get('head_finish')
            rig['jaw']=Socket('jaw','mouth',base+basis@hinge,basis@J,2.2,None,0,'head')
            rig['muzzle']=Socket('muzzle','mouth',base+basis@np.array([0,0,10.1])*sc,basis,2.,None,0,'head')
            rig['crown']=Socket('crown','head_accessory',base+basis@np.array([0,7.1,-5.4])*sc,basis,2.,None,0,'head')
            for side,sg in [('left',1),('right',-1)]:
                rig['horn_'+side]=Socket('horn_'+side,'horn',base+basis@np.array([sg*3.2,4.5,2.25])*sc,basis,1.8,None,sg,'head')
    m['part_owners']=owners
    return m
