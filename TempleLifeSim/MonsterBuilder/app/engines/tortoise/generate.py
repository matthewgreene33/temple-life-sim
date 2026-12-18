"""Generate Great Tortoise art with independently selected anatomy and materials."""
import argparse
from dataclasses import replace
from pathlib import Path
import json
from PIL import Image
from tortoise.necks import NECKS, WRINKLES, apply_neck
from tortoise.legs import LEGS, apply_legs
from tortoise.claws import CLAWS
from tortoise.eyes import EYES
from tortoise.tails import TAILS, apply_tail
from tortoise.accessories import OPTIONS, attach_accessory
from tortoise.face_accessories import OPTIONS as FACE_OPTIONS
from tortoise.minor_shell import OPTIONS as MINOR_OPTIONS, attach_minor
from tortoise import anatomy as A, shell as SH, engine as E, paint as P, materials as M

ROOT=Path(__file__).resolve().parent
CAT=json.loads((ROOT/'catalog.json').read_text())
RIMS=json.loads((ROOT/'rim_presets.json').read_text())

def build(body='A', shell='A', scutes='1', skin_material=None, shell_material=None,
          scute_material=None, rim_material=None, rim=False, rim_profile=None, clearance=True, neck_margin=5.0, scute_texture=None, shell_center_accessory=None,
          neck=None, neck_length=1., neck_thickness=1., neck_curvature=1., neck_posture=0., wrinkles='ancient', head=None, legs=None, claws=None, claw_material=None, eyes=None, tail=None, tail_material=None, face_accessory=None, face_accessory_material=None, minor_shell_accessory=None):
    if shell not in CAT['active_shells'] or scutes not in CAT['active_scutes']:
        raise ValueError('Choose an approved shell and scute ID')
    base=apply_neck(A.CANDIDATES[body](), neck, neck_length, neck_thickness, neck_curvature, neck_posture, wrinkles)
    if head is not None:
        if head not in A.HEADS: raise ValueError("Unknown head: "+head)
        base=replace(base,head=head,head_scale=base.head_scale*(1.10 if head in A.NATURAL_HEADS or head in A.FANTASY_HEADS else 1.0))
    if eyes is not None:
        if eyes not in EYES: raise ValueError("Unknown eye style: "+eyes)
        base=replace(base,eye_style=eyes)
    base=apply_legs(base,legs)
    if claws is not None:
        if claws not in CLAWS: raise ValueError("Unknown claw profile: "+claws)
        base=replace(base,claw_profile=claws)
    # Resolve the shell extents first solely for wild-tail rear clearance.
    sh=replace(A.CANDIDATES['A']().shell,scutes=False,rimseg=rim)
    sh=replace(sh,**CAT['shells'][shell]['overrides']); sh=replace(sh,**CAT['scutes'][scutes]['overrides'])
    if rim_profile is not None: sh=replace(sh,**RIMS[rim_profile]['overrides'])
    if scute_texture not in (None, "none", "lunar_craters", "lunar_basins", "lunar_terrain"): raise ValueError("Unknown scute texture")
    if scute_texture=="lunar_craters": sh=replace(sh,crater_strength=1.0)
    if scute_texture=="lunar_basins": sh=replace(sh,crater_strength=1.35)
    if scute_texture=="lunar_terrain": sh=replace(sh,crater_strength=1.75)
    base=apply_tail(base,tail,sh.Lb,sh.shift)
    if tail_material is not None and tail_material not in M.tail_materials: raise ValueError("Unknown tail material")
    base=replace(base,tail_material=tail_material)
    if face_accessory not in (None,*FACE_OPTIONS): raise ValueError("Unknown facial accessory")
    if face_accessory_material not in (None,"inherit",*M.skins): raise ValueError("Unknown facial accessory material")
    base=replace(base,face_accessory=face_accessory,face_accessory_material=face_accessory_material)
    model=A.build(base)
    spec=replace(base,shell=sh,skin_material=skin_material,shell_material=shell_material,
                 scute_material=scute_material,rim_material=rim_material,claw_material=claw_material)
    frame=model['frames']['body']
    result=dict(model,anatomy_spec=base,spec=spec,shell=SH.build(sh,E.lib(),frame.R,frame.c))
    if clearance:
        socket_model=model if claws in (None,'natural') else A.build(replace(base,claw_profile=None))
        SH.fit_anatomical_sockets(result['shell'],socket_model,neck_margin=neck_margin)
    if shell_center_accessory:
        result=attach_accessory(result,shell_center_accessory)
    if minor_shell_accessory not in (None,"none"):
        result=attach_minor(result,minor_shell_accessory)
    return result

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--body',choices=list(A.CANDIDATES),default='A',help='Legacy anatomy presets; use A as the neutral modular foundation')
    p.add_argument('--eyes',choices=EYES,help='Independent natural or supernatural eye style')
    p.add_argument('--tail',choices=TAILS,help='Independent selectable tail anatomy')
    p.add_argument('--tail-material',choices=M.tail_materials,help='Independent tail material; inherit matches skin; omitted preserves anatomy-specific finish')
    p.add_argument('--claws',choices=CLAWS,help='Independent claw profile')
    p.add_argument('--legs',choices=LEGS,help='Independent coordinated four-leg anatomy')
    p.add_argument('--shell',choices=CAT['active_shells'],default='A')
    p.add_argument('--scutes',choices=CAT['active_scutes'],default='1')
    p.add_argument('--skin-material',choices=M.skins)
    p.add_argument('--claw-material',choices=M.claw_materials)
    for slot in ('shell','scute','rim'): p.add_argument(f'--{slot}-material',choices=M.shells)
    p.add_argument('--scute-texture',choices=['none','lunar_craters','lunar_basins','lunar_terrain'],default='none')
    p.add_argument('--shell-center-accessory',choices=OPTIONS)
    p.add_argument('--minor-shell-accessory',choices=MINOR_OPTIONS)
    p.add_argument('--face-accessory',choices=FACE_OPTIONS)
    p.add_argument('--face-accessory-material',choices=('inherit',*M.skins))
    p.add_argument('--neck-margin',type=float,default=5.0); p.add_argument('--rim',action='store_true'); p.add_argument('--rim-profile',choices=list(RIMS)); p.add_argument('--no-clearance',action='store_true',help='Historical replay without adaptive sockets'); p.add_argument('--out',type=Path,default=ROOT/'out')
    p.add_argument('--head',choices=A.HEADS); p.add_argument('--neck',choices=NECKS); p.add_argument('--wrinkles',choices=WRINKLES,default='ancient',help='Ancient full-body wrinkles by default; use none for smooth skin')
    for name, default in [('length',1.),('thickness',1.),('curvature',1.),('posture',0.)]: p.add_argument('--neck-'+name,type=float,default=default)
    p.add_argument('--views',nargs='+',choices=E.FACINGS,default=['battle','left'])
    a=p.parse_args(); m=build(a.body,a.shell,a.scutes,a.skin_material,a.shell_material,a.scute_material,a.rim_material,a.rim,a.rim_profile,not a.no_clearance,a.neck_margin,a.scute_texture,a.shell_center_accessory,a.neck,a.neck_length,a.neck_thickness,a.neck_curvature,a.neck_posture,a.wrinkles,a.head,a.legs,a.claws,a.claw_material,a.eyes,a.tail,a.tail_material,a.face_accessory,a.face_accessory_material,a.minor_shell_accessory)
    a.out.mkdir(parents=True,exist_ok=True)
    for v in a.views: Image.fromarray(P.render(m,E.FACINGS[v])['rgba']).save(a.out/(v+'.png'))
