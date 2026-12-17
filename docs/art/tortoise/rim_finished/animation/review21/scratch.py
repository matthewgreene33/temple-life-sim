"""Append a planted foreleg ground-scratch to Review 21, retaining the exact five presets."""
from animate import *
SCRATCH=[(160,(-2,0,0),(4,6,0),-8,-12),(120,(-2,0,0),(4,9,6),-15,-13),(90,(-2,-.5,1),(2,2,8),-8,5),(140,(-2,-.5,0),(2,1,-5),-6,9),(100,(-2,0,0),(4,7,-4),-10,-12)]
def scratch_pose(phase):
    dur,body,foot,yaw,pitch=SCRATCH[phase];feet=ZERO.copy();feet['fl']=foot
    return dur,A.Pose(leg_reserve=W.RESERVE,body=body,body_roll=-4,body_pitch=1,neck=(0,-2,1),head_pitch=6,feet=feet,foot_yaw={'fl':yaw},foot_pitch={'fl':pitch})
def scratch_job(idx):
    rest=build(**PRESETS[idx]);T=rest['anatomy_spec'];d=ROOT/f'{idx+1:02}';old=json.loads((d/'meta.json').read_text())[:27];base=old[9]['box'];x0,y0=max(0,base[0]-22),max(0,base[1]-20);x1,y1=min(SIZE[0],base[2]+22),min(SIZE[1],base[3]+22);new=[]
    for phase in range(len(SCRATCH)):
        dur,p=scratch_pose(phase);q,f=fit(T,p);m=posed(rest,q);path=d/f'scratch_{phase}.png'
        if not path.exists():
            im=Image.fromarray(P.render(m,-25,pivot=(PIVOT[0]-x0,PIVOT[1]-y0),size=(x1-x0,y1-y0))['rgba']);b=im.getbbox();assert b and b[0]>0 and b[1]>0 and b[2]<im.width and b[3]<im.height,(idx,phase,b,im.size);canvas=Image.new('RGBA',SIZE);canvas.paste(im,(x0,y0));canvas.save(path)
        canvas=Image.open(path);new.append(dict(action='Scratch',duration=dur,box=canvas.getbbox(),fit=f,jaw=0,feet=q.feet));print(idx+1,phase,round(f,2),flush=True)
    seq=[0,1,2,3,4,1,2,3,4];meta=old[:26]
    for i,phase in enumerate(seq,26):
        Image.open(d/f'scratch_{phase}.png').save(d/f'{i:02}.png');meta.append(new[phase])
    Image.open(d/'09.png').save(d/'35.png');meta.append(dict(old[9],action='Scratch',duration=160))
    Image.open(d/'08.png').save(d/'36.png');meta.append(dict(old[8],action='Recover',duration=170))
    (d/'scratch_meta.json').write_text(json.dumps(meta,indent=2));return meta
if __name__=='__main__':
    E.lib()
    with ProcessPoolExecutor(max_workers=5) as pool:records=list(pool.map(scratch_job,range(5)))
    assemble(records)
