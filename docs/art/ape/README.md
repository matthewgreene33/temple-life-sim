# Great Ape: foundation anatomy

**Status: unapproved. Grongy is the art director. Get the base right before any parts or materials.**

Built to the Great Tortoise's standard on the Tortoise's own renderer: same camera, raymarcher,
occlusion, tone smoothing and painted-eye method. `ape/core/raymarch.c` is a copy of the Tortoise's
with one added skin pattern, fur.

- `ape/anatomy.py`: one function per part, two stances (`rest`, `guard`).
- `ape/paint.py`: ramps, eyes, mouth and nostrils.
- `python docs/art/ape/review.py` writes `review/foundation.png`. Needs numpy, pillow and gcc.

Not done: body shapes, swap-in parts, universal materials, animation, Monster Builder and game wiring.
The first flat-shaded attempt, with its part slots, was rejected and is in this branch's history.
