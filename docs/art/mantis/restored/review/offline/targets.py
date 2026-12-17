"""Offline: cut native-resolution target sprites from archived boards and register them to the 240x192 canvas."""
import sys;sys.path.insert(0,'/home/claude/work/src')
import numpy as np,cv2,pickle
from beast_mantis import *
R='/home/claude/pkg/checkpoint/mantis_work/reference_boards/'
BG=np.array((48,57,61))
def load(f):return cv2.imread(R+f)[:,:,::-1]
def native(im,x0,y0,x1,y1,k):
    """best phase so that k*k blocks are constant"""
    best=None
    for py in range(k):
        for px in range(k):
            c=im[y0+py:y1,x0+px:x1];h,w=c.shape[0]//k,c.shape[1]//k;c=c[:h*k,:w*k].reshape(h,k,w,k,3).transpose(0,2,1,3,4).reshape(h,w,k*k,3)
            bad=(c!=c[:,:,:1]).any((2,3)).sum()
            if best is None or bad<best[0]:best=(bad,px,py,c[:,:,0])
    return best
_c={}
def neutral(yaw):
    if yaw not in _c:
        p=model(anatomy=True);_c[yaw]={k:render_part(k,v,yaw) for k,v in p.items()}
    return _c[yaw]
def place(tile,refmask):
    """integer offset of tile on canvas maximizing agreement of foreground"""
    t=(tile!=BG).any(-1).astype(np.float32)
    H0,W0=192,240;pad=max(tile.shape)
    P=np.pad(refmask.astype(np.float32),pad)
    r=cv2.matchTemplate(P,t,cv2.TM_CCORR)
    _,v,_,loc=cv2.minMaxLoc(r);return loc[0]-pad,loc[1]-pad,v/max(refmask.sum(),1)
def put(tile,ox,oy):
    out=np.full((192,240,3),BG,np.uint8);valid=np.zeros((192,240),bool)
    h,w=tile.shape[:2]
    y0,x0=max(0,oy),max(0,ox);y1,x1=min(192,oy+h),min(240,ox+w)
    out[y0:y1,x0:x1]=tile[y0-oy:y1-oy,x0-ox:x1-ox];valid[y0:y1,x0:x1]=True
    return out,valid
def get(im,box,k,yaw,layers):
    bad,px,py,t=native(im,*box,k);m=np.zeros((192,240),bool)
    for l in layers:m|=neutral(yaw)[l][0]>0
    ox,oy,s=place(t,m);o,v=put(t,ox,oy);return o,v,(bad,ox,oy,round(float(s),4))
