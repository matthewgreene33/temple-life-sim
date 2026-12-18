"""Sapphire material studies: runtime overrides only, original engine untouched."""
from mantis.generator import Spec, render
from mantis import materials as M
from PIL import Image
from pathlib import Path
import numpy as np
out=Path('/mnt/data/sapphire_revision_review')
original=M.RAMPS['sapphire'].copy()
original_slots=M.slots
palettes={
    'A_royal_blue':'101932 142b61 1f4194 2b59bd 427be2 73a1f2 b9d5ff',
    'B_midnight_blue':'0b112b 121f4b 1a327a 2949af 3b62d4 5b87e8 a5c1ff',
}
def midnight_slots(mat,I,X,owner='body',xy=None):
    if mat!='sapphire': return original_slots(mat,I,X,owner,xy)
    I=np.asarray(I)
    if not len(I):return I.copy()
    w=M.reflection(X)
    v=M.cells(X,8.5)[2]
    s=np.clip(I+(v>.68).astype(int)-(v<.31)-((I<6)&(w<-.25)),2,6)
    return np.where((I>=5)&(v>.80)&(w>.35),7,s)
for name in ('original','A_royal_blue','B_midnight_blue','pure_ice'):
    M.RAMPS['sapphire']=M._pal(palettes[name]) if name in palettes else original
    M.slots=midnight_slots if name=='B_midnight_blue' else original_slots
    for yaw in (-25,-90):
        f=render(Spec(material='pure_ice' if name=='pure_ice' else 'sapphire',yaw=yaw))
        Image.fromarray(f.rgb).save(out/f'{name}_{yaw}.png')
        print(name,yaw,flush=True)
M.RAMPS['sapphire']=original
M.slots=original_slots
