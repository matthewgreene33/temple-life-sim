from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from threadpoolctl import threadpool_limits
import numpy as np
from mantis_anatomy import model,HEADS,EYES,JAW_PATHS,ANTENNAE,SCYTHES
from beast_mantis import render_part,W,H
from mantis_compound_study import BG,GREEN,GOLD,board
import sys
FAMILIES={'head':tuple(HEADS),'eye':tuple(EYES),'jaw':tuple(JAW_PATHS),'antenna':ANTENNAE,'scythe':SCYTHES}
DEFAULT={'head':'classic','eye':'compound','jaw':'classic','antenna':'classic','scythe':'classic'}
CHANGED={'head':('head','eyes','mandibles','antennae'),'eye':('eyes',),'jaw':('mandibles',),'antenna':('antennae',),'scythe':('arm_left','arm_right','arm_left_grip','arm_left_steel','arm_right_grip','arm_right_steel')}
BONE=[(0,0,0),(75,47,31),(115,86,49),(158,128,76),(196,167,104),(227,205,149),(252,240,199)]
STEEL=[(0,0,0),(33,43,51),(72,88,100),(110,132,145),(158,184,196),(202,221,225),(247,255,255)]
Y=(0,90,-90,180)
DEST=Path('../review/anatomy_current');DEST.mkdir(exist_ok=True)
def eye_palette(name):
    a,b,pat=EYES[name];lo=np.array(list(bytes.fromhex(a)));hi=np.array(list(bytes.fromhex(b)))
    p=np.zeros((16,3),np.uint8);p[1]=np.maximum(0,lo*.40);p[2:8]=np.linspace(lo,hi,6).round().astype(np.uint8)
    p[8]=hi;p[9]=lo*.15;p[12]=lo*.30;p[13]=hi;p[14]=(246,235,255) if pat!='opal' else (144,230,220)
    return p

def run(job):
    family,yaw=job
    with threadpool_limits(limits=1):
        cache={k:render_part(k,ps,yaw) for k,ps in model(**DEFAULT).items()};imgs=[]
        for name in FAMILIES[family]:
            cfg={**DEFAULT,family:name};parts=model(**cfg);rgb=np.full((H,W,3),BG,dtype=np.uint8);depth=np.full((H,W),np.inf)
            for k,ps in parts.items():
                idx,n,dp=render_part(k,ps,yaw) if k in CHANGED[family] and name!=DEFAULT[family] else cache[k]
                pal=eye_palette(cfg['eye']) if k=='eyes' else np.array(STEEL if k.endswith('_steel') else GOLD if k.endswith('_grip') else BONE if k=='mandibles' else GREEN)
                visible=(idx>0)&(dp<depth);rgb[visible]=pal[idx[visible]];depth[visible]=dp[visible]
            imgs.append(rgb)
        return imgs
if __name__=='__main__':
    for family in sys.argv[1:]:
        with ProcessPoolExecutor(max_workers=4) as e:rows=np.asarray(list(e.map(run,[(family,y) for y in Y]))).transpose(1,0,2,3,4)
        np.save(DEST/f'{family}.npy',rows)
        # For head-centered details crop all four views to upper body; preserve native pixel scale.
        if family in ('head','eye','jaw','antenna'):
            from PIL import Image,ImageDraw,ImageFont
            # Get exact head-only silhouettes independently rather than crop unrelated arms.
            # Keep full-body previews for head/antenna and others for now.
        names=FAMILIES[family]
        for start in range(0,len(names),5):
            items=names[start:start+5];board(rows[start:start+5],[f'{start+i+1} / '+x.replace('_',' ').title() for i,x in enumerate(items)],['Front','Right','Left','Rear'],'MANTIS / RECONSTRUCTED '+family.upper(),'New GitHub anatomy source | native pixels x3',str(DEST/f'{family}_{start//5+1}.png'))
        print(family,'done',flush=True)
