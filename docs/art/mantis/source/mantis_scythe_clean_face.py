"""Experimental independent blade-face cleanup. Uses the same fitted volumes.
This is a cleaner but less reference-exact shading candidate, not approved.
"""
import numpy as np
from scipy.spatial import cKDTree
from mantis_scythe_clean import model,shade,PALETTES,SKIN,GOLD,BG,material
from beast_mantis import model as neutral,render_part,W,H
import mantis_scythe_fit as F
import mantis_scythe_volume as V
import mantis_scythe_shade_v2 as S
def edge_mask(idx):
    c=idx>0;p=np.pad(c,1)
    return c&~(p[:-2,1:-1]&p[2:,1:-1]&p[1:-1,:-2]&p[1:-1,2:])
def render_face(style,yaw,anim='idle',frame=0):
    if style!='classic' and not S.RULES:raise RuntimeError('Generate fitted surface rules first.')
    p=model(anim,frame,style);prior=F.model(anim,frame,scythe=style);base=neutral(anim,frame,anatomy=True)
    rgb=np.full((H,W,3),BG,np.uint8);dep=np.full((H,W),np.inf);arm=np.zeros((H,W),bool)
    for k,ps in p.items():
        idx,n,d=render_part(k,ps,yaw);m=(idx>0)&(d<dep)
        if style!='classic' and k.startswith('arm_'):
            smooth,pal=shade(k,ps,prior[k],idx,n,d,yaw,style,blend=.68,sigma=3.0)
            fit,_=S.shade(k,idx,n,d,yaw,base,style,anim,frame)
            pix=smooth.copy();interior=(idx>0)&~edge_mask(idx)
            if k in ('arm_left','arm_right') and isinstance(ps[-1],V.Volume):
                fi,fn,fd=render_part(k,ps[:3],yaw);bi,bn,bd=render_part(k,ps[3:],yaw)
                fvis=(fi>0)&((fd<=bd)|(bi==0))&(idx>0);bvis=(bi>0)&((bd<fd)|(fi==0))&(idx>0)
                pix[fvis&(fi>1)]=fi[fvis&(fi>1)]
                both=(fi>0)&(bi>0);delta=np.zeros_like(fd);np.subtract(bd,fd,out=delta,where=both)
                seam=(fvis&edge_mask(fi)&both&(delta>2.0))|(bvis&edge_mask(bi)&both&(delta<-2.0));pix[seam]=1
                yy,xx,X=S.features(k,idx,n,d,yaw,base,anim,frame)
                pos=X[:,5:8];ns=X[:,8:11];tree=cKDTree(pos);colors=fit[yy,xx].astype(float);basepix=pix[yy,xx].copy();isblade=bvis[yy,xx]
                for j,near in enumerate(tree.query_ball_point(pos,2.0 if style=='cleaver' else 1.5)):
                    if not isblade[j] or basepix[j]<=1:continue
                    near=np.asarray(near);near=near[isblade[near]&(ns[near]@ns[j]>.45)&(colors[near]>1)]
                    if len(near)<2:continue
                    ds=np.linalg.norm(pos[near]-pos[j],axis=1);w=np.exp(-ds*ds/1.6);est=np.sum(colors[near]*w)/w.sum()
                    pix[yy[j],xx[j]]=np.clip(round(.66*est+.34*basepix[j]),2,6)
            else:
                pix=fit.copy();bad=interior&(pix==1);pix[bad]=smooth[bad]
        elif k.startswith('arm_'):pix,pal=idx,np.array(PALETTES[material(k)])
        else:pix,pal=idx,GOLD if k=='eyes' else SKIN
        rgb[m]=pal[np.minimum(pix[m],len(pal)-1)];dep[m]=d[m];arm[m]=k.startswith('arm_')
    return rgb,arm
