#!/usr/bin/env python3
"""Rebuild every generated gallery. Needs no reference image: everything here is raymarched now.
  python review/build_galleries.py [section ...]     sections: parts materials combinations presets stress ownership animation"""
import sys, os, json, dataclasses, collections
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.dirname(HERE); sys.path[:0]=[ROOT,HERE]
import numpy as np
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
import mantis
from mantis import generator as G, anatomy as A, rules as R
from mantis.presets import PRESETS
from sheets import sheet, BG
import generate
OUT=os.environ.get('MANTIS_GALLERIES',os.path.join(ROOT,'galleries')); Y=tuple(G.FACINGS.values()); YN=('Front','Right','Left','Rear'); rep=dataclasses.replace; N=G.Spec()
def _r(s): f=G.render(s); return f.rgb,G.rgba(f)
def slug(t): return ''.join(c if c.isalnum() else '_' for c in t.lower()).strip('_').replace('__','_').replace('__','_')
def four(ex,section,name,title,sub,items,columns=2,per=8,scale=3):
    """items: [(label,note,spec)] -> labelled four-facing sheets plus a native transparent PNG for every sprite"""
    d=os.path.join(OUT,section); nd=os.path.join(d,'native',name); os.makedirs(nd,exist_ok=True); specs=[rep(s,yaw=y) for _,_,s in items for y in Y]; im=list(ex.map(_r,specs,chunksize=4)); rows=[]
    for i,(l,n,s) in enumerate(items):
        q=im[i*4:i*4+4]; rows.append((l,n,[a for a,_ in q]))
        for lab,(_,b) in zip(G.FACINGS,q): Image.fromarray(b).save(os.path.join(nd,f'{slug(l)}_{lab}.png'))
    json.dump({slug(l):dataclasses.asdict(s) for l,_,s in items},open(os.path.join(nd,'configs.json'),'w'),indent=1); k=(len(rows)+per-1)//per
    for p in range(k): sheet(os.path.join(d,f'{name}_{p+1:02d}.png' if k>1 else f'{name}.png'),title+(f' ({p+1} of {k})' if k>1 else ''),sub,rows[p*per:p*per+per],YN,scale,columns)
    print(section,name,len(items),flush=True)
C=rep(N,material='chitin')
def parts(ex):
    note='Neutral chitin and neutral eyes. Each facing raymarched separately. 3x nearest'
    four(ex,'parts','bodies','BODIES',note,[(b,'',rep(C,body=b)) for b in A.BODIES])
    four(ex,'parts','heads','HEADS',note,[(b,'',rep(C,head=b)) for b in A.HEADS]+[('viper','EXPERIMENTAL, not in random pool',rep(C,head='viper',eyes='serpent'))])
    four(ex,'parts','jaws','MANDIBLES',note,[(b,'',rep(C,jaw=b,jaw_material='pale_chitin')) for b in A.JAWS])
    four(ex,'parts','antennae','ANTENNAE',note,[(b,'',rep(C,antenna=b)) for b in A.ANTENNAE])
    four(ex,'parts','scythes','SCYTHES AND SWORD ARMS',note,[(b,'',rep(C,scythe=b,arm_material='arm_chitin')) for b in A.SCYTHES])
    four(ex,'parts','eyes','EYE STYLES',note,[(b,'PENDING, not in random pool' if b in G.PENDING_EYES else '',rep(C,eyes=b)) for b in G.EYE_STYLES])
    four(ex,'parts','accessories','ACCESSORIES',note,[(b,'',rep(C,body='broad',accessories=(b,))) for b in A.BODY_ACCESSORIES+A.SCYTHE_ACCESSORIES])
    four(ex,'parts','patterns','PATTERNS',note,[(b,'',rep(N,pattern=b)) for b in G.PATTERNS if b]+[('veins on amethyst','',rep(N,material='amethyst',pattern='veins')),('inlay on sapphire','',rep(N,material='sapphire',pattern='inlay'))])
