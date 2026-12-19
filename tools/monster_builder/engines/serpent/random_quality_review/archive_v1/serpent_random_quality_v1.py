"""Compatibility policy for *generated* Serpent looks.

Do not apply this silently to authored builds. Natural-species markings and
material-specific textures get priority; generated additions have a shared
visual budget, and built-in cranial projections occupy generic horn mounts.
"""
from copy import deepcopy

# Flat/shallow skin pigments are canvases for optional markings. All other
# current materials are intrinsic identities (patterned hides, facets, surface
# textures, veins, skeletal/elemental overlays, or translucency).
FLAT_HIDES=frozenset(('neutral','natural','natural_brown','natural_black','natural_red','natural_slate'))
HEAD_HORN_CONFLICTS={
    'crown_guardian':'built-in coronet/horns',
    'river_drake':'built-in antlers and cheek points',
    'abyssal_oracle':'cranial fin crests occupy horn mount',
    'ossuary':'temple bone processes occupy horn mount',
}
# Secondary overlay options are intentionally narrow. They occupy the one
# optional body-motif slot, and share the one accent material.
MARK_COMPATIBILITY={
    'neutral':('thicket','stone','bone','jade'), 'natural':('thicket','jade','plague'),
    'natural_brown':('stone','bone','thicket','bronze','golden'),
    'natural_black':('darkness','ink','mist','vampire'),
    'natural_red':('vampire','burning','bronze','golden'),
    'natural_slate':('frost','mist','thunder','stone','darkness'),
}
PATTERN_COMPATIBILITY={
    'neutral':('neutral','natural','natural_brown','natural_black','natural_slate','jade','thicket','stone','bone','bronze','golden'),
    'natural':('natural','neutral','natural_brown','natural_black','jade','thicket','stone','bone','golden'),
    'natural_brown':('natural_brown','natural','neutral','natural_black','natural_red','stone','bone','bronze','golden'),
    'natural_black':('natural_black','neutral','natural_slate','stone','bone','darkness','ink','ruby','sapphire','golden','jade','natural_red','vampire'),
    'natural_red':('natural_red','natural_brown','natural_black','bronze','golden','ruby','vampire','bone','burning'),
    'natural_slate':('natural_slate','natural_black','neutral','stone','bone','mist','frost','thunder','sapphire','darkness'),
}
# Patterned species are excellent body materials, but as a separately colored
# raised accessory would introduce its own full additional pattern field.
def accessory_candidate(mat,body):
    if mat in ('inherit',body) or mat.startswith('snake_'):
        return None
    return mat

def conflicts(look):
    """Structural conflicts only; safe to call for a manually authored look."""
    parts=set(look.get('parts',[]));out=[]
    if look.get('head') in HEAD_HORN_CONFLICTS and parts&{'horn','horns'}:
        out.append('generic horns overlap '+HEAD_HORN_CONFLICTS[look['head']])
    if look.get('body_accessory','none')!='none' and 'spines' in parts:
        out.append('generic dorsal spines compete with silhouette body accessory')
    return out

