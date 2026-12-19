"""Validate retirement and unrestricted roll composition without altering manual/saved art."""
from pathlib import Path
from collections import Counter
import sys,json
ROOT=Path(__file__).resolve().parent.parent;sys.path.insert(0,str(ROOT))
import serpent_catalog as S,serpent_randomizer as R,serpent_random_quality as Q
from random_quality_review.archive_v1 import serpent_randomizer_v1 as V1
old=json.loads((ROOT/'random_five_review/random_looks.json').read_text())
assert V1.roll_raw(old['seed'],5)==old['looks']
assert 'vampire' in S.ASPECTS and 'thicket' in S.ASPECTS
assert 'ovl_veins' in S.MATERIALS['vampire']['overlays'] and 'ovl_moss' in S.MATERIALS['thicket']['overlays']
for m,tag in [('vampire','ovl_veins'),('thicket','ovl_moss')]:
 _,plan=S.from_game_look({'head':'blunt','material':m})
 assert tag in plan['overlays'] # deliberately authored/manual saved looks remain intact
pool=Q.random_aspects(S.ASPECTS,S.MATERIALS)
assert set(S.ASPECTS)-set(pool)=={'vampire','thicket'}
data=json.loads((Path(__file__).parent/'random_looks.json').read_text())
assert R.generate(data['seed'],data['count'],hood_chance=.5)==data['draws']
N=3000;hood=0;materials=Counter();heads=Counter();pats=Counter();eyes=Counter();backs=Counter();tails=Counter();mixed=0
for row in R.generate(20261219,N):
 raw,look=row['rolled'],row['look']
 assert all(raw[k]==look[k] for k in raw if k!='parts'),(raw,look)
 spec,plan=S.from_game_look(look)
 Q.verify(look,plan)
 hood+=int(look['neck']=='hooded');materials[look['material']]+=1;heads[look['head']]+=1;eyes[look['eye_style']]+=1
 backs[look['body_accessory']]+=1;tails[look['tail_tip']]+=1
 pats.update(p for p,_ in look['patterns'].values())
 mixed+=int(len(look['patterns'])==3)
 assert all('removed horn' in n or 'removed spines' in n for n in row['changes'])
assert .12 < hood/N < .18, hood/N
print(f'PASS independent hood rarity: {hood}/{N} = {hood/N:.1%}, target 15%.')
assert set(materials)==set(pool)
assert set(heads)==set(S.HEADS) and set(pats)==set(S.ALL_PATTERNS) and set(eyes)==set(S.STYLES)
assert set(backs)==set(S.BA.TYPES) and set(tails)==set(S.TT.TYPES) and mixed>0
print(f'PASS {N} rolls: no quarantined material or overlay in any random slot, no horn/dorsal slot conflicts, all material/mark/pattern/override selections left unchanged.')
print(f'All {len(pool)} eligible primary materials, {len(heads)} heads, {len(eyes)} eye styles, {len(pats)} pattern types, {len(backs)} back states, {len(tails)} tail states reached; {mixed} rolls with three patterns retained.')
print('PASS legacy explicit Thicket and Vampire render plans unchanged, original archived seed reproducible, exact new seed reproducible.')