def materials(ex):
    note='Same creature, pose and light. Gold eyes are the neutral review ramp. 3x nearest'
    four(ex,'materials','approved_materials','MATERIALS WITH A RECORDED APPROVAL',note,[(m.replace('_',' '),'',rep(N,material=m)) for m in R.APPROVED_MATERIALS])
    four(ex,'materials','study_materials','STUDY MATERIALS (no approval recorded)',note,[(m.replace('_',' '),'study',rep(N,material=m)) for m in R.STUDY_MATERIALS])
    four(ex,'materials','living_bone_bodies','LIVING BONE ON EVERY BODY','Dominant skeleton with residual flesh. Primary only',[(b,'',rep(N,body=b,material='living_bone',eyes='gallery')) for b in A.BODIES])
def combinations(ex):
    P=('natural','stone','jade','gold','silver','bronze','ruby','sapphire','amethyst','living_bone','living_wood','living_darkness')
    for p in P:
        ov=[o for o in G.OVERLAYS if R.compatible(p,o)]
        four(ex,'combinations','primary_'+p,f'{p.replace("_"," ").upper()} + EVERY COMPATIBLE SECONDARY','The primary hide stays dominant. Status in brackets is the recorded status of the secondary effect',[(f'{p} + {o}'.replace('_',' '),'['+R.OVERLAY_STATUS[o].split(',')[0].split(' (')[0]+']',rep(N,material=p,overlays=(o,))) for o in ov],per=14)
    four(ex,'combinations','two_secondaries','TWO SECONDARIES','Layer ownership and depth order with two effects at once',[(f'{p} + {a} + {b}'.replace('_',' '),'',rep(N,material=p,overlays=(a,b))) for p,a,b in (('natural','mist','darkness'),('stone','mist','darkness'),('stone','blossom','mist'),('jade','blossom','mist'),('ruby','darkness','ink'),('gold','thicket','mist'),('sapphire','frost','mist'),('amethyst','thousand_eyed','darkness'))])
def presets(ex):
    S=dict(ruby_duelist='Accepted 15 Dec 2026',sapphire_regent='Historical preset',sapphire_regent_ruby='Historical preset',viper_chimera='EXPERIMENTAL cross-species head')
    four(ex,'presets','named_presets','NAMED PRESETS','Original configurations. 3x nearest',[(k.replace('_',' ').title(),S[k],s) for k,s in PRESETS.items()])
    for k,s in PRESETS.items(): four(ex,'presets',k,k.replace('_',' ').upper(),S[k]+'. 5x nearest',[(k.replace('_',' ').title(),S[k],s)],1,scale=5)
def stress(ex):
    it=[]
    for s in range(48):
        q=generate.roll(s,s<32); it.append((f'seed {s}',' / '.join(x for x in (q.material,*q.overlays,q.head,q.scythe,*q.accessories) if x).replace('_',' ')[:58],q))
    four(ex,'stress','seeds','DETERMINISTIC STRESS GALLERY','Seeds 0-31: approved pool. Seeds 32-47: study materials too. Reproduce with generate.py --seed N (--material-pool all from 32)',it)
def _layers(s):
    f=G.render(s,keep_layers=True); return f.rgb,f.owner,f.names,{k:[(p[0],p[1],p[2]) for p in v] for k,v in f.layers.items()}
