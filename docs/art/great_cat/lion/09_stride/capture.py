"""Orthographic capture from a single continuous SDF, including a true lateral."""
from pathlib import Path
import sys, json, time
import numpy as np
from PIL import Image
from lion import make
from sdf3d import Camera, march, normals, normal_to_rgb, LIGHT

VIEWS = {"profile":(-90,0), "left":(-90,24), "right":(90,24),
         "quarter":(-51,24), "low_quarter":(-48,11), "head_on":(0,7), "walk":(-84,9), "front":(0,24), "rear":(180,24)}
CAM = dict(w=160,h=128,pivot=(80,99),scale=1.,ss=3)
STEP=.25


def capture(field, yaw, pitch):
    cam = Camera(**CAM,yaw=yaw,pitch=pitch)
    o,v = cam.rays()
    hit,t = march([field],o,v,steps=155,tmax=493)
    hp = o[hit]+v[hit]*t[hit,None]
    n = normals([field],hp,eps=.34)
    nc = cam.to_cam(n)
    # Several short probes for contact shadows where volumes actually meet.
    ao = sum(np.clip(1-field.sample(hp+n*radius)/radius,0,1)*weight
             for radius,weight in [(1.3,.34),(3,.36),(6,.3)])
    # Screen-left skylight is consistent with the original beast sprites.
    light = LIGHT@cam.cam_basis
    shade = np.ones(len(hp))
    for distance in (1.6,3.,5.,8.,12.,17.,23.):
        q = hp + .6*n + distance*light
        shade = np.minimum(shade, np.clip(2*field.sample(q)/distance,0,1))
    ids = field.sample(hp,ids=True)
    shape = cam.h,cam.w,cam.ss**2
    return dict(hit=hit.reshape(shape),pos=hp.astype('f'),normal=n.astype('f'),
                nc=nc.astype('f'),depth=t[hit].astype('f'),id=ids,
                ao=ao.astype('f'),lit=shade.astype('f'),labels=np.array(field.labels),
                yaw=yaw,pitch=pitch)


def main(out):
    start=time.monotonic()
    out.mkdir(exist_ok=False,parents=True)
    (out/'pose.json').write_text(json.dumps(dict(cameras=VIEWS,settings=CAM,grid=STEP),indent=2))
    field=make(STEP)
    print("Field",round(time.monotonic()-start,2),flush=True)
    for name,angle in VIEWS.items():
        data = capture(field,*angle)
        np.savez_compressed(out/(name+'.npz'),**data)
        print(name,len(data["pos"]),round(time.monotonic()-start,2),flush=True)


if __name__ == '__main__':
    main(Path(sys.argv[1]))
