"""Current random-generation eligibility and actual attachment-slot guard.

The owner removed the broad aesthetic composition limits. This module excludes
only explicitly quarantined materials/effects and overlapping accessory slots.
It does not alter existing authored looks, colors, markings, material chemistry,
or the approved SDF geometry. Historical v1 aesthetics are archived.
"""
from copy import deepcopy
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parent
QUARANTINE=json.loads((ROOT/'needs_improvement/manifest.json').read_text())
QUARANTINED_MATERIALS=frozenset(QUARANTINE['materials'])
QUARANTINED_OVERLAYS=frozenset(QUARANTINE['overlays'])
HEAD_HORN_CONFLICTS={
    'crown_guardian':'built-in coronet/horns',
    'river_drake':'built-in antlers and cheek points',
    'abyssal_oracle':'cranial fin crests occupy horn mount',
    'ossuary':'temple bone processes occupy horn mount',
}
def random_aspects(aspects,materials):
    """Exclude entries that activate a quarantined overlay, even via a future alias."""
    return tuple(m for m in aspects if m not in QUARANTINED_MATERIALS
                 and not (set(materials.get(m,{}).get('overlays',()))|set(materials.get(m,{}).get('mark_overlays',()))) & QUARANTINED_OVERLAYS)

def conflicts(look):
    parts=set(look.get('parts',[]));out=[]
    if look.get('head') in HEAD_HORN_CONFLICTS and parts&{'horn','horns'}:
        out.append('generic horns overlap '+HEAD_HORN_CONFLICTS[look['head']])
    if look.get('body_accessory','none')!='none' and 'spines' in parts:
        out.append('generic dorsal spines compete with silhouette body accessory')
    return out

def cohere(raw):
    """Structural slot compatibility only. Never alter a rolled material/pattern."""
    look=deepcopy(raw);notes=[];parts=[]
    for p in look.get('parts',[]):
        if p in ('horn','horns') and look.get('head') in HEAD_HORN_CONFLICTS:
            notes.append(f'removed {p}: {HEAD_HORN_CONFLICTS[look["head"]]}')
        elif p=='spines' and look.get('body_accessory','none')!='none':
            notes.append('removed spines: dorsal accessory already occupies that silhouette slot')
        else:parts.append(p)
    look['parts']=parts
    return look,notes

def verify(look,plan=None):
    assert not conflicts(look),conflicts(look)
    chosen={look['material'],*look.get('marks',[]),look.get('body_accessory_material','inherit'),look.get('tail_material','inherit')}
    chosen.update(m for _,m in look.get('patterns',{}).values())
    assert not chosen&QUARANTINED_MATERIALS,chosen&QUARANTINED_MATERIALS
    if plan is not None:
        assert not set(plan['overlays'])&QUARANTINED_OVERLAYS,plan['overlays']
    return look
