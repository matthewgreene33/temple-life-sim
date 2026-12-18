import hashlib,os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); L=[]
for d,s,F in os.walk(R):
    s[:]=sorted(x for x in s if x!='__pycache__')
    for f in sorted(F):
        p=os.path.join(d,f); r=os.path.relpath(p,R)
        if r!='MANIFEST.sha256': L.append(hashlib.sha256(open(p,'rb').read()).hexdigest()+'  '+r)
open(os.path.join(R,'MANIFEST.sha256'),'w').write('\n'.join(sorted(L,key=lambda x:x[66:]))+'\n'); print(len(L))
