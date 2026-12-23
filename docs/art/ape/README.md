# Great Ape: foundation anatomy

**Status: unapproved. Grongy is the art director. Get the base right before any parts or materials.**

Built to the Great Tortoise's standard on the Tortoise's own renderer: same camera, raymarcher,
occlusion, tone smoothing and painted-eye method. `ape/core/raymarch.c` is a copy of the Tortoise's
with one added skin pattern, fur.

Layers (`LAYERS` in `ape/anatomy.py`): head, eyes, body, arms, hands, legs, tail, aura, growth, then one
accessory per area (headwear, neck, waist, wrists, back, weapon). `SUPERNATURAL` marks what no real ape has.
Any surface slot takes a material from the shared Mantis library.

- `ape/anatomy.py`: one function per part; `ape/paint.py`: `spec()`, `roll()` and `render()`.
- `python docs/art/ape/review.py` writes the boards in `review/`.
- `python docs/art/ape/test_ape.py` renders every choice. Needs numpy, scipy, pillow and gcc.

Not done: walk and attack animation, Monster Builder and game wiring.
The first flat-shaded attempt was rejected and is in this branch's history.
