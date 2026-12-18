import numpy as np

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
