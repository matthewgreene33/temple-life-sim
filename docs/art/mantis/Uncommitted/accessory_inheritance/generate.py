#!/usr/bin/env python3
"""Generate a Mantis. Examples:
  python generate.py --preset ruby_duelist --out out
  python generate.py --material jade --body leaf --head crowned --jaw stag --antenna feather --scythe sickle --eyes opal --overlay blossom
  python generate.py --seed 7 --material-pool approved --anim scythe --all-frames
"""
import argparse, json, os, random, dataclasses
import numpy as np
from PIL import Image
import mantis
from mantis import generator as G, rules as R, anatomy as A
from mantis.presets import PRESETS
def roll(seed, approved=True):
    r=random.Random(seed); p={k:r.choice(v) for k,v in R.POOL.items()}; m=r.choice(R.APPROVED_MATERIALS if approved else R.APPROVED_MATERIALS+R.STUDY_MATERIALS)
    ov=[o for o in G.OVERLAYS if R.compatible(m,o) and (not approved or R.OVERLAY_STATUS[o].startswith('approved'))]; ov=(r.choice(ov),) if ov and r.random()<.5 else ()
    acc=tuple(a for a in (r.choice(A.BODY_ACCESSORIES+(None,)*4),r.choice(A.SCYTHE_ACCESSORIES+(None,)*4)) if a)
    return G.Spec(material=m,overlays=ov,accessories=acc,**p)
def main():
    a=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter); add=a.add_argument
    add('--preset',choices=PRESETS); add('--seed',type=int); add('--material-pool',choices=('approved','all'),default='approved'); add('--out',default='out'); add('--name')
    for f in ('body','head','jaw','antenna','scythe','eyes','material','pattern','blade','hilt','anim'): add('--'+f)
    add('--overlay',action='append',default=[]); add('--accessory',action='append',default=[]); add('--remove',action='append',default=[]); add('--no-pools',action='store_true')
    add('--inherit-accessory-materials',action='store_true',help='Preview biological accessories with the dominant hide, overlay and pattern'); add('--accessory-material',help='Explicit independent accessory material override')
    add('--frame',type=int,default=0); add('--all-frames',action='store_true'); add('--layers',action='store_true'); q=a.parse_args()
    s=PRESETS[q.preset] if q.preset else roll(q.seed,q.material_pool=='approved') if q.seed is not None else G.Spec()
    ch={k:getattr(q,k) for k in ('body','head','jaw','antenna','scythe','eyes','material','pattern','blade','hilt','anim') if getattr(q,k)}
    if q.inherit_accessory_materials: ch['inherit_accessory_materials']=True
    if q.accessory_material: ch['accessory_material']=q.accessory_material
    if q.overlay: ch['overlays']=tuple(q.overlay)
    if q.accessory: ch['accessories']=tuple(q.accessory)
    if q.remove: ch['remove']=tuple(q.remove)
    if q.no_pools: ch['pools']=False
    s=dataclasses.replace(s,frame=q.frame,**ch); os.makedirs(q.out,exist_ok=True); n=q.name or q.preset or ('seed%s'%q.seed if q.seed is not None else s.material); bufs={}
    for fr in (range(6) if q.all_frames else (q.frame,)):
        for lab,yaw in G.FACINGS.items():
            f=G.render(dataclasses.replace(s,frame=fr,yaw=yaw),keep_layers=q.layers); tag=f'{s.anim}{fr}_{lab}'; Image.fromarray(G.rgba(f)).save(os.path.join(q.out,f'{n}_{tag}.png'))
            bufs.update({tag+'_rgb':f.rgb,tag+'_alpha':f.alpha.astype(np.float32),tag+'_depth':f.depth.astype(np.float32),tag+'_owner':f.owner.astype(np.int8)})
            if q.layers:
                for L,parts in f.layers.items():
                    y,x,c,d=[np.concatenate([p[i] for p in parts]) for i in range(4)]; bufs[f'{tag}_layer_{L}']=np.rec.fromarrays([y.astype('i2'),x.astype('i2'),c[:,0],c[:,1],c[:,2],d.astype('f4')],names='y,x,r,g,b,depth')
    np.savez_compressed(os.path.join(q.out,n+'.npz'),names=np.array(f.names),**bufs); json.dump(dataclasses.asdict(s),open(os.path.join(q.out,n+'.json'),'w'),indent=1); print('wrote',n,'to',q.out)
if __name__=='__main__': main()
