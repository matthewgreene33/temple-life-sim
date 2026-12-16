"""Interchangeable, posed anatomy. Classic parts are the untouched production geometry;
variants are cone/ellipsoid chains solved against the original boards, stored in data/*.json."""
import json, os
import numpy as np
from beast_mantis import model as neutral, pose, arm_angles, v
from mantis_body_forms import body_model, BODY_FORMS
from sdf3d import C, E, rot_x, rot_y, rot_z
from . import skeleton as _sk
from blade import Flat

_D = os.path.join(os.path.dirname(os.path.abspath(__file__)),'data')
_j = lambda f: json.load(open(os.path.join(_D,f)))
HEAD, JAW, ANT, SCY = _j('heads.json'), _j('jaws.json'), _j('antennae.json'), _j('scythes.json')
BODIES = tuple(BODY_FORMS)
HEADS = ('classic','arrowhead','shield','crowned','longface','hammerhead','conehead','hooded','broadjaw','domed')
JAWS = ('classic','hooked','serrated','crusher','needle','stag','tusk','shovel','crescent','antler_jaw')
ANTENNAE = ('classic','whip','hook','club','feather','fork','beaded','spiral')
SCYTHES = ('classic','saw','sickle','cleaver','hook','fork','thorn','sword','scimitar')
BODY_ACCESSORIES = ('Folded wings','Carapace','Dorsal spines','Raised crest','Spread wings','Shoulder guards','Forked tail','Petal frills')
SCYTHE_ACCESSORIES = ('Wrist crown','Serrated spine','Blade fin','Recurved hooks')
ALT_ANTENNAE = ('spiral_tilt',)      # the last approved side-tilt rebuild of Spiral, kept beside the original-board Spiral
EXPERIMENTAL_HEADS = ('viper',)      # cross-species study; never in the random pool
REJECTED = {'scythe':('crescent',),'jaw':('trident','axe','corkscrew','scorpion_claw','cage','twin_sickles')}

def _frames(anim, frame):
    shift,pitch,yaw,flick = pose(anim,frame); o = v(0,18,-4); turn = rot_y(yaw)@rot_x(pitch)
    return o+shift+turn@(v(0,46,14)-o), rot_y(yaw*.4)@rot_x(pitch*.3)@rot_z(flick*.55), turn, flick

def _cone(L, a, b, ra, rb, blend=0.):
    l = np.linalg.norm(a-b)
    if l < 1e-3: return E(L,a,(max(ra,rb),)*3)
    ra = min(ra,rb+l*.98); rb = min(rb,ra+l*.98); return C(L,a,b,ra,rb,blend=max(0.,blend))

def _oval(L, c, r, R):
    return E(L,c,r) if np.allclose(R,np.eye(3),atol=1e-14) else E(L,c,r,xform=R,center=c)

def head_parts(head, jaw, antenna, anim='idle', frame=0):
    c,R,turn,flick = _frames(anim,frame); base = neutral(anim,frame,anatomy=True); out = {}
    at = lambda p: c+R@np.asarray(p,float)
    if head == 'classic': out['head'],out['eyes'] = base['head'],base['eyes']; d = None
    else:
        d = HEAD[head]
        out['head'] = [_oval('head',at(q['c']),q['r'],R) if 'c' in q else _cone('head',at(q['a']),at(q['b']),q['ra'],q['rb'],q.get('blend',0.)) for q in d['skull']]
        for p,q in zip(out['head'],d['skull']): p.blend = max(0.,q.get('blend',0.))
        out['head'][0].blend = 0.
        e = d['eye']; out['eyes'] = [_oval('eyes',at((s*e['c'][0],e['c'][1],e['c'][2])),e['r'],R) for s in (-1,1)]
        if head == 'viper': out['eyes'] = [E('eyes',at((s*e['c'][0],e['c'][1],e['c'][2])),e['r']) for s in (-1,1)]
    # mandibles
    if jaw == 'classic' and head == 'classic': out['mandibles'] = base['mandibles']
    elif jaw == 'classic':
        m = d['jaw_classic']; out['mandibles'] = [_cone('mandibles',at((s*m['a'][0],*m['a'][1:])),at((s*m['b'][0],*m['b'][1:])),1.4,.55) for s in (-1,1)] if m else []
    else:
        g = JAW[jaw]; k = np.zeros(3) if d is None else np.array(d['jaw_mount']); out['mandibles'] = _chain('mandibles',g,lambda p,s: at((s*(p[0]+k[0]),p[1]+k[1],p[2]+k[2])))
    # antennae
    if antenna == 'classic' and head == 'classic': out['antennae'] = base['antennae']
    else:
        root = np.array([3.,3.,1.]) if d is None else np.array(d['antenna_root'],float)
        if antenna == 'classic':
            o = []
            for s in (-1,1):
                r = at((s*root[0],root[1],root[2])); m = r+R@rot_z(flick*s)@v(s*7,11,2); t = m+R@rot_x(2*flick)@rot_z(flick*s)@v(s*7,5,5); o += [C('antennae',r,m,1,.8),C('antennae',m,t,.8,.58)]
            out['antennae'] = o
        else:
            g = ANT[antenna]; r0 = np.array([3.,3.,1.])
            def tr(p,s):
                A = rot_z(s*flick)@rot_x(flick*.4); q = np.asarray(p[:3])-r0; return at(np.array([s*root[0],root[1],root[2]])+A@(q*[s,1,1]))
            out['antennae'] = _chain('antennae',g,tr)
    if head == 'viper': out['antennae'] = []; out['mandibles'] = [_oval('mandibles',at(d['jaw_plate']['c']),d['jaw_plate']['r'],R)]
    return {k:p for k,p in out.items() if p}

