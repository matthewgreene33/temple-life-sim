"""Random Mantis grooming preview. Reuses pose functions only, not sprite pixels."""
import os, sys, secrets, json, hashlib
from pathlib import Path
from dataclasses import replace, asdict
from concurrent.futures import ProcessPoolExecutor
os.environ['OPENBLAS_NUM_THREADS']='1'
os.environ['OMP_NUM_THREADS']='1'
ROOT=Path('/mnt/data/mantis_accessory_dev/mantis_restored')
sys.path.insert(0,str(ROOT)); sys.path.insert(0,'/mnt/data')
from generate import roll
import mantis_grooming_preview as groom
import numpy as np
from PIL import Image
from threadpoolctl import threadpool_limits
from mantis import generator as G
SEED=secrets.randbits(32)
SPEC=replace(roll(SEED),yaw=-25,anim=groom.ANIM,inherit_accessory_materials=True)
def render(i):
    with threadpool_limits(limits=1):
        fr=G.render(replace(SPEC,frame=6*i/16))
        return i,fr.rgb,fr.alpha
if __name__=='__main__':
    out=Path('/mnt/data/new_mantis_groom_4fps');out.mkdir(exist_ok=True)
    print(SEED,asdict(SPEC),flush=True)
    (out/'roll.json').write_text(json.dumps({'seed':SEED,'spec':asdict(SPEC),'fps':4,'frames':16,'pose_source':'mantis_grooming_preview.py'},indent=2))
    with ProcessPoolExecutor(max_workers=6) as pool:
        results=[]
        for i,rgb,alpha in pool.map(render,range(16)):
            results.append((rgb,alpha)); Image.fromarray(rgb).save(out/f'{i:02d}.png');print('rendered',i,flush=True)
    union=np.any([np.any(a!=G.BG,axis=-1) for a,b in results],axis=0)
    y,x=np.where(union);box=(max(0,x.min()-6),max(0,y.min()-6),min(G.W,x.max()+7),min(G.H,y.max()+7))
    frames=[]
    for rgb,alpha in results:
        im=Image.fromarray(rgb).crop(box);frames.append(im.resize((im.width*3,im.height*3),Image.Resampling.NEAREST))
    dest=Path('/mnt/data/new_mantis_groom_4fps.gif');frames[0].save(dest,save_all=True,append_images=frames[1:],duration=250,loop=0,disposal=2,optimize=False)
    frames[0].save('/mnt/data/new_mantis_groom_4fps_preview.png')
    with Image.open(dest) as g: print('GIF',g.n_frames,g.size,flush=True)
    print('unique raw frames',len({hashlib.sha256(rgb.tobytes()).hexdigest() for rgb,_ in results}),flush=True)
