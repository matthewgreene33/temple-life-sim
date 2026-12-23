"""Great Cat independent art layer catalog. Species names are affinities, not restrictions."""
from dataclasses import dataclass,asdict
import random
from jaw_profiles import PROFILES as JAWS
from ear_profiles import PROFILES as EARS

# Radii relative to the approved tiger rig, lengths in model-space.
CHESTS={'tiger':(1,1,1),'lion':(1.08,1.07,.96),'jaguar':(1.13,1.05,.90),'cougar':(.81,.9,1),'cheetah':(.70,1.06,.97)}
WAISTS={'tiger':(1,1,1),'lion':(1.02,1.03,.94),'jaguar':(1.22,1.10,.90),'cougar':(.82,.90,1),'cheetah':(.69,.78,.96)}
HINDS={'tiger':(1,1,1),'lion':(.93,.96,.94),'jaguar':(1.10,1.03,.94),'cougar':(.85,.90,.98),'cheetah':(.72,.80,.96)}
NECKS={'tiger':(1,0,0),'lion':(1.13,-1.5,0),'jaguar':(1.13,-2,-1),'cougar':(.85,2,1),'cheetah':(.73,3,2)}
# Thickness, vertical reach. All four coordinated; paw geometry independent.
LEGS={'tiger':(1.16,1),'lion':(1.14,.97),'jaguar':(1.14,.90),'cougar':(.93,1.02),'cheetah':(.71,1.14)}
PAWS={'tiger':1.112,'lion':1.14,'jaguar':1.18,'cougar':.94,'cheetah':.76}
HEADS={'tiger':('tiger',1.19,(1,1,1),0),'lion':('lion',1.24,(1,1,1),0),'jaguar':('jaguar',1.22,(1,1,1),0),'cougar':('cougar',.97,(1,1,1),0),'cheetah':('cheetah',.87,(1,1,1),0),'ironjaw':('tiger',1.19,(1.18,1.07,.81),0),'razorface':('tiger',1.19,(.88,.96,1.13),0),'crownwarden':('tiger',1.19,(1.02,1.14,.97),.45)}
# eye hue, pupil x/y factor, glint
EYES={'amber':((238,190,67),1,1,True),'gold_slit':((245,177,45),.42,1.3,True),'green':((132,218,86),.85,1,True),'jade_slit':((67,208,145),.48,1.35,True),'ice_blue':((89,194,248),1,1,True),'sea_glass':((82,205,220),.70,1.16,True),'copper':((214,94,39),1,1,True),'pale':((219,211,179),.9,1,True),'ruby':((233,44,64),.78,1.1,True),'moon':((228,238,255),.05,.05,False),'void':((31,28,52),.05,.05,False),'eclipse':((247,170,60),1.5,1.5,True)}
# rest spline choice, length factor, thickness factor
TAILS={'drooping':(0,1,1),'long':(1,1.12,.92),'low_sweep':(2,1,1),'side_sweep':(3,1,1),'raised_hook':(4,1,1),'level_curve':(5,1,1),'upturned':(6,1,1),'bobtail':(0,.29,1.05),'thick':(5,.92,1.46),'whip':(1,1.27,.70)}
PATTERNS=('none','tiger_stripes','fine_stripes','jaguar_rosettes','leopard_rosettes','cheetah_spots','clouded','dapple')
FACES=('plain','tiger','jaguar','cheetah','cougar','white_mask','dark_mask','forehead_flame')
TAIL_MARKS=('plain','rings','rings_tip','dark_tip','white_tip','two_bands','gradient')
FURS=('smooth','short','coarse','silky','shaggy','stonegrain')
MANES=('none','cascading','short_crest','royal_bib','windswept','temple_curls')
RUFFS=('none','tiger_ruff','long_cheek','split_ruff','beard')
TUFTS=('none','lion','brush','spear','fan')
ACCESSORIES=('none','foo_brows','foo_whiskers','foo_nose','foo_face','guardian_collar','guardian_bell','limb_scrolls','guardian_set','horns','crown','dorsal_spines','ankle_guards')
@dataclass(frozen=True)
class Cat:
 chest:str='tiger'; waist:str='tiger'; hind:str='tiger'; neck:str='tiger'
 legs:str='tiger'; paws:str='tiger'; head:str='tiger'; jaw:str='natural'; ears:str='round'; eyes:str='amber'; tail:str='drooping'
 coat:str='tiger_orange'; pattern:str='tiger_stripes'; pattern_material:str='ink'; face:str='tiger'; tail_markings:str='rings'; fur:str='short'
 mane:str='none'; cheek:str='none'; tuft:str='none'; accessories:str='none'
