"""Regenerate the scythe color-only refinement from archived reference boards.
Run after the volume and surface-shade builders. Requires scikit-learn.
Run with OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 for deterministic fitting.
The reference images are only used offline. Runtime reads fitted coefficients.
"""
from mantis_scythe_color import *
from concurrent.futures import ProcessPoolExecutor
from sklearn.cluster import KMeans
from build_mantis_scythe_volumes import references
from threadpoolctl import threadpool_limits
O=Path(__file__).resolve().parent/'scythe_color_review';O.mkdir(exist_ok=True)
Y=(0,90,-90,180)
def fit(style):
 with threadpool_limits(limits=1):
  refs=np.asarray(references(style));frames=np.array([clean_base(style,y)[0] for y in Y]);ss=[samples(style,y,rgb) for y,rgb in zip(Y,frames)];rule={};data={}
  for rgb,s,ref in zip(frames,ss,refs):
   for k,y,x,X,old in s:
    pal=np.asarray(C.PALETTES[k]);eq=(ref[y,x,None,:]==pal[None,:,:]).all(-1);t=eq.argmax(-1);m=eq.any(-1)&(t>1)
    if m.any():data.setdefault(k,[]).append((X[m],old[m],t[m]))
  for k,ls in data.items():
   X,old,t=(np.concatenate([a[j] for a in ls]) for j in range(3));best=((old==t).sum(),None)
   if len(t)<25:continue
   Z=X[:,1:7]*np.array([5.,5.,5.,2.,2.,2.])
   for nc in (12,24,40,64):
    centers=KMeans(n_clusters=min(nc,len(X)),random_state=11,n_init=2).fit(Z).cluster_centers_
    for scale in (.65,1.,1.5):
     B=basis(X,centers,scale)
     for alpha in (.03,.15,.5):
      reg=np.eye(B.shape[1])*alpha;reg[0,0]=0;coef=np.linalg.solve(B.T@B+reg,B.T@t);p=B@coef
      for mix in (.5,.7,.85,1.):
       score=(np.clip(np.rint(old*(1-mix)+p*mix),2,6)==t).sum()
       if score>best[0]:best=(score,{'coef':coef.round(7).tolist(),'mix':mix,'centers':centers.round(5).tolist(),'scale':scale})
   if best[1]:rule[k]=best[1]
  new=[];stats=[];pal=np.concatenate([np.array(v)[1:] for v in C.PALETTES.values()]);
  for i,(rgb,s) in enumerate(zip(frames,ss)):
   a=apply(rgb,s,rule);new.append(a)
   if i<len(refs):
    ref=refs[i];u=(ref[:,:,None,:]==pal[None,None,:,:]).all(-1).any(-1)|(rgb[:,:,None,:]==pal[None,None,:,:]).all(-1).any(-1);stats.append([int((u&(rgb==ref).all(-1)).sum()),int((u&(a==ref).all(-1)).sum()),int(u.sum())])
   for p in C.PALETTES.values():assert np.array_equal((rgb==p[1]).all(-1),(a==p[1]).all(-1))
   assert np.array_equal((rgb==C.BG).all(-1),(a==C.BG).all(-1))
  np.savez_compressed(O/f'{style}.npz',refs=refs,prev=frames,finals=np.array(new),stats=stats)
  print(style,np.array(stats).sum(0),flush=True);return style,rule
if __name__=='__main__':
 with ProcessPoolExecutor(max_workers=6) as pool:rs=dict(pool.map(fit,F.SCYTHES))
 RULE_PATH.write_text(json.dumps(rs,separators=(',',':')))
