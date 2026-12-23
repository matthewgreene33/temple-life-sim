import os
os.environ['FACE']='1'
exec(open('guardian_review.py',encoding='utf8').read().rsplit('with ProcessPoolExecutor',1)[0])
print(body,pattern,coat,paws)
for j,f in zip(jobs,json.load(open('guardian_set_manifest.json'))):
 s,h,R,line=assemble(j[0])
 print(h,R,len(s.pr),f['primitive_count'],len(s.sockets),[k for k,v in f['sockets'].items() if not np.allclose(s.sockets[k],v)][:10])

from collections import Counter
print(Counter(f['owners'])-Counter(s.owner),Counter(s.owner)-Counter(f['owners']))
for k,v in f['sockets'].items():
 if not np.allclose(s.sockets[k],v) and ('claw' not in k or k=='L_fore_claw_0'): print(k,v,s.sockets[k])
print(s.sockets['tail_tip'],s.sockets['L_forepaw'])
