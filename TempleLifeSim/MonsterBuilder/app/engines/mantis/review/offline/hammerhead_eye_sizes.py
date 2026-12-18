src=open('rd.py').read();exec(src[:src.index("c0=A.HEAD")])
sys.path.insert(0,'/home/claude/work/out/mantis_restored/review');from sheets import sheet
H_=A.HEAD['hammerhead'];B=H_['eye_board'];out={}
for nm,lo,hi in(('full',3.6,3.9),('large',4.1,4.45),('xl',4.6,5.0)):
    res=[];R=np.linspace(lo,hi,4)
    for rx,ry,rz in itertools.product(R,R,R):
        if max(rx,ry,rz)-min(rx,ry,rz)>.31:continue
        for dx in(-.2,0,.2,.4,.6):
            for dy in(-.3,-.15,0,.15,.3):
                for dz in(-.3,0,.3):
                    c=[B['c'][0]+dx,B['c'][1]+dy,B['c'][2]+dz];F=flat(c,(rx,ry,rz));bad=np.maximum(0,F-.5)*10+np.maximum(0,.28-F)*6;res.append((float((bad**2).sum())+.2*(abs(dx)+abs(dy)+abs(dz)),float(F.max()),[round(q,2) for q in c],[round(float(q),2) for q in(rx,ry,rz)]))
    res.sort(key=lambda q:q[0]);out[nm]=res[0];print(nm,res[0],flush=True)
json.dump(out,open('/tmp/rs.json','w'))
cur=H_['eye'];rows=[]
V=[('Original board size, flat edges',B),('Last version (shrunk)',cur),('Full size, rounded',dict(c=out['full'][2],r=out['full'][3])),('Larger',dict(c=out['large'][2],r=out['large'][3])),('Extra large',dict(c=out['xl'][2],r=out['xl'][3]))]
for n,e in V:
    H_['eye']=e;r=[]
    for st in('gold','spiral'):
        for y in(0,90,-90):r.append(render(Spec(material='chitin',head='hammerhead',eyes=st,yaw=y)).rgb)
    rows.append((n,'',r))
H_['eye']=cur
sheet('/tmp/sizes.png','HAMMERHEAD EYE SIZES','Same creature and scale. 3x nearest',rows,['Front','Right','Left','Swirl front','Swirl right','Swirl left'],3,1)
