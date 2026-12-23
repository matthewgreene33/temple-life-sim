import numpy as np
from math import sin,cos,pi
def guardian(s,parts=('mane','brows','whiskers','bell','brush','nose')):
 def spiral(c,u,v,r,phase=0,mat='curl'):
    pts=[]
    for t in np.linspace(0,1,22):
        a=phase+t*7.6
        p=np.array(c)+r*(1-.91*t)*(np.array(u)*cos(a)+np.array(v)*sin(a))
        pts.append([*p,r*(.24-.075*t)])
    s.cable(mat,pts,.17)
 def pair(mat,path,k=.22):
    s.cable(mat,[(i*x,y,z,r) for x,y,z,r in path],k)
 if 'mane' in parts:
    s.oval('mane',(0,39,32),(16.2,16,11),1.2)
    for j in range(12):
        a=j*pi/6
        x,y=sin(a),cos(a)
        s.oval('mane',(15*x,39+15*y,34-2*y),(5.7,5.5,7),.58)
        spiral((15*x,39+15*y,40),(y,-x,0),(x,y,0),4.45,pi)
        spiral((19.9*x,39+19.9*y,33-2*y),(0,0,1),(y,-x,0),4.5)
        s.oval('mane',(12*x,39+12*y,25-3*y),(5,5,5.6),.72)
        spiral((12*x,39+12*y,20.3-3*y),(y,-x,0),(x,y,0),3.85)
    s.oval('gold',(0,52,45),(2.45,3.55,1.6),.15)
    s.oval('curl',(0,52,46.2),(1.58,2.48,1),.1)
 for i in (-1,1):
    if 'mane' in parts:
        for x,y,z,r in [(13,45.8,43,4.45),(14,37.3,43,5),(10,30,42,4.7),(5,55.3,40,4.7)]:
            s.oval('mane',(i*x,y,z),(r+1,r+1,r),.55)
            spiral((i*(x+1.8),y,z+r-.8),(.88*i,0,-.47),(0,1,0),r,-1.9)
    if 'brows' in parts:
        pair('gold',[(1.8,45,52,1),(4,46.7,51.4,1.52),(8,48,49.4,1.47),(12,50,47,.48)])
        spiral((9*i,48.9,50.8),(.92*i,0,-.39),(0,1,0),3.7,pi,'gold')
    if 'nose' in parts:
        s.oval('liner',(i*2.45,39,58.1),(2,1.65,1.66),.2)
        pair('gold',[(.2,40.1,58.4,.55),(2.8,41,58,.77),(4.3,39,57.8,.42)])
    if 'whiskers' in parts:
        pair('gold',[(2,36,58,.52),(5,35.6,57,1),(10,36,55,1.23),(14,37,53,.99),(17,40,51,.8),(16,42,51,.72),(14,42,52,.54),(14,40,52,.55)])
        pair('gold',[(5,34,56,.66),(10,33,54,.85),(15,34,52,.18)])
    if 'bell' in parts:
        pair('gold',[(14,37,32,1),(13,29,38,1.45),(8,24,41,1.5),(0,22,43,1.3)])
 if 'bell' in parts:
    s.oval('gold',(0,19,43),(3.95,4.35,3.8),.2)
    s.oval('gold',(0,17,43),(4.68,1.33,4.33),.1)
    s.oval('liner',(0,17,47),(.71,1.3,.61),.1)
 if 'brush' in parts:
    s.oval('mane',(-9,17,-67),(3.5,5,5),.6)
    spiral((-12,17,-67),(0,0,-1),(0,1,0),4)
    s.cable('curl',[(-9,16,-68,2.4),(-9,21,-70,2),(-9,24,-69,1.31),(-9,27,-65,.18)])
 return s


