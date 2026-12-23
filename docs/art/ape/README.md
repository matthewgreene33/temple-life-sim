# Great Ape: foundation anatomy

**Status: unapproved. Grongy is the art director. Get the base right before any parts or materials.**

Built to the Great Tortoise's standard on the Tortoise's own renderer: same camera, raymarcher,
occlusion, tone smoothing and painted-eye method. `ape/core/raymarch.c` is a copy of the Tortoise's
with one added skin pattern, fur.

Layers (`LAYERS` in `ape/anatomy.py`): face (`head`), eyes, ears, hair, beard, moustache, brows, horns,
headwear, body (trunk only), arms, hands, legs, tail, tufts, aura, growth, outfit, back, neck, waist, gloves,
saddle, arm count and stance. `SUPERNATURAL` marks what no real ape has. Fur (`coat`) and skin each take
their own colour, and each can take any shared material in `materials=`; Ruby is
`tools/monster_builder/shared_materials/ruby.py`, the approved canonical one.

Not done: walk and attack animation, Monster Builder and game wiring.
The first flat-shaded attempt was rejected and is in this branch's history.

Material effects (flames, ice, lightning, drips, mist, shadow) loop over six frames (`frame` in the spec);
`animate.py` writes GIF previews. Thunder is the ape's own remake, not the old study.

Every gemstone (`GEMS` in `ape/paint.py`) is lit by the Ruby optics with its own seven colours. Living Ink adds
hanging drips in the geometry.
