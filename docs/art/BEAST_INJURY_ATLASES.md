# SDF anatomical injury atlases — first playable implementation

The approved intact sprite sheet is unchanged. Battle and overworld display the
same anatomical IDs (leg1–leg4 in front-left, front-right, hind-left, hind-right
order, tail1, and eye1–eye2 in the donor's primitive order). A crippled part
remains attached; only a real severed flag removes its visible geometry.

The first adaptor is the tortoise-bodied, mantis-headed chimera used in the
December 21 playtest, Shell of Many Blades. Run from the repository root:

```bash
python tools/monster_builder/render_injury_atlas.py assets/generated/monsters/shell_of_many_blades --workers 6
```

This uses the exact approved tortoise and mantis SDF geometry, materials, poses
and the Monster Builder's chimera anchor transform. For every original art
frame, render the intact image, render its body/head without removable
geometry, then render each isolated removable SDF surface with depth. Bake
back-to-front sparse RGBA layers and genuine visible-part bounds. The normal
sheet remains in use while intact; after a sever the game composites the
remaining layers once per injury change. True missing parts can reveal rear
legs or underlying shell/head rather than arbitrary transparent cutouts. No
permutation-specific sprite explosion or image generation is needed.

In-game: a sever is immediately reflected by the battle's presentation copy,
then persisted on the Season beast at fight exit and reused on subsequent
engagements. Both the flat battle viewport and overworld diorama use the same
compositor. Exact SDF part bounds improve mouse aim for supported parts, while
the action list remains available for occluded anatomy.

Limitations: this first art export supports the tortoise/mantis chimera only;
other procedural and baked families still need their own anatomical adaptors
and, for depth sprites, their corresponding depth and normal coverage. This
does not solve the preexisting clipped tree canopy, full battle damage/cracks,
or anatomically adjusted walk gait. The base pose was verified pixel-identical;
injury stacking was tested on Leg 3 and both eyes. The rendered layer stack is
depth ordered, but isolated material lighting at newly exposed joint edges can
differ from a freshly posed full SDF render. Additional variants should be
reviewed against the approved native/battle renders as usual.
