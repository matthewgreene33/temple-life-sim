"""Living Bone: structural conversion, primary material only. Approved design B with the per-body refinements."""
from mantis_bone_skeletal import skeletal_model
from mantis_bone_skeletal_original import skeletal_model as _board_model
def convert(parts, anim, frame, body, study=False):
    extra = {k:p for k,p in parts.items() if k.startswith('arm_') and k not in ('arm_left','arm_right')}
    p = {k:v for k,v in parts.items() if k not in extra}
    for k in ('mandibles','antennae'): p.setdefault(k,[])
    if study: out = _board_model(p,anim,frame,'paired')      # exactly the original Living Bone board
    else: out = skeletal_model(p,anim,frame,'paired',form=body if body in ('broad','tapered','leaf') else 'classic')
    h = parts['head'][0]; out['head'][0].xform,out['head'][0].center = h.xform,h.center   # keep the skull turning with the gaze
    out.update(extra); return {k:v for k,v in out.items() if v}
