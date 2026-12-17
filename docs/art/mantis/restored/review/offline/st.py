from reg import *
import pickle
sys.path.insert(0,'/home/claude/work/out/mantis_restored/review');from sheets import sheet
o=pickle.load(open('study_b.pkl','rb'))[0]
S1=Spec(eyes='gold')
C=[('Living Flame','fire',0,dict(material='living_flame')),('Chitin + Fire','fire',1,dict(material='chitin',overlays=('fire',))),('Stone + Fire','fire',2,dict(material='stone_slab',overlays=('fire',))),
('Pure Ice','frost',0,dict(material='pure_ice')),('Chitin + Frost','frost',1,dict(material='chitin',overlays=('frost',))),('Stone + Frost','frost',2,dict(material='stone_slab',overlays=('frost',)))]
def clean(t):
    t=t.copy();m=(np.abs(t.astype(int)-BG).max(-1)<=14);t[m]=BG;t[:52 if True else 0]=BG;return t
rows=[]
for n,f,r,k in C:
    q=[]
    for y in(0,90):
        t=clean(o[f,r,y]);im=render(replace(S1,yaw=y,**k)).rgb
        occ=(im!=BG).any(-1);import cv2 as c2;near=c2.dilate(occ.astype(np.uint8),np.ones((15,15)))>0;t[~near]=BG;q+=[t,im]
    rows.append((n,'',[q[0],q[1],q[2],q[3]]))
if __name__=='__main__':sheet('st.png','FIRE / FROST STUDIES','Original (recovered native pixels) vs restored',rows,['Original front','Restored front','Original right','Restored right'],scale=3,columns=2)
