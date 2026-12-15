"""Four focused eye-pattern refinements. Existing geometry and other styles unchanged.
Reference pixel fitting is offline; model-space surface rules are evaluated at render time.
Candidate: Bloodshot, Spiral, Star Pupil, Ringed. The other 20 styles delegate to V1.
"""
import json,base64,zlib
import numpy as np
from beast_mantis import render_part,W,H,PIVOT,SCALE
from sdf3d import Camera,LIGHT,layer_sdf
import mantis_eye_fit as V1
REFINEMENTS=json.loads(zlib.decompress(base64.b64decode("eNplV1tuHDkMvIu/FUN8SCRzFSNYeGFjN0AQG4nzFeTuW6RaPW0vMEFm1C0+i8Xy77sfX7//8/x09/n33evjt+e3t+e7zw8PNJtEE/vSHlSbU7OJr6TcmKxROH6x4JtHC8ofYzRW/Ovy5Uu7+/7y9PwzDXG0fj+7MJs0apIXJ45GHy5sDQZHWcZZRLiYNYGlPIv2qd93DdNJTRulH3jHi3PQQFyjUT9fVPZBFm22wFm+NlkNLqyl0wry+j+Vx84zolHmlYcjDy1mhkaII80zpXlTD8cRIqWMOCNkbnQvZGqC09nItgP8vCcRCyXUCAU7bmzvUc7VQuAZH/kYneMFUZchszE+aYBnRTcm0mpZO7/eqiLgUXeXJr0JHU8Et1gURcQ5N5Edfc8g51RB35CA7LSqGe46eAAGc8Hg9FOR0eShkRjRLFHf0XEfgmY3pK18PAAg/rS7n69ffzx++wAz7029WZUtUCnx5uWMs5jZlwp0dBQJzZ58Ii17o/9HGpGY4hu1ereQZqNTIW3loVkn59mJEmoL13mGrmfDgLRxRF755qPB3YbQASU+r2jvFigSHOoqQdp2CXE0HfXNWmfBaA7nQApIki/Wq+9WnevAEdICBHmHjnh0zkz8gGemiAZPnkBeTt9hpvxS7+wdFmLhdts/bw7ySQpbiY/VykSpMTJHSQGphYoMxoanHQQzr2aqnjN69sAXKvWoCKxWEXUGJgbFEt2R9ZDAGJ/o64fJzBEJKiYF6APULs9qQpidNVmjqWwkA7GMLiX0qhGcNQmaDoJR4ImOmGTHXeOLuQC1AJXob0ZdWbJMwX3AX+fOosYowBuRbxvweTzRc2yBEucGUI5YBcMNHmgxsDyojf12FQQwRldGG9KG7lFJ7x4yLR/g40dyRB0cA9uzDTusXIvlOhGyttnb3ON9GiQF8mw2NDNqjAv9MsGzuJEsfvAieMz69AZkme/J7THRVxzCgG2EJhFQNzO3hgu26QTuo9mOrO9cFWyK4jTQk23IVMlEzdBE0zXrawF0IGU2G8duOQz1/ZyBGqQAc77Pb0XtknVtaIOPGlLUptscACHYz/WCgTWUIYitz+b4xJkF0nK/DnsaouiGCW7RW+zCS8RgYAckFXwdiJ2hM2EntRrxftgXdkXzG7KkPk7uZGVDJTAPmNjDPohuUL6KT1wbWwFh3nWAYzrYo+utQG7pr4MLulzQcrYORU+Wpp4B7KZWEKo+Ihm3J0/FtQTF1n9/e3l5+vnvy9sHwsagYrhr7imHQxdOuSJLLzVDScCZnunJ18ng/T1fJ2YHYICW0FrkXot2DokknnaZ4LWqFRXWWu+bzyxFyFisXMhgUrzIUAFnvpfkrvuAjhW1GMoJnGolBGTt3zTWo/ehpxLI4RmeDm46oOim4gZVCcYidcANYZul3y13MIbcdzBSYKiynldI1YSCz9Q1Sbn4bEkQCByfyd8HK+t2jYphmY1TE9BZNAxFTJzGItciXCgeFK4kgizbybSjdkfS9jWYejixzazbqRHk6hsFYgO7oA96zq4A4ikPHDT9YVr0VCSGDQPylUWx7xRPsrQtPfYpT3kahObmabmYopr8AX+4FSDlM7bclLlR+eTkda/EyNvjj79ef71+/ShIEEVeKJKKnEaSJRDQVEeBa3knEXC2WU58j5Rx7/VI1XqYg4BT+O7yEyQzTgHvEgc1jXNANcFzOwtBNrGBkVLBuAiaQBqjp+i9rsmTgAKTDgjE0hc1H9hikRq9H9J5E+LemiABGr2gXGJRspjiUBFJK+OQFyWA2OA+biJ30/5SQZicCbSmYEjjKaKnBygGyOtLumz8L3MBLSozZ+2Q+rWRLyr7CvEKa4LvCTufbWmXUiK1IeRUInxVI0vmhQeNm/DgvfkBaazLd4jmXWiBWB5Y/ihd/bkihzvRiWGap+jlE8mEfXHTvBvhImB/0HYifIdVf5aAKByer7ID0Pnz5z8oABC8")))
BG=V1.BG;OUT=V1.OUT
parts=V1.parts;base_render=V1.base_render