def cohere(raw):
    """First-draw, deterministic composition cleanup; return (look, decisions).
    Geometry/material choices are not rerolled. Drop incompatible competition
    rather than adding a new color or effect. Never call on authored looks
    without the caller's explicit selection.
    """
    look=deepcopy(raw);body=look['material'];notes=[]
    old_parts=look.get('parts',[]);parts=[]
    for p in old_parts:
        if p in ('horn','horns') and look.get('head') in HEAD_HORN_CONFLICTS:
            notes.append(f'removed {p}: {HEAD_HORN_CONFLICTS[look["head"]]}')
        elif p=='spines' and look.get('body_accessory','none')!='none':
            notes.append('removed spines: dorsal accessory already occupies that silhouette slot')
        else:parts.append(p)
    look['parts']=parts

    # The largest separate accessory gets first choice of the accent. A tail
    # can supply that accent if the back does not; conflicting later choices
    # inherit the body rather than repainting the approved geometry.
    accent=None
    for slot,key in [('body_accessory','body_accessory_material'),('tail_tip','tail_material')]:
        before=look.get(key,'inherit')
        candidate=accessory_candidate(before,body) if look.get(slot,'none')!='none' else None
        if candidate is not None and (accent is None or candidate==accent):
            accent=candidate;look[key]=candidate
        else:
            look[key]='inherit'
        if before!=look[key]:notes.append(f'{key}: {before} -> {look[key]} (shared accent / inherit)')
    pats=look.get('patterns',{});marks=look.get('marks',[])
    selected={};chosen_mark=[]
    if body not in FLAT_HIDES:
        # Primary coat already carries a motif; do not paint another on top.
        for k in pats:notes.append(f'removed {k}: primary {body} owns body motif')
        for mark in marks:notes.append(f'removed {mark} overlay: primary {body} owns body motif')
    else:
        # One OPTIONAL decorative motif, never spots+stripes+checker+overlay.
        # Stripe and spots are comparable slots; if both were drawn favor the
        # larger continuous stripe, not a new RNG draw. Simple belly stays
        # independent and has inherited material.
        motif=None
        for k in ('stripes','spots'):
            if k not in pats:continue
            if motif is not None:
                notes.append(f'removed {k}: {motif} owns optional body motif');continue
            p,mat=pats[k];chosen=body
            if mat!=body and mat in PATTERN_COMPATIBILITY[body] and (accent is None or accent==mat):
                chosen=mat;accent=mat
            if chosen!=mat:notes.append(f'{k} material: {mat} -> {body} (harmonized to primary/one accent)')
            selected[k]=[p,chosen];motif=k
        # An overlay is allowed on simple material only if it is compatible
        # and the optional motif slot is currently empty.
        for mark in marks:
            if motif is None and mark in MARK_COMPATIBILITY[body] and (accent is None or accent==mark):
                chosen_mark=[mark];accent=mark;motif='overlay'
            else:notes.append(f'removed {mark} overlay: incompatible with primary or motif/accent budget')
        if 'belly' in pats:
            p,mat=pats['belly']
            if p=='belly_checker' and motif is not None:
                p='belly_plates';notes.append('belly checker -> plates: existing body motif')
            if mat!=body:notes.append(f'belly material: {mat} -> {body} (quiet inherited underside)')
            selected['belly']=[p,body]
    look['patterns']=selected;look['marks']=chosen_mark
    return look,notes

def verify(look):
    """Independent invariants for generated (not manually authored) looks."""
    assert not conflicts(look),conflicts(look)
    body=look['material'];pats=look.get('patterns',{});marks=look.get('marks',[])
    assert len(marks)<=1
    if body not in FLAT_HIDES:
        assert not pats and not marks,(body,pats,marks)
    else:
        motifs=int('stripes' in pats)+int('spots' in pats)+int(bool(marks))+int(pats.get('belly',['',''])[0]=='belly_checker')
        assert motifs<=1,(body,pats,marks)
        if 'belly' in pats:assert pats['belly'][1]==body
        for k,(p,m) in pats.items():
            if k!='belly':assert m==body or m in PATTERN_COMPATIBILITY[body]
        assert all(m in MARK_COMPATIBILITY[body] for m in marks)
    # A consistent one material accent, or no accent, excludes the primary
    # palette and the original independently styled eye layer.
    accents=set(m for m in marks if m!=body)
    accents.update(m for _,m in pats.values() if m!=body)
    for slot,key in [('body_accessory','body_accessory_material'),('tail_tip','tail_material')]:
        m=look.get(key,'inherit')
        if look.get(slot,'none')=='none':assert m=='inherit'
        elif m not in ('inherit',body):
            assert not m.startswith('snake_')
            accents.add(m)
    assert len(accents)<=1,accents
    return look
