from sw_d import *
x,y,z=U.T;xo=x*sg;t=np.radians(28.);u=xo*np.cos(t)-z*np.sin(t);f=xo*np.sin(t)+z*np.cos(t);r=np.hypot(u,y);a=np.arctan2(y,u*sg);S=(I==6)&(x<.2)&(y>.35)
def pred(k,o,T1,T2,f0,order=0):
    v=np.cos(2*a+k*r+o);p=np.where(v>T2,'bf8a57','fae1a2')
    p=np.where(S,'fff3cc',p);p=np.where(v>T1,'50304d',p);return np.where(f<f0,np.where(S&(order==1),'fff3cc','e2b37c'),p)
g=use;R=[]
for k in np.arange(8.5,9.6,.1):
  for o in np.arange(-.4,.41,.1):
    for T1 in(.25,.3,.35,.4,.45):
      for T2 in(-.5,-.45,-.4,-.35):
        for f0 in(0,.02):
          for q in(0,1):w=(pred(k,o,T1,T2,f0,q)!=col)&g;R.append((int(w.sum()),int(w[src=='board'].sum()),round(k,2),round(o,2),T1,T2,f0,q))
R.sort();print(g.sum());print(*R[:12],sep='\n')
p=pred(8.9,0,.35,-.5,0);v=np.cos(2*a+8.9*r)
for i in np.nonzero((p!=col)&g)[0]:print(src[i],yaw[i],'I',I[i],'v %.2f f %.2f r %.2f x %.2f y %.2f'%(v[i],f[i],r[i],x[i],y[i]),'orig',col[i],'pred',p[i])
