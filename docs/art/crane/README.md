# Sacred Crane

**Status: first looks, unapproved. Grongy is the art director.**

A Great Beast on the Great Ape's and great cats' renderer (same camera angle, raymarcher and pixel scale 1.66).
It imports the `ape` and `tiger` packages and changes nothing in them, so it sits on top of the great-cat branch.

```
python docs/art/crane/test_crane.py                 # every layer, every animation frame, every material
python docs/art/crane/boards.py                     # preview boards into docs/art/crane/review/
python docs/art/crane/animate.py out.gif [anim ...] [--look sacred|dressed|fire|jade]
```

- `crane/anatomy.py` - one function per part on a small skeleton. `LAYERS` lists what can be swapped: body, legs,
  skull, build, neck shape, beak, wings, tail, crest, neck gear, back, leg guards, aura. A species is only a
  starting set of parts and colours. The wing is one set of feathers that folds and opens. Feathers are flat ellipsoids that remember their quill, so patterns sit on them.
- `crane/motion.py` - stances (stand, one leg, display, guard) and animations (idle, walk, strike, gale, dance, fly).
- `crane/paint.py` - species plumage, seven patterns, eye styles, and any universal material on any slot with the
  pattern kept on top. `roll(rng, supernatural)` makes a random crane.
- `crane/effects.py` - the Ape's living-material effects hung on the crane, plus fire along the wings.

Not done: injury states, Chimera grafting, Monster Builder and game wiring. Needs `numpy`, `pillow`, `scipy`, `gcc`.
