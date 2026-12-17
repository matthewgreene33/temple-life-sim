"""Regression: unified generator vs every cell of the surviving original boards."""
import sys;sys.path.insert(0,'/home/claude/work/out/mantis_restored')
import mantis
from mantis.generator import *
import cv2,collections
R_='/home/claude/pkg/checkpoint/mantis_work/reference_boards/'
Y4=(0,90,-90,180)
def cellmatch(board,k,rgb,area):
    """locate this rendered sprite in the board (exact template) and count differing native pixels in its box"""
    m=(rgb!=BG).any(-1);ys,xs=np.nonzero(m);y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1;t=np.repeat(np.repeat(rgb[y0:y1,x0:x1],k,0),k,1);a,b,c,d=area;reg=board[b:d,a:c]
    if reg.shape[0]<t.shape[0] or reg.shape[1]<t.shape[1]:
        e=min(reg.shape[0],t.shape[0]);t=t[:e];t=t[:,:min(reg.shape[1],t.shape[1])]
    r=cv2.matchTemplate(reg,t,cv2.TM_SQDIFF);_,_,loc,_=cv2.minMaxLoc(r);q=reg[loc[1]:loc[1]+t.shape[0],loc[0]:loc[0]+t.shape[1]];return int((q!=t).any(-1).sum()/k/k),int(m.sum())