PAL=np.array([(96,160,86),(214,170,70),(240,230,110),(190,110,60),(120,200,200),(200,80,110),(150,90,200),(90,120,220),(230,140,180),(160,160,160),(220,220,220),(120,80,60),(70,70,90)],np.uint8)
def ownership(ex):
    d=os.path.join(OUT,'ownership'); os.makedirs(d,exist_ok=True); T=[('Ruby Duelist',PRESETS['ruby_duelist']),('Sapphire Regent',PRESETS['sapphire_regent']),('Stone + ink',rep(N,material='stone',overlays=('ink',))),('Stone + blossom',rep(N,material='stone',overlays=('blossom',))),('Chitin + thousand-eyed + wings',rep(N,overlays=('thousand_eyed',),accessories=('Spread wings','Blade fin'))),('Living Bone + darkness',rep(N,material='living_bone',overlays=('darkness',)))]
    cut=[(),('head','eyes','mandibles','antennae'),('arm_left',),('arm_right',),('body',)]; rows=[]; rec=[]
    for l,s in T:
        r=[]
        for y in (0,90):
            rgb,own,names,_=_layers(rep(s,yaw=y)); o=np.full(rgb.shape,BG,np.uint8); m=own>=0; o[m]=PAL[own[m]%len(PAL)]; r+=[rgb,o] if y==0 else [o]
        for c in cut[1:]:
            a,own,names,_=_layers(rep(s,remove=c)); r.append(a); g=[names[i] for i in np.unique(own[own>=0])]; bad=[n for n in g if any(n==x or n.startswith(x+'_') for x in c)]; rec.append(dict(case=l,removed=c,remaining=g,leaked=bad))
        rows.append((l,'owner colours come from the renderer, not from paint',r))
    sheet(os.path.join(d,'ownership_and_removal.png'),'OWNERSHIP AND REMOVAL','Removing a part removes everything attached to it. Environment ink pools stay',rows,['Composite','Owners front','Owners right','Head removed','Left arm removed','Right arm removed','Body removed'],3,1)
    json.dump(rec,open(os.path.join(d,'removal_results.json'),'w'),indent=1); print('ownership leaks:',[r for r in rec if r['leaked']],flush=True)
    for l,s in (T[0],T[3]):
        _,_,_,L=_layers(s); r=[]
        for k,v in L.items():
            a=np.full((192,240,3),BG,np.uint8)
            for yy,xx,c in v: a[yy,xx]=c
            r.append((k,'',[a]))
        sheet(os.path.join(d,'layers_'+slug(l)+'.png'),'SEPARATE LAYERS: '+l.upper(),'Each layer rendered unoccluded with its own depth buffer',r,['Front'],3,4)
def animation(ex):
    d=os.path.join(OUT,'animation'); os.makedirs(d,exist_ok=True); cov=[]; AN=('idle','move','scythe','praying')
    T=[('ruby_duelist',PRESETS['ruby_duelist']),('sapphire_regent',PRESETS['sapphire_regent']),('jade',rep(N,material='jade')),('living_bone_darkness',rep(N,material='living_bone',overlays=('darkness',))),('living_ink',rep(N,material='living_ink')),('blossoming_thicket',rep(N,material='blossoming_thicket')),('living_flame',rep(N,material='living_flame')),('chitin_mist_frost',rep(N,overlays=('frost','mist'))),('winged_thousand_eyed',rep(N,material='thousand_eyed',accessories=('Folded wings','Serrated spine')))]
    for n,s in T:
        S=[rep(s,anim=a,frame=f,yaw=y) for a in AN for y in Y for f in range(6)]; im=[a for a,_ in ex.map(_r,S,chunksize=4)]; rows=[]
        for i,a in enumerate(AN):
            for j in range(4):
                fr=im[(i*4+j)*6:(i*4+j)*6+6]; rows.append((f'{a} {YN[j].lower()}','',fr))
                for k,g in enumerate(fr):
                    m=(g!=BG).any(-1); ys,xs=np.nonzero(m); cov.append(dict(creature=n,anim=a,facing=YN[j],frame=k,pixels=int(m.sum()),touches_canvas_edge=bool(xs.min()==0 or xs.max()==239 or ys.min()==0 or ys.max()==191)))
            fw=[np.hstack([im[(i*4+j)*6+k] for j in range(4)]) for k in range(6)]; fw=[Image.fromarray(x).resize((x.shape[1]*2,x.shape[0]*2),0) for x in fw]; fw[0].save(os.path.join(d,f'{n}_{a}.gif'),save_all=True,append_images=fw[1:],duration=110,loop=0)
        sheet(os.path.join(d,f'{n}_frames.png'),f'{n.replace("_"," ").upper()}: ALL SIX FRAMES','Idle, move, scythe strike and praying strike in four facings. 2x nearest',rows,[f'frame {k}' for k in range(6)],2,2); print('animation',n,flush=True)
    e=[c for c in cov if c['touches_canvas_edge']]; json.dump(dict(creatures=len(T),animations=AN,frames=6,facings=YN,rendered=len(cov),touching_canvas_edge=e,cells=cov),open(os.path.join(d,'coverage.json'),'w'),indent=1); print('frames',len(cov),'touch edge',len(e))
if __name__=='__main__':
    S=sys.argv[1:] or ['parts','materials','combinations','presets','stress','ownership','animation']
    with ProcessPoolExecutor(int(os.environ.get('JOBS',os.cpu_count() or 1))) as ex:
        for s in S: globals()[s](ex)
