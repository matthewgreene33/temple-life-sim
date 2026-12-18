"""Audit archived buffers and provenance without editing them."""
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT/'experiments/004_compact_neck'))
from sdf3d import Camera

records=[]
for exp in sorted((ROOT/'experiments').iterdir()):
    manifest=json.loads((exp/'renders/manifest.json').read_text())
    for f,sha in manifest['source_sha256'].items():
        assert hashlib.sha256((exp/f).read_bytes()).hexdigest()==sha,(exp.name,f)
    for render in manifest['renders']:
        key,view=render['candidate'],render['view']
        base=exp/'renders'/key
        im=np.asarray(Image.open(base/(view+'.png')))
        buf=np.load(base/(view+'_geometry.npz'))
        idx,n,depth=buf['index'],buf['normal'],buf['depth']
        mask=idx>0
        assert np.array_equal(mask,im[:,:,3]>0)
        assert np.isfinite(n).all() and np.isfinite(depth[mask]).all()
        assert np.allclose(np.linalg.norm(n[mask],axis=-1),1,atol=1e-5)
        y,x=np.nonzero(mask)
        margin=int(min(x.min(),y.min(),127-x.max(),127-y.max()))
        assert margin>=2
        scale=1 if exp.name.startswith('001') else 1.15
        cam=Camera(128,128,(64,91),yaw=render['yaw'],pitch=(18 if exp.name.startswith('004') else 24),scale=scale,ss=1)
        org,direction=cam.rays()
        hp=org[mask.ravel()]+direction[mask.ravel()]*depth[mask,None]
        low=float(hp[:,1].min())
        # Surface reconstructed at pixel centres; one-pixel + union tolerance.
        assert -1.5 < low < 2.0,(exp.name,key,view,low)
        records.append(dict(experiment=exp.name,candidate=key,view=view,margin=margin,min_world_y=round(low,4),pixels=int(mask.sum())))
    for key in manifest['candidates']:
        a=np.asarray(Image.open(exp/'renders'/key/'left.png'))
        b=np.asarray(Image.open(exp/'renders'/key/'right.png'))
        assert not np.array_equal(a[:,::-1],b), 'Opposite views unexpectedly mirror-identical'

engine=(ROOT.parents[2]/'assets/tools/sdf3d.py').read_bytes()
for exp in (ROOT/'experiments').iterdir():
    assert (exp/'sdf3d.py').read_bytes()==engine
result={'status':'passed','render_count':len(records),'checks':['nonempty unclipped images','finite depth and unit normals','RGBA/geometry coverage agreement','source SHA-256 matches','ground contact within pixel sampling tolerance','left/right not mirror-identical','unmodified shared Mantis SDF engine'],'records':records}
(ROOT/'review/validation.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k:v for k,v in result.items() if k!='records'},indent=2))
