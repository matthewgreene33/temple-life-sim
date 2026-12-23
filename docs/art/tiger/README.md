# Great Tiger

**Status: unapproved. Grongy is the art director.**

A rebuild of the tiger to the Great Tortoise's and Great Ape's standard, on the same renderer: same
camera angle, raymarcher, fur, occlusion and pixel scale (1.66). It imports the Ape package and changes
nothing in it. The earlier Great Cat studies (`codex/great-cat-anatomy`) are untouched.

```
python docs/art/tiger/test_tiger.py                 # every layer, every animation frame, every material
python docs/art/tiger/boards.py                     # preview boards into docs/art/tiger/review/
python docs/art/tiger/animate.py out.gif [anim ...] [--look plain|dressed|spirit]
```

- `tiger/anatomy.py` - one function per part, hung on a small skeleton. `LAYERS` lists what can be swapped:
  build, head, ears, eyes, fangs, tail, mane, horns, brow, neck, back, guards, aura, marks.
- `tiger/motion.py` - stances (rest, prowl, sit) and animations (idle, walk, swipe, pounce, roar). Legs are
  solved from paw targets, so every accessory follows.
- `tiger/paint.py` - coats, stripe patterns drawn from the skeleton, the face, and any universal material on
  any slot (`materials={'stripes': 'jade'}`). `roll(rng, supernatural)` makes a random tiger.

Not done: injury states, Chimera grafting, Monster Builder and game wiring.

Speed note: the marcher walks every blend-group id up to the largest one, so `render` packs the ids
together before marching. The same three lines would speed up the other creatures on this renderer.
