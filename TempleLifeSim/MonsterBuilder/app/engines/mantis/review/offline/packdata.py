import json,os,sys
sys.path.insert(0,'/home/claude/work/scripts')
import ch,sc
D='/home/claude/work/out/mantis_restored/mantis/data/'
H={}
r=lambda x:round(float(x),3)
for n in 'arrowhead shield crowned longface hammerhead conehead hooded broadjaw domed'.split():
    f=f'h4_{n}.json' if os.path.exists(f'h4_{n}.json') else f'hd_{n}.json';e,d=json.load(open(f));d={k:r(v) for k,v in d.items()}
    sk=[dict(c=[0,d['sy'],d['sz']],r=[d['rx'],d['ry'],d['rz']]),dict(a=[0,d['jy'],d['jz']],b=[0,d['ty'],d['tz']],ra=d['jr'],rb=d['tr'],blend=max(0,d['bl']))]
    if 'h1' in d:sk.append(dict(a=[0,d['h1'],d['h2']],b=[0,d['k1'],d['k2']],ra=d['hr'],rb=d['kr'],blend=max(0,d['hb'])))
    if 'w0' in d:
        for s in(-1,1):sk.append(dict(a=[s*d['w0'],d['w1'],d['w2']],b=[s*d['u0'],d['u1'],d['u2']],ra=d['wr'],rb=d['ur'],blend=max(0,d['wb'])))
    if 'gy' in d:sk.append(dict(c=[0,d['gy'],d['gz']],r=[d['g1'],d['g2'],d['g3']],blend=max(0,d['gb'])))
    if 'x0' in d:
        for s in(-1,1):sk.append(dict(a=[s*d['x0'],d['x1'],d['x2']],b=[s*d['q0'],d['q1'],d['q2']],ra=d['xr'],rb=d['qr'],blend=max(0,d['xb'])))
    H[n]=dict(residual=e,skull=sk,eye=dict(c=[d['ex'],d['ey'],d['ez']],r=[d['ex_'],d['ey_'],d['ez_']]),antenna_root=[d['ax'],d['ay'],d['az']],
      jaw_classic=dict(a=[d['mx'],d['my'],d['mz']],b=[d['nx'],d['ny'],d['nz']]),jaw_mount=[0,r(d['ty']+5.1),r(d['tz']-4.5)])
if os.path.exists('viper.json'):H['viper']=json.load(open('viper.json'))
mo=json.load(open('mounts.json')) if os.path.exists('mounts.json') else {}
for k,v in mo.items():H[k]['jaw_mount']=v
json.dump(H,open(D+'heads.json','w'),indent=1)
json.dump({n:ch.start(n) for n in ch.JN},open(D+'jaws.json','w'))
json.dump({n.replace('_new',''):ch.start(n) for n in ch.AN if n not in('spiral','spiral_old')},open(D+'antennae.json','w'))
S={}
for n in 'saw sickle cleaver hook fork thorn sword scimitar'.split():
    d=sc.start(n);k=2 if n in('sword','scimitar') else 1;p=d['pts'];ys=[p[j] for e in d['edges'] if e[2]==k for j in e[:2]];tip=min(ys,key=lambda a:a[1])
    mid=min(ys,key=lambda a:abs(a[1]-tip[1]*.5)-.3*a[3]);d['spine']=[mid[:3],tip[:3]];S[n]=d
json.dump(S,open(D+'scythes.json','w'))
import mantis_antenna_fit as AF
J=json.load(open(D+'antennae.json'));J['spiral_tilt']=ch.from_prims(AF.antenna_parts('spiral','classic'));json.dump(J,open(D+'antennae.json','w'))
# art director request: hammerhead eyes must not look cut off. The board's exact eye is kept as eye_board.
b=json.load(open(D+'heads.json'));h=b['hammerhead'];h['eye_board']=dict(h['eye']);h['eye']=dict(c=[10.8,.75,1.55],r=[3.6,3.7,3.6]);h['eye_options']=dict(larger=dict(c=[10.8,.75,1.85],r=[4.33,4.45,4.22]),extra_large=dict(c=[11.4,.75,2.15],r=[5.0,4.73,5.0]));json.dump(b,open(D+'heads.json','w'),indent=1)
