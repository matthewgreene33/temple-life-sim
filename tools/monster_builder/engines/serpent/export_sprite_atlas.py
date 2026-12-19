"""Generate one fully resolved look as RGBA / normal / emission texture sheets.
The metadata explicitly keeps the original animation names and facings, with
animation-specific frame counts and rates (ten idle, eight movement and bite,
six crush) rather than the six in the old index-layer atlas.
This is a standalone exporter, not an automatic Godot runtime replacement.
"""
from pathlib import Path
from dataclasses import replace,asdict
from concurrent.futures import ProcessPoolExecutor
import argparse,json
from PIL import Image
import numpy as np
import serpent_catalog as S
def render_job(job):
    row,frame,spec,plan=job
    im,em,m,c=S.render(spec,plan_override=plan)
    cam=S.F.S.Camera(*S.CANVAS,S.PIVOT,yaw=S.FACINGS[spec.facing],pitch=24,scale=1.4,ss=2)
    n=cam.to_cam(c['normal']);nr=np.clip((n*.5+.5)*255,0,255).astype(np.uint8);normal=np.dstack((nr,np.asarray(im)[...,3]))
    names=sorted(set(m['part_owners']));ids={name:i+1 for i,name in enumerate(names)}
    table=np.array([ids[x] for x in m['part_owners']],np.uint8);own=np.where(c['cov']&(np.asarray(im)[...,3]>0),table[c['pid']],0).astype(np.uint8)
    return row,frame,im,em,Image.fromarray(normal,'RGBA'),im.getbbox(),own,names,{k:v.json() for k,v in m['rig'].items()}
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--look',type=Path,required=True);p.add_argument('--out',type=Path,required=True);p.add_argument('--workers',type=int,default=4);p.add_argument('--battle',action='store_true');p.add_argument('--only-anim',choices=S.ANIMS);p.add_argument('--only-facing',choices=S.FACINGS);a=p.parse_args()
    look=json.loads(a.look.read_text());resolved,_=S.from_game_look(look);look['neck']=resolved.neck;look['tail_tip']=resolved.tail_tip;look['tail_material']=resolved.tail_material;look['body_accessory']=resolved.body_accessory;look['body_accessory_material']=resolved.body_accessory_material;facings=['down','left','right','up']+(['battle'] if a.battle else []);rows=[];jobs=[];w,h=S.CANVAS;cols=max(x[0] for x in S.ANIMS.values())
    if a.only_facing:facings=[a.only_facing]
    for anim,(frames,fps) in S.ANIMS.items():
        if a.only_anim and a.only_anim!=anim:continue
        for facing in facings:
            idx=len(rows);rows.append(dict(anim=anim,facing=facing,frames=frames,fps=fps))
            for i in range(frames):
                spec,plan=S.from_game_look(look,anim,i,facing);jobs.append((idx,i,spec,plan))
    rgba=Image.new('RGBA',(w*cols,h*len(rows)));em=Image.new('L',rgba.size);nm=Image.new('RGBA',rgba.size);owners=Image.new('L',rgba.size);boxes={};rig={};owner_ids={}
    with ProcessPoolExecutor(max_workers=a.workers) as ex:
        for row,i,c,e,n,bbox,pix,names,socket_data in ex.map(render_job,jobs):
            if not bbox or bbox[0]<=0 or bbox[1]<=0 or bbox[2]>=w or bbox[3]>=h:raise ValueError((row,i,bbox))
            xy=(i*w,row*h);rgba.paste(c,xy);em.paste(e,xy);nm.paste(n,xy);boxes[f'{row}:{i}']=bbox;rig[f'{row}:{i}']=socket_data
            for name in names:
                if name not in owner_ids:owner_ids[name]=len(owner_ids)+1
            lut=np.array([0]+[owner_ids[name] for name in names],np.uint8);owners.paste(Image.fromarray(lut[pix],'L'),xy)
    a.out.mkdir(parents=True,exist_ok=True)
    rgba.save(a.out/'sprite.png');em.save(a.out/'emission.png');nm.save(a.out/'normal.png');owners.save(a.out/'owner.png')
    (a.out/'sheet.json').write_text(json.dumps(dict(cell=S.CANVAS,pivot=S.PIVOT,cols=cols,rows=rows,model_scale=1.4,pitch=24,yaw={f:S.FACINGS[f] for f in facings},scale=look.get('scale',1),look=look,bounds=boxes,sockets=rig,owner_ids=owner_ids),indent=2))
if __name__=='__main__':main()