# Extra finish slots intentionally don't consume anatomy layer identities.
 mane_material:str='mane_brown'; accessory_material:str='bronze'
 seed:int=0
 def as_dict(self):return asdict(self)

def affinity(species):
 base=dict(chest=species,waist=species,hind=species,neck=species,legs=species,paws=species,head=species)
 base.update(dict(tiger=dict(coat='tiger_orange',pattern='tiger_stripes',face='tiger',tail_markings='rings'),lion=dict(coat='lion_gold',pattern='none',face='plain',mane='cascading',tuft='lion',tail_markings='plain'),jaguar=dict(coat='jaguar_gold',pattern='jaguar_rosettes',face='jaguar',tail_markings='two_bands'),cougar=dict(coat='cougar_tawny',pattern='none',face='cougar',tail_markings='dark_tip'),cheetah=dict(coat='cheetah_gold',pattern='cheetah_spots',face='cheetah',tail_markings='rings_tip'))[species])
 return Cat(**base)

def random_cat(seed,natural=False):
 from materials import COATS,ACTIVE_COATS,PATTERN_MATERIALS,FINISHES
 r=random.Random(seed);pick=lambda v:r.choice(list(v))
 sp=pick(CHESTS);a=affinity(sp).as_dict();a['seed']=seed
 # Affinities favor coherent anatomy but never forbid a cross-species component.
 for k,v in zip(('chest','waist','hind','neck','legs','paws','head'),(CHESTS,WAISTS,HINDS,NECKS,LEGS,PAWS,HEADS)):
  if r.random()<.46:a[k]=pick(v)
 for k,v in [('jaw',JAWS),('ears',EARS),('eyes',list(EYES)[:8] if natural else EYES),('tail',TAILS),('face',FACES),('tail_markings',TAIL_MARKS),('fur',FURS[:5])]:
  if r.random()<.78:a[k]=pick(v)
 a['coat']=pick(ACTIVE_COATS[:10] if natural else ACTIVE_COATS)
 a['pattern']=pick(PATTERNS);a['pattern_material']=pick(list(PATTERN_MATERIALS)[:4] if natural else PATTERN_MATERIALS)
 a['mane']=pick(MANES[:5] if natural else MANES) if r.random()<.39 else 'none'
 a['cheek']=pick(RUFFS);a['tuft']=pick(TUFTS) if r.random()<.36 else 'none'
 a['accessories']='none' if natural or r.random()<.48 else pick(ACCESSORIES)
 if not natural:
  a['mane_material']=pick(FINISHES);a['accessory_material']=pick(FINISHES)
 return Cat(**a)

def layers():
 from materials import ACTIVE_COATS,PATTERN_MATERIALS
 return dict(chest=list(CHESTS),waist=list(WAISTS),hind=list(HINDS),neck=list(NECKS),legs=list(LEGS),paws=list(PAWS),head=list(HEADS),jaw=list(JAWS),ears=list(EARS),eyes=list(EYES),tail=list(TAILS),coat=list(ACTIVE_COATS),pattern=list(PATTERNS),pattern_material=list(PATTERN_MATERIALS),face=list(FACES),tail_markings=list(TAIL_MARKS),fur=list(FURS),mane=list(MANES),cheek=list(RUFFS),tuft=list(TUFTS),accessories=list(ACCESSORIES))
