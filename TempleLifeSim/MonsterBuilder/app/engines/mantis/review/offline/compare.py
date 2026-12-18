"""Offline comparison against the archived boards. Needs the original archive; never used by the generator."""
from anat import *
import st
sys.path.insert(0,'/home/claude/work/out/mantis_restored/review');from sheets import sheet
from mantis.presets import PRESETS
import json,os
V='/home/claude/pkg/checkpoint/mantis_work/review/';F_='/home/claude/pkg/checkpoint/final_reviews/'
OUT=os.environ.get('CMP','/home/claude/work/out/mantis_restored/galleries/comparisons');os.makedirs(OUT,exist_ok=True)
REC=[];YN={0:'Front',90:'Right',-90:'Left',180:'Rear'};VI={0:0,90:1,-90:2,180:3}
def dif(t,im):
    d=(t!=im).any(-1);o=(t//3).astype(np.uint8);o[((t==BG).all(-1))&((im==BG).all(-1))]=BG;o[d]=(255,70,70);return o
def rec(board,cat,name,yaw,t,im,val=None,status='',prev=None):
    m=(t!=BG).any(-1);d=(t!=im).any(-1);s=m!=(im!=BG).any(-1);r=dict(board=board,category=cat,name=name,view=YN[yaw],original_pixels=int(m.sum()),different_pixels=int(d.sum()),silhouette_pixels=int(s.sum()),previous_rebuild_different=prev);REC.append(r);return r
def fmt(rs):return 'px differing: '+', '.join(f"{r['view'].lower()} {r['different_pixels']}/{r['original_pixels']}" for r in rs)
def prevs():
    P={}
    z=np.load(V+'head_fit/native.npz')
    for n in z.files:
        for i in range(4):P['head',n,Y4[i]]=z[n][i,-1]
    z=np.load(V+'eye_fit/native.npz')
    for n in z.files:
        for i in range(4):P['eye',n,Y4[i]]=z[n][i]
    for s in 'classic cleaver fork hook saw scimitar sickle sword thorn'.split():
        f=V+f'scythe_final/{s}_shade_v2.npz';f=f if os.path.exists(f) else V+f'scythe_final/{s}.npz';z=np.load(f)
        for i in range(4):P['scythe',s,Y4[i]]=z['finals'][i]
    for n,f in(('whip','whip'),('spiral_new','spiral_final')):
        z=np.load(F_+f'antennae/{f}.npz')
        for i in range(4):P['antenna',n,Y4[i]]=z['finals'][i]
    return P
def regprev(p,t):
    """earlier rebuilds used another canvas offset: register on whole pixels, then mask to the original crop"""
    if p is None:return None,None
    best=None
    for dy in range(-12,13):
        for dx in range(-6,7):
            q=np.roll(p,(dy,dx),(0,1));e=int(((q!=t).any(-1)).sum())
            if best is None or e<best[0]:best=(e,q)
    return best[1],best[0]
BO=dict(head='mantis_head_review(.png, _02)',eye='mantis_eye_style_review(.png, _02)',jaw='mantis_mandible_review(.png, _02)',antenna='mantis_antenna_review / mantis_spiral_revision',scythe='mantis_scythe_review / sword_arm_review / scimitar_refined')
def anatomy():
    P=prevs()
    for k in('head','eye','jaw','antenna','scythe'):
        it=keys(k);mx=2
        rows=[]
        for n,ys in it.items():
            ys=sorted(ys,key=Y4.index);r=[];rs=[]
            for y in ys:
                c=cell(k,n,y);f=c['f'];pv=None;pp=None
                if (k,n,y) in P:pp=P[k,n,y]
                q,e=regprev(pp,c['t']);
                if q is not None:
                    q=q.copy();q[:, :][(c['t']==BG).all(-1)&(c['im']==BG).all(-1)]=BG;e=int((q!=c['t']).any(-1).sum())
                rs.append(rec(BO[k],k,n,y,c['t'],c['im'],prev=e))
                if y in(0,90):r+=[c['t'],q,c['im'],dif(c['t'],c['im'])]
            lab=n.replace('_new','').replace('_',' ');rows.append((lab,fmt(rs),r))
        rows=[(a,b,[BG_ if x is None else x for x in r]) for a,b,r in rows] if 0 else rows
        sheet(OUT+f'/{k}s.png',{'head':'HEADS','eye':'EYES','jaw':'MANDIBLES','antenna':'ANTENNAE','scythe':'SCYTHES AND SWORD ARMS'}[k],'Original board / previous rebuild / restored / difference in red. Blank previous = none was saved at native size. 3x nearest',rows,['Original front','Previous','Restored','Difference','Original right','Previous','Restored','Difference'],3,1 if k=='scythe' else 2)
        print(k,flush=True)
def presets():
    TP=pickle.load(open('t_preset.pkl','rb'));KY=dict(ruby_duelist='duelist',sapphire_regent='regent',sapphire_regent_ruby='regent2',viper_chimera='viper');z=np.load('/home/claude/pkg/latest/H/native.npz')['rgb'];rows=[]
    from mantis.presets import BOARD
    for n,s in PRESETS.items():
        O=[];I=[];D=[];rs=[]
        for i,y in enumerate(Y4):
            t=TP[KY[n],y];im=render(replace(s,yaw=y)).rgb;pe=int((z[i]!=t).any(-1).sum()) if n=='ruby_duelist' else None;rs.append(rec(BOARD[n],'preset',n,y,t,im,prev=pe));O.append(t);I.append(im);D.append(dif(t,im))
        rows.append((n.replace('_',' ').title()+': original','',O))
        if n=='ruby_duelist':rows.append(('Ruby Duelist: previous rebuild (H)',', '.join(f"{YN[y].lower()} {r['previous_rebuild_different']}" for y,r in zip(Y4,rs))+' px differing',list(z)))
        rows+=[(n.replace('_',' ').title()+': restored',fmt(rs),I),('Difference','',D)]
        sheet(OUT+f'/preset_{n}.png',n.replace('_',' ').upper(),'Same native scale, pivot and pose. 4x nearest',rows[-(4 if n=='ruby_duelist' else 3):],['Front','Right','Left','Rear'],4,1)
    print('presets',flush=True)
def precious():
    TP=pickle.load(open('t_prec.pkl','rb'));M=dict(gold0='gold',silver0='silver',bronze0='bronze',jade0='jade')
    names=[];[names.append(k[0]) for k in TP if k[0] not in names];print(names)
    rows=[]
    for n in names:
        if n in('gold0','jade0','bone0','bone1'):continue      # superseded candidates on the revision board
        m=n.rstrip('01')
        s=Spec(material='living_bone' if m=='bone' else m,eyes='gold')
        r=[];rs=[]
        for y in(0,90):
            if (n,y) not in TP:r+=[None]*3;continue
            t=TP[n,y];im=render(replace(s,yaw=y)).rgb;im=im.copy();im[np.nonzero((t!=BG).any(-1))[0].max()+1:]=BG      # the board crops the last toe rows
            if m=='bone':continue
            rs.append(rec('mantis_jade_bone_revision' if n=='jade1' else 'mantis_precious_materials','material',n,y,t,im));r+=[t,im,dif(t,im)]
        if rs:rows.append((m,fmt(rs),r))
    sheet(OUT+'/precious_materials.png','PRECIOUS MATERIALS','Original / restored / difference in red. 3x nearest',rows,['Original front','Restored','Difference','Original right','Restored','Difference'],3,2)
def study():
    rows=[]
    for n,f,r_,k in st.C:
        q=[];rs=[]
        for y in(0,90):
            t=st.clean(st.o[f,r_,y]);im=render(replace(st.S1,yaw=y,**k)).rgb;occ=(im!=BG).any(-1);near=cv2.dilate(occ.astype(np.uint8),np.ones((15,15)))>0;t[~near]=BG;t[(np.abs(t.astype(int)-(32,37,42)).max(-1)<9)|(t.max(-1)<4)]=BG
            d=(np.abs(t.astype(int)-im).max(-1)>40);r=rec('supplemental 0282_fire_study / 0283_frost_study (chat JPEG scale)','study',n,y,t,im);r['different_pixels']=int(d.sum());r['note']='tolerance 40: the surviving image is a resampled chat upload';o=(t//3).astype(np.uint8);o[((t==BG).all(-1))&((im==BG).all(-1))]=BG;o[d]=(255,70,70);rs.append(r);q+=[t,im,o]
        rows.append((n,fmt(rs),q))
    sheet(OUT+'/fire_frost_studies.png','FIRE AND FROST STUDIES','Original (recovered from the resampled chat image) / restored / difference beyond tolerance. 3x nearest',rows,['Original front','Restored','Difference','Original right','Restored','Difference'],3,2)
def grab(im,k,rgb,area):
    """cut the original sprite for this cell out of its board at native size"""
    m=(rgb!=BG).any(-1);ys,xs=np.nonzero(m);y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1;t=np.repeat(np.repeat(rgb[y0:y1,x0:x1],k,0),k,1);a,b,c,d=area;reg=im[b:d,a:c];H,W_=reg.shape[:2];t=t[:H,:W_]
    r=cv2.matchTemplate(reg,t,cv2.TM_SQDIFF);_,_,loc,_=cv2.minMaxLoc(r);q=reg[loc[1]:loc[1]+t.shape[0],loc[0]:loc[0]+t.shape[1]][k//2::k,k//2::k];o=np.full((192,240,3),BG,np.uint8);o[y0:y0+q.shape[0],x0:x0+q.shape[1]]=q
    i2=np.full_like(o,BG);i2[y0:y0+q.shape[0],x0:x0+q.shape[1]]=rgb[y0:y0+q.shape[0],x0:x0+q.shape[1]];return o,i2
def boards():
    for pg,R in enumerate((P1,P2,P3,P4,P5,P6,P7),1):
        f=f'mantis_gallery_{pg:02d}.png';im=cv2.imread(R_+f)[:,:,::-1];W2=(im.shape[1]-22)//2;ch_=(im.shape[0]-88)//((len(R)+1)//2);rows=[];w=(W2-32)//2
        for i,(nm,kw) in enumerate(R):
            if nm=='skip':continue
            x=10+(i%2)*W2;y=75+(i//2)*ch_;r=[];rs=[]
            for j,yaw in enumerate((0,90)):
                g=render(replace(S0,yaw=yaw,**kw)).rgb;t,g=grab(im,3,g,(x+8+j*(w+8)-3,y+54,x+8+j*(w+8)+w+3,y+ch_-6));rs.append(rec(f,'material/combination',nm,yaw,t,g));r+=[t,g,dif(t,g)]
            rows.append((nm,fmt(rs),r))
        sheet(OUT+f'/gallery_{pg:02d}.png',f'MATERIAL GALLERY {pg:02d}','Original / restored / difference in red. 3x nearest',rows,['Original front','Restored','Difference','Original right','Restored','Difference'],3,2);print(f,flush=True)
    from collections import defaultdict
    G_=defaultdict(list)
    for f,nr,r_,kw,nm in D4+[('mantis_jade_bone_revision.png',0,0,{},'')][:0]:
        im=cv2.imread(R_+f)[:,:,::-1];cw=(im.shape[1]-24)//4;ch_=(im.shape[0]-90)//nr;O=[];I=[];rs=[]
        for j,y in enumerate(Y4):
            g=render(replace(S0,yaw=y,**kw)).rgb;yy=78+r_*ch_+54;t,g=grab(im,3,g,(12+j*cw,yy-3,12+j*cw+cw-4,78+r_*ch_+ch_-2));rs.append(rec(f,'elemental material',nm,y,t,g));O.append(t);I.append(g)
        G_[f]+=[(nm+': original','',O),(nm+': restored',fmt(rs),I)]
    L=list(G_.items())
    for p in range(0,len(L),3):sheet(OUT+f'/elemental_{p//3+1}.png','INK, DARKNESS, MIST, THICKET, BLOSSOM, BONE','Original above restored, four facings. 3x nearest',[r for _,q in L[p:p+3] for r in q],['Front','Right','Left','Rear'],3,2)
if __name__=='__main__':
    for s in(sys.argv[1:] or ['anatomy','presets','precious','study','boards']):globals()[s]()
    json.dump(REC,open(OUT+'/measurements.json','w'),indent=1)
    tot={}
    for r in REC:a=tot.setdefault(r['category'],[0,0,0]);a[0]+=r['different_pixels'];a[1]+=r['original_pixels'];a[2]+=r['different_pixels']==0
    print({k:(v,round(100-100*v[0]/v[1],2)) for k,v in tot.items()})
