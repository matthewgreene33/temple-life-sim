from vermilion import guardian
import numpy as np
def decorate(s,h,R,line):
 class Rig:
    def at(self,p):
        x,y,z=p
        if z<0:return line[-1]+np.array(p)-[-9,17,-67]
        if self.chest:
            return np.array(s.sockets['chest'])+[x,(y-22)*.9,8+(z-43)*.86]
        return h+R@((np.array(p)-[0,40.7,44])*[.98,.92,.94])
    def oval(self,name,c,r,k):
        self.chest=c[1]<22 and c[2]>40
        s.ell(self.at(c),np.array(r)*.95,k,name,R if c[1]>24 else None)
    def cable(self,name,path,k=.25):
        self.chest=path[0][1]==37 and path[0][2]==32
        for a,b in zip(path,path[1:]):
            v=self.at(a[:3]);w=self.at(b[:3])
            if np.linalg.norm(v-w)>abs(a[3]-b[3]):s.cone(v,w,a[3],b[3],k,name)
            else:s.ell(v,[a[3]]*3,k,name)
 guardian(Rig())


