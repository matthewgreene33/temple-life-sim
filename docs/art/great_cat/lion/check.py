"""Check the stored captures, optionally against an independent regeneration."""
import argparse
import json
from pathlib import Path
from hashlib import sha256
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import label

BASE = Path(__file__).resolve().parent
CURRENT = BASE/'11_ear_rim'


def inspect(folder, rebuilt=None):
    pose = json.loads((folder/'pose.json').read_text())
    w,h = [pose['settings'][key] for key in ('w','h')]
    counts = {}
    for name, angles in pose['cameras'].items():
        with np.load(folder/(name+'.npz')) as raw:
            assert [raw['yaw'],raw['pitch']]==angles
            assert raw['hit'].shape==(h,w,9)
            mask = raw['hit'].sum(axis=2)>=5
            assert mask.any()
            y,x=np.nonzero(mask)
            assert min(x.min(),y.min(),w-1-x.max(),h-1-y.max())>=2
            assert np.isfinite(raw['pos']).all() and np.isfinite(raw['depth']).all()
            assert np.allclose(np.linalg.norm(raw['normal'],axis=1),1,atol=.001)
            counts[name]=int(mask.sum())
            for suffix in ('.png','_i.png','_n.png'):
                p=folder/(name+suffix)
                assert np.array_equal(np.array(Image.open(p))[:,:,3]>0,mask)
                if rebuilt:
                    assert p.read_bytes()==(rebuilt/p.name).read_bytes(),p
            if rebuilt:
                with np.load(rebuilt/(name+'.npz')) as other:
                    for k in raw.files:
                        assert np.array_equal(raw[k],other[k]),(name,k)
    l,r=[np.asarray(Image.open(folder/(v+'.png'))) for v in ('left','right')]
    assert not np.array_equal(l,r[:,::-1])
    return counts


def footprints():
    sys.path.insert(0,str(CURRENT))
    from lion import make
    from capture import STEP
    field=make(STEP)
    # Cross-section one quarter-unit above the common sole plane.
    x,y,z=field.axes
    assert not (field.d[:,y<0,:] < 0).any()
    regions,count=label(field.d[:,np.searchsorted(y,STEP),:]<0)
    assert count==4,count
    result=[]
    for i in range(1,count+1):
        u,v=np.nonzero(regions==i)
        assert len(u)*STEP**2>30
        result.append([float(x[u].mean()),float(z[v].mean()),len(u)*STEP**2])
    assert len({(np.sign(a),np.sign(b)) for a,b,area in result})==4
    return result


def digest(p):
    return sha256(p.read_bytes()).hexdigest()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--rebuilt',type=Path)
    p.add_argument('--write',action='store_true',help='Record a new archive manifest')
    args=p.parse_args()
    folders=sorted(BASE.glob('[01][0-9]_*'))
    results={f.name:inspect(f,args.rebuilt if f==CURRENT else None) for f in folders}
    assert all(digest(f/'sdf3d.py')==digest(CURRENT/'sdf3d.py') for f in folders)
    shared=BASE.parents[3]/'assets/tools/sdf3d.py'
    if shared.exists():
        assert digest(shared)==digest(CURRENT/'sdf3d.py')
    feet=footprints()
    manifest=BASE/'checks.json'
    files={p.relative_to(BASE).as_posix():digest(p) for p in sorted(BASE.rglob('*'))
           if p.is_file() and p!=manifest and '__pycache__' not in p.parts}
    if args.write:
        manifest.write_text(json.dumps(dict(status='Awaiting art direction',pixel_counts=results,
            sole_centres_and_area=feet,sha256=files),indent=2)+'\n',encoding='utf8')
    else:
        saved=json.loads(manifest.read_text())
        assert files==saved['sha256']
    print(sum(map(len,results.values())), 'independent captures, four contact patches',feet)
    if args.rebuilt:
        print('Study 11 matches in every buffer and every RGBA, index and normal PNG.')
