"""Canonical Ruby: approved original Mantis gemstone shader.
Base tone slots 1..5 are geometry-provided; palette slots 0..6.
Mantis adds one to these indices for its separate transparency slot.
"""
import numpy as np
HEX="330e20 66142f 9e1d43 cc2b50 ef526e ff92a2 ffe3df"
PALETTE=np.array([list(bytes.fromhex(v)) for v in HEX.split()],np.uint8)

# The exact Mantis gemstone indexed shader (with palette slot zero omitted).
# Cell noise and polished reflection field are transcribed without alteration.
_A=np.array([12.9898,78.233,37.719])
def _h(c):
    x=np.sin(c@_A)*43758.5453
    return x-np.floor(x)

def cells(X,size):
    g=np.floor(X/size);f1=np.full(len(X),1e9);f2=f1.copy();cid=np.zeros((len(X),3))
    for i in (-1,0,1):
        for j in (-1,0,1):
            for k in (-1,0,1):
                c=g+np.array([i,j,k],float);d=np.linalg.norm(X-(c+np.stack([_h(c),_h(c+17.3),_h(c+41.7)],1))*size,axis=1);m=d<f1
                f2=np.where(m,f1,np.minimum(f2,d));cid=np.where(m[:,None],c,cid);f1=np.where(m,d,f1)
    return f1,f2,_h(cid+3.1)

def reflection(X):
    x,y,z=X.T
    return np.sin(.19*x+.24*y+.19*z+.35*np.sin(.15*y-.13*z))

def indexed_slots(local,I):
    """Original Mantis convention: base slots 2..6, returned slots 2..7."""
    I=np.asarray(I,dtype=int)
    if not len(I):return I.copy()
    w=reflection(local);v=cells(local,8.5)[2]
    s=np.clip(I+(v>.68).astype(int)-(v<.235)-((I<5)&(w<-.65)),2,7)
    s=np.where((I==5)&(v>.865)&(w>.35),7,s)
    return s

def tone_slots(local,light,base):
    """Common convention: base tones 1..5, returned palette slots 1..6.
    Light is already represented by base; accepted to keep the surface contract.
    """
    return indexed_slots(local,np.asarray(base,dtype=int)+1)-1