def extra(X,style):
    # All coordinates are normalized 3D eye-local surface positions. Camera
    # normals are used only for lighting, never screen position.
    x,y,z=X[:,:3].T
    q=X[:,:3];q=q/np.maximum(np.linalg.norm(q,axis=1,keepdims=True),1e-8);xn,yn,zn=q.T
    cols=[X,xn[:,None],yn[:,None],zn[:,None]]
    if style=='bloodshot':
        t=np.radians(50);u=x*np.cos(t)-z*np.sin(t)+.3;v=y;r=np.hypot(u,v);a=np.arctan2(v,u)
        cols += [r[:,None], (x*np.sin(t)+z*np.cos(t))[:,None],np.cos(a*5+r*3)[:,None],np.cos(a*7+r*3)[:,None]]
    elif style=='spiral':
        for angle,dy,dx,rate,phase in [(10,.3,0,-10,3.64),(30,.15,-.15,9,1.04),(0,-.15,.15,8,2.08),(40,.15,-.3,8,.52)]:
            t=np.radians(angle);u=x*np.cos(t)-z*np.sin(t)-dx;v=y-dy;r=np.hypot(u,v);a=np.arctan2(v,u)
            cols += [np.cos(a-r*rate+phase)[:,None],np.sin(a-r*rate+phase)[:,None],r[:,None]]
    elif style=='ringed':
        for angle,dy,dx in [(90,-.15,.3),(90,-.3,.3),(90,-.15,.15),(45,0,0),(25,0,0)]:
            t=np.radians(angle);u=x*np.cos(t)-z*np.sin(t)-dx;v=y-dy;cols += [np.hypot(u,v)[:,None],(x*np.sin(t)+z*np.cos(t))[:,None]]
    elif style=='star_pupil':
        for angle,dy,dx,phase in [(10,.3,.15,.63),(10,.3,.3,0),(20,.3,.15,.42),(45,0,0,0)]:
            t=np.radians(angle);u=x*np.cos(t)-z*np.sin(t)-dx;v=y-dy;r=np.hypot(u,v);a=np.arctan2(v,u)
            cols += [(r-.1*np.cos(5*(a+phase)))[:,None],np.cos(5*(a+phase))[:,None],r[:,None]]
    return np.column_stack(cols)

def eye_layer(prims,yaw,style):
    """Return indexed pixels, camera normals, depth and exact RGB palette."""
    if style not in REFINEMENTS:return V1.eye_layer(prims,yaw,style)
    rule=REFINEMENTS[style];idx,n,d=render_part('eyes',prims,yaw)
    cam=Camera(W,H,PIVOT,yaw=yaw,pitch=24,scale=SCALE,ss=1)
    yy,xx=np.where(idx>1); org=((xx+.5-PIVOT[0])/SCALE)[:,None]*cam.right+((PIVOT[1]-yy-.5)/SCALE)[:,None]*cam.up-cam.fwd*400
    hp=org+d[yy,xx,None]*cam.fwd
    _,ids=layer_sdf(prims,hp,want_ids=True)
    feats=np.zeros((len(yy),17));nc=n[yy,xx]
    for j,p in enumerate(prims):
        sel=ids==j;c,r=p.args;q=(hp[sel]-c)@p.xform/np.asarray(r);q[:,0]*=-1 if j==0 else 1;feats[sel,:3]=q
    feats[:,3:6]=nc;feats[:,6]=nc@LIGHT;feats[:,7]=np.maximum(0,nc[:,2])
    u=(feats[:,0]-feats[:,2])*.70710678;v=feats[:,1];r=np.sqrt(u*u+v*v);a=np.arctan2(v,u)
    feats[:,8]=u;feats[:,9]=r;feats[:,10]=a
    for k,rate in enumerate((3,5,7,9,11,13)):feats[:,11+k]=np.cos(a-r*rate)
    feats=extra(feats,style)
    nodes=rule['nodes'];result=np.zeros(len(yy),np.uint8)
    def walk(k,mask):
        node=nodes[k]
        if len(node)==1:result[mask]=node[0]+2;return
        f,t,a,b=node;sel=feats[:,f]<=t
        walk(a,mask&sel);walk(b,mask&~sel)
    walk(0,np.ones(len(yy),bool))
    idx[yy,xx]=result
    return idx,n,d,np.array([(0,0,0),OUT,*rule['palette']],np.uint8)


def render(style,yaw,base=None,head='classic',anim='idle',frame=0):
    if base is None:base=base_render(head,anim,frame,yaw)
    eyes,rgb,dep=base;rgb=rgb.copy();idx,n,d,pal=eye_layer(eyes,yaw,style);m=(idx>0)&(d<dep);rgb[m]=pal[idx[m]];return rgb,m