def _chain(L, g, tr):
    o = []
    for s in (-1,1):
        for e in g['edges']:
            a,b = g['pts'][e[0]],g['pts'][e[1]]; o.append(_cone(L,tr(a,s),tr(b,s),a[3],b[3],e[2] if o else 0.))
    return o

KIND = {1:'',2:'_steel',3:'_grip',4:'_cord'}
def blade_parts(base, style, anim, frame, s):
    name = 'arm_left' if s>0 else 'arm_right'; old = base[name]
    if style == 'classic': return {name:list(old)}
    g = SCY[style]; w = old[2].args[1]; _,pitch,yaw,_ = pose(anim,frame); _,_,_,a,h = arm_angles(anim,frame,s); R = rot_y(yaw)@rot_x(pitch)@rot_y(s*h)@rot_x(a)
    out = {name:list(old[:3])}
    for i,j,k,bl,fl in g['edges']:
        p,q = g['pts'][i],g['pts'][j]; tr = lambda z: w+R@v(-s*z[0],z[1],z[2]); L = name+KIND[k]; ps = out.setdefault(L,[]); c = _cone(L,tr(p),tr(q),p[3],q[3],bl)
        if fl < .995 and c.kind=='cone': n = g['nrm'][str(k)]; c = Flat(L,*c.args,R@v(-s*n[0],n[1],n[2]),max(.12,fl),blend=c.blend)
        ps.append(c)
    for ps in out.values(): ps[0].blend = 0.
    return out

def rig(parts, style, anim, frame):
    """Attachment proxy: every effect and accessory sees the body, plus a two-segment blade that follows the real one."""
    p = dict(parts)
    if style != 'classic':
        g = SCY[style]; base = neutral(anim,frame,anatomy=True); _,pitch,yaw,_ = pose(anim,frame)
        for s in (-1,1):
            n = 'arm_left' if s>0 else 'arm_right'
            if n not in parts: continue
            w = base[n][2].args[1]; _,_,_,a,h = arm_angles(anim,frame,s); R = rot_y(yaw)@rot_x(pitch)@rot_y(s*h)@rot_x(a)
            m,t = [w+R@v(-s*z[0],z[1],z[2]) for z in g['spine']]
            p[n] = list(parts[n][:3])+[C(n,w,m,2.2,1.6),C(n,m,t,1.6,.25)]
    return p

def build(body='classic', head='classic', jaw='classic', antenna='classic', scythe='classic', anim='idle', frame=0, skeletal=False):
    for val,ok in ((body,BODIES),(head,HEADS+EXPERIMENTAL_HEADS),(jaw,JAWS),(antenna,ANTENNAE+ALT_ANTENNAE),(scythe,SCYTHES)):
        if val not in ok: raise ValueError(f'Unknown or rejected part: {val}')
    parts = body_model(body,anim,frame); base = neutral(anim,frame,anatomy=True)
    for k in ('head','eyes','mandibles','antennae'): parts.pop(k)
    parts.update(head_parts(head,jaw,antenna,anim,frame))
    for s in (-1,1):
        n = 'arm_left' if s>0 else 'arm_right'; parts.pop(n); parts.update(blade_parts(base,scythe,anim,frame,s))
    if skeletal: parts = _sk.convert(parts,anim,frame,body,study=skeletal=='study')
    order = ['body','head','eyes','mandibles','antennae']+[k for k in parts if k.startswith('arm_')]
    return {k:parts[k] for k in order if parts.get(k)}
