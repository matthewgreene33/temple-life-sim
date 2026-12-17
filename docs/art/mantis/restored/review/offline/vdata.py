import numpy as np,json
fw=np.array([0,-.42,1.]);fw/=np.linalg.norm(fw);f=lambda x,y,z:[round(float(a),4) for a in (fw*z+np.array([x,y,0]))]
sk=[dict(c=[0,0,-.6],r=[7.8,3.6,6.4]),dict(c=f(0,-.4,5.2),r=[4.4,2.5,4.6],blend=1.6)]
for c,r in(([4.9,-.6,-1.4],[3.2,2.8,3.8]),([3.9,2.1,2.2],[2.4,1.1,2.6])):
    for s in(1,-1):sk.append(dict(c=[s*c[0],*c[1:]],r=r,blend=1.6))
j=f(0,-.4,5.2);json.dump(dict(residual=None,skull=sk,eye=dict(c=[5.75,1.7,3.2],r=[1.95]*3),antenna_root=[3,3,1],jaw_classic=None,jaw_mount=[0,0,0],jaw_plate=dict(c=[0,round(j[1]-2.875,4),round(j[2]-.6,4)],r=[4.4*.92,1.5,4.6*1.05])),open('viper.json','w'))
