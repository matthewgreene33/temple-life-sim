import os,sys
os.environ['FACE']='1'
exec(open('guardian_review.py',encoding='utf8').read().rsplit('with ProcessPoolExecutor',1)[0])
T.PALETTES[8]=[[56,12,25],[103,14,31],[140,21,38],[180,29,48],[208,42,56],[237,63,69]]
T.PALETTES[9]=[[123,16,37],[171,24,43],[210,36,48],[245,61,58],[255,101,74],[255,170,112]]
def paint(P,n,own,s,h,R,line,code):
 idx,f=mat(P,n,own,s,h,R,line,code)
 for tag,slot in [('curl',9),('gold',offset+1),('liner',2),('foo_brow',offset),('foo_brow_ridge',offset+1),('foo_whisker',offset),('foo_whisker_ridge',offset+1),('foo_nose',2)]:
    idx[own==tag]=slot;f[own==tag]=0
 return idx,f
T.materials=paint
mode=sys.argv[1]
if mode=='base':T.make_model=base
if mode=='codex':
 from fit import decorate
 def fit(code):
    s,h,R,line=base(code)
    decorate(s,h,R,line)
    return s,h,R,line
 T.make_model=fit
for j in (jobs[int(sys.argv[2])::3] if len(sys.argv)>2 else jobs):
 T.render((*j[:3],mode+'_'+j[3][9:]))


