"""Render reconstructed anatomy on the original SDF pose and camera.
Review-only; no changes to runtime assets. Run with --family all or individual
families. --check performs geometry checks across all 24 pose frames.
"""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from threadpoolctl import threadpool_limits
from beast_mantis import render_part, W,H
from mantis_anatomy import model,HEADS,EYES,JAW_PATHS,ANTENNAE,SCYTHES
from mantis_compound_study import BG,GREEN,GOLD,board

FAMILIES={'head':tuple(HEADS),'eye':tuple(EYES),'jaw':tuple(JAW_PATHS),'antenna':ANTENNAE,'scythe':SCYTHES}
DEFAULT={'head':'classic','eye':'compound','jaw':'classic','antenna':'classic','scythe':'classic'}
CHANGED={'head':('head','eyes','mandibles','antennae'),'eye':('eyes',),'jaw':('mandibles',),'antenna':('antennae',),'scythe':('arm_left','arm_right','arm_left_grip','arm_left_steel','arm_right_grip','arm_right_steel')}
BONE=[(0,0,0),(75,47,31),(115,86,49),(158,128,76),(196,167,104),(227,205,149),(252,240,199)]
STEEL=[(0,0,0),(33,43,51),(72,88,100),(110,132,145),(158,184,196),(202,221,225),(247,255,255)]

def eye_palette(name):
    a,b,pat=EYES[name];lo=np.array(list(bytes.fromhex(a)));hi=np.array(list(bytes.fromhex(b)))
    p=np.zeros((16,3),np.uint8);p[1]=np.maximum(0,lo*.40)
    p[2:8]=np.linspace(lo,hi,6).round().astype(np.uint8)
    p[8]=hi;p[9]=lo*.15;p[12]=lo*.30;p[13]=hi;p[14]=(246,235,255) if pat!='opal' else (144,230,220)
    return p

def render(family,choice,yaw,baseline,anim='idle',frame=0):
    cfg={**DEFAULT,family:choice};parts=model(anim,frame,**cfg)
    cache=baseline.setdefault((anim,frame,yaw),{})
    if not cache:
        for name,ps in model(anim,frame,**DEFAULT).items():cache[name]=render_part(name,ps,yaw)
    layers={}
    for name,ps in parts.items():
        layers[name]=render_part(name,ps,yaw) if name in CHANGED[family] and choice!=DEFAULT[family] else cache[name]
    rgb=np.full((H,W,3),BG,dtype=np.uint8);depth=np.full((H,W),np.inf)
    for name,(idx,n,dp) in layers.items():
        pal=eye_palette(cfg['eye']) if name=='eyes' else np.array(STEEL if name.endswith('_steel') else GOLD if name.endswith('_grip') else BONE if name=='mandibles' else GREEN)
        visible=(idx>0)&(dp<depth)
        rgb[visible]=pal[idx[visible]];depth[visible]=dp[visible]
    return rgb

def check_geometry():
    count=0
    for anim in ('idle','move','scythe','praying'):
        for frame in range(6):
            for family,choices in FAMILIES.items():
                for choice in choices:
                    parts=model(anim,frame,**{**DEFAULT,family:choice})
                    assert len(parts['eyes'])==2 and all(parts.values())
                    for name,ps in parts.items():
                        for p in ps:
                            assert p.layer==name
                            if p.kind=='ellipsoid':
                                c,r=p.args;assert np.isfinite(c).all() and np.min(r)>0
                            else:
                                a,b,ra,rb=p.args
                                assert np.isfinite(a).all() and np.isfinite(b).all() and min(ra,rb)>0
                                assert np.linalg.norm(b-a)>abs(ra-rb), (family,choice,anim,frame,name,p.args)
                    count+=1
    print(f'{count} single-choice posed models passed finite geometry and cone checks',flush=True)
    # Deliberately exercise cross-family combinations, including real weapons.
    for anim in ('idle','move','scythe','praying'):
        for frame in range(6):
            for cfg in [dict(head='shield',eye='jade',jaw='classic',antenna='spiral',scythe='scimitar'),dict(head='crowned',eye='spiral',jaw='hooked',antenna='feather',scythe='sword')]:
                p=model(anim,frame,**cfg);assert len(p['eyes'])==2 and all(p.values())
    print('48 combined posed models constructed',flush=True)

def main():
    p=argparse.ArgumentParser();p.add_argument('--family',choices=['all',*FAMILIES],default='all');p.add_argument('--output',default='anatomy_review');p.add_argument('--check',action='store_true');p.add_argument('--four',action='store_true');a=p.parse_args()
    if a.check:check_geometry()
    dest=Path(a.output);dest.mkdir(parents=True,exist_ok=True)
    baseline={};yaws=(0,90,-90,180) if a.four else (0,90)
    with threadpool_limits(limits=1):
        for family in FAMILIES if a.family=='all' else [a.family]:
            choices=FAMILIES[family]
            for start in range(0,len(choices),6):
                items=choices[start:start+6];rows=[]
                for choice in items:
                    rows.append([render(family,choice,yaw,baseline) for yaw in yaws])
                out=dest/f'{family}_{start//6+1}.png'
                board(rows,[x.replace('_',' ').title() for x in items],['Front','Right','Left','Rear'][:len(yaws)],'MANTIS / RECONSTRUCTED '+family.upper(),'Model-space SDF • visual reapproval required • 3×',str(out))
                print(out,flush=True)
if __name__=='__main__':main()