S0=Spec(eyes='gallery')
def gal(page,rows):
    im=cv2.imread(R_+f'mantis_gallery_{page:02d}.png')[:,:,::-1];W2=(im.shape[1]-22)//2;tot=[]
    nr=(len(rows)+1)//2;ch=(im.shape[0]-88)//nr
    for i,(nm,kw) in enumerate(rows):
        x=10+(i%2)*W2;y=75+(i//2)*ch
        for j,yaw in enumerate((0,90)):
            f=render(replace(S0,yaw=yaw,**kw));w=(W2-32)//2;e=cellmatch(im,3,f.rgb,(x+8+j*(w+8)-3,y+54,x+8+j*(w+8)+w+3,y+ch-6));tot.append(e[0])
        print(f'gallery{page:02d} {nm:24s}',tot[-2:],flush=True)
    return tot
K=lambda m='natural',ov='',ef=(),pt='',**k:dict(material=m,surface_overlay=ov,effects=tuple((e,True) if isinstance(e,str) else e for e in ef),pattern=pt,volume=(0,0),**k)
FG,TH,MI,DA,INK=('fire_gallery',),('thicket_gallery',),('mist_gallery',),('darkness_gallery',),('ink_gallery',)
P1=[('Living Ice',K('ice','',('frost',))),('Living Flame',K('fire','',FG)),('Thunder',K('thunder','',('thunder',))),('Thicket',K('thicket','thicket',TH)),('Mist',K('mist','',MI)),('Plague',K('plague','plague',('plague',))),('Ink',K('ink_gallery','',INK)),('Darkness',K('darkness_gallery','',DA))]
P2=[('Chitin+Frost',K('natural','frost',('frost',))),('Chitin+Fire',K('natural','fire',FG)),('Chitin+Thunder',K('natural','thunder',('thunder',))),('Chitin+Thicket',K('natural','thicket',TH)),('Chitin+Mist',K('natural','',MI)),('Chitin+Plague',K('natural','plague',('plague',))),('Chitin+Ink',K('natural','ink',INK)),('Chitin+Darkness',K('natural','',DA))]
P3=[(m,K(m)) for m in('stone','jade_gallery','gold_gallery','bronze_gallery','silver_gallery','ruby_gallery','sapphire_gallery','amethyst_gallery')]
P4=[('Stone Covering',K('natural','',('stone',))),('skip',K()),('Gilded',K('natural','gilt')),('Thousand',K('thousand_eyed','',('thousand_eyed',))),('Chitin+Thousand',K('natural','',(('thousand_eyed',False),))),('Stone+Thousand',K('stone','',(('thousand_eyed',False),)))]
P5=[('Stone+Frost',K('stone','frost',('frost',))),('Stone+Fire',K('stone','fire',FG)),('Stone+Thunder',K('stone','thunder',('thunder',))),('Stone+Thicket',K('stone','thicket',TH)),('Jade+Gold',K('jade_gallery','gilt')),('Ruby+Frost',K('ruby_gallery','frost',('frost',))),('Amethyst+Mist',K('amethyst_gallery','',MI)),('Bone+Plague',K('bone_gallery','plague',('plague',)))]
P6=[('Natural',K()),('Banded',K(pt='bands')),('Spotted',K(pt='spots')),('Dorsal',K(pt='dorsal')),('Veined',K('amethyst_gallery',pt='veins')),('Inlay',K('sapphire_gallery',pt='inlay'))]
P7=[('skip',K()),('Ghost',K('ghost')),('Vampire',K('vampire','vampire')),('Chitin+Vampire',K('natural','vampire')),('Stone+Mist',K('stone','',MI)),('Stone+Plague',K('stone','plague',('plague',))),('Stone+Ink',K('stone','ink',INK)),('Stone+Darkness',K('stone','',DA)),('Stone+Vampire',K('stone','vampire')),('skip',K())]
def row(f,nrows,r,kw,nm):
    im=cv2.imread(R_+f)[:,:,::-1];cw=(im.shape[1]-24)//4;ch=(im.shape[0]-90)//nrows;o=[]
    for j,y in enumerate(Y4):
        g=render(replace(S0,yaw=y,**kw));yy=78+r*ch+54;o.append(cellmatch(im,3,g.rgb,(12+j*cw,yy-3,12+j*cw+cw-4,78+r*ch+ch-2))[0])
    print(f'{f:34s} {nm:26s}',o,flush=True);return o
D4=[('mantis_living_ink.png',2,0,dict(material='living_ink',pools=False),'A drips'),('mantis_living_ink.png',2,1,dict(material='living_ink'),'B drips+pools'),
('mantis_ink_overlays.png',2,0,dict(overlays=('ink',)),'C chitin+ink'),('mantis_ink_overlays.png',2,1,dict(material='stone',overlays=('ink',)),'D stone+ink'),
('mantis_living_darkness.png',3,0,dict(material='heartless'),'A Heartless'),('mantis_living_darkness.png',3,1,dict(material='living_darkness'),'B Flowing Shadow'),('mantis_living_darkness.png',3,2,dict(material='hollow_night'),'C Hollow Night'),
('mantis_living_darkness_mist.png',3,0,dict(material='heartless',overlays=('mist',)),'A +mist'),('mantis_living_darkness_mist.png',3,1,dict(material='living_darkness',overlays=('mist',)),'B +mist'),('mantis_living_darkness_mist.png',3,2,dict(material='hollow_night',overlays=('mist',)),'C +mist'),
('mantis_mist_ribbons.png',2,0,dict(material='mist'),'Living Mist'),('mantis_mist_ribbons.png',2,1,dict(overlays=('mist',)),'Chitin+Mist'),
('mantis_mist_darkness_1.png',2,0,dict(material='darkness_gallery',volume=(.82,1.05)),'A'),('mantis_mist_darkness_1.png',2,1,dict(material='mist',volume=(.92,1.13)),'B'),('mantis_mist_darkness_2.png',2,0,dict(overlays=('mist','darkness')),'C natural both'),('mantis_mist_darkness_2.png',2,1,dict(material='stone',overlays=('mist','darkness')),'D stone both'),
('mantis_thicket_1.png',2,0,dict(material='living_wood'),'A Living Wood'),('mantis_blossoming_large.png',2,0,dict(material='blossoming_thicket'),'C Blossoming'),('mantis_blossoming_large.png',2,1,dict(material='stone',overlays=('blossom',)),'Stone+Blossom'),
('mantis_bone_skeletal.png',3,1,dict(material='living_bone_study'),'B Living Bone')]
if __name__=='__main__':
    for i,p in enumerate((P1,P2,P3,P4,P5,P6,P7),1):gal(i,p)
    for a in D4:row(*a)
