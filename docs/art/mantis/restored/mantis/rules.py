"""Approval status and random-pool rules, copied from the art director's records. Nothing here grants new approval."""
from . import anatomy as A, generator as G, natural_chitin as NC
APPROVED_MATERIALS=('natural','jade','gold','silver','bronze','ruby','sapphire','amethyst','heartless','living_darkness','living_ink','living_wood','blossoming_thicket','living_bone')+NC.NAMES+('hollow_night','royal_sapphire')
STUDY_MATERIALS=('stone','stone_slab','pure_ice','ice','living_flame','fire','thunder','mist','plague','ghost','vampire')
OVERLAY_STATUS={'ink':'approved concept (drips attached, pools environmental)','thicket':'study','blossom':'approved as covering direction','darkness':'approved as shadow effect','thousand_eyed':'retired (primary and secondary; archive only)',
                'mist':'under review','frost':'study','fire':'study','thunder':'study','plague':'study','vampire':'study','gilt':'study','stone':'study'}
# Retired designs remain renderable explicitly for archival review, but never roll.
RETIRED_MATERIALS=('thousand_eyed','thousand_eyed_study')
RETIRED_OVERLAYS=('thousand_eyed',)
POOL=dict(body=A.BODIES,head=A.HEADS,jaw=A.JAWS,antenna=A.ANTENNAE,scythe=A.SCYTHES,eyes=tuple(e for e in G.EYE_STYLES if e not in G.PENDING_EYES))
def compatible(material, overlay):
    """Conservative documented rules only: Bone never secondary; a hide never repeats its own effect; small Bone+Fire flames are rejected."""
    if material in RETIRED_MATERIALS or overlay in RETIRED_OVERLAYS: return False
    if overlay in G.INNATE.get(material,()) : return False
    if material=='living_bone': return overlay in ('darkness','mist','plague')
    if material in ('living_ink','living_darkness','heartless','hollow_night') and overlay in ('ink','darkness'): return False
    if material=='living_wood' and overlay in ('thicket','blossom'): return False
    if material=='blossoming_thicket' and overlay in ('thicket','blossom'): return False
    if material in ('pure_ice','ice') and overlay in ('frost','fire'): return False
    if material in ('living_flame','fire') and overlay in ('frost','fire','thicket','blossom'): return False
    return True
