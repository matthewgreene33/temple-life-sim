from reg import *
V='/home/claude/pkg/checkpoint/mantis_work/review/'
row(*D4[-1]);row('mantis_bone_skeletal.png',3,1,dict(material='living_bone_study'),'again')
z=np.load(V+'skeleton_six_native.npz')['bone'];w=np.load(V+'bone_refinement_native.npz')['bone']
for i,b in enumerate('classic broad tapered bruiser leaf arched'.split()):
    t=w[{'broad':0,'tapered':1,'leaf':2}[b]] if b in('broad','tapered','leaf') else z[i]
    print(b,'bone',[int((render(replace(S0,body=b,material='living_bone',yaw=y)).rgb!=t[j]).any(-1).sum()) for j,y in enumerate(Y4)])
z=np.load(V+'bone_darkness_native.npz')['bone'];print('bone+darkness',[int((np.abs(render(replace(S0,body='broad',material='living_bone',overlays=('darkness',),yaw=y)).rgb.astype(int)-z[0][j]).max(-1)>1).sum()) for j,y in enumerate(Y4)])
