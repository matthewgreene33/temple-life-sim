# Great Cats (tiger, lion, jaguar, cougar, cheetah)

**Status: unapproved. Grongy is the art director.**

A rebuild of the great cats to the Great Tortoise's and Great Ape's standard, on the same renderer: same
camera angle, raymarcher, fur, occlusion and pixel scale (1.66). It imports the Ape package and changes
nothing in it. The earlier Great Cat studies (`codex/great-cat-anatomy`) are untouched.

```
python docs/art/tiger/test_tiger.py                 # every layer, every animation frame, every material
python docs/art/tiger/boards.py                     # preview boards into docs/art/tiger/review/
python docs/art/tiger/animate.py out.gif [anim ...] [--look plain|dressed|spirit]
```

- `tiger/anatomy.py` - one function per part, hung on a small skeleton. `LAYERS` lists what can be swapped:
  body, legs, skull, build, ruff, ears, eyes, fangs, tail, mane, horns, brow, neck, back, guards, aura, marks.
  A species (`spec(species='lion')`) is only a starting set of parts; any of them can come from another cat.
- `tiger/motion.py` - stances (rest, prowl, sit) and animations (idle, walk, swipe, pounce, roar). Legs are
  solved from paw targets, so every accessory follows.
- `tiger/paint.py` - coats, stripe patterns drawn from the skeleton, the face, and any universal material on
  any slot. A material on `coat` covers the whole cat and the pattern stays visible on it (the same material cut
  deep, or any stripe colour or material you name). `roll(rng, supernatural)` makes a random cat.

Not done: injury states, Chimera grafting, Monster Builder and game wiring.

Speed note: the marcher walks every blend-group id up to the largest one, so `render` packs the ids
together before marching. The same three lines would speed up the other creatures on this renderer.

## Living materials

Thunder, living fire, ice, plague, stone, thicket, living bone, mist and living darkness call the Great Ape's own effect
functions (`tiger/effects.py`), so they look and move as they do on the Ape. The `flames`, `crystals`, `great_cloud` and
`orbs` choices are the Ape's too. `cloud` is the cats' own small puff under each paw.

## Eyes

`eye_style` is the shape and design (eight natural ones, plus the Great Tortoise's ten spirit designs drawn by its own
code); `eyes` is the colour, or any universal material through `materials={'eyes': ...}`. A spirit design keeps its
own colours unless a spirit colour or a material is chosen, which then recolours it.
