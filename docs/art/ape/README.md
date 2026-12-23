# Great Ape: modular base

**Status: base awaiting Grongy's approval. Do the base first; parts, materials and accessories come after.**

- `ape/skeleton.py`: body shapes and stances. Any body takes any stance (two-bone IK).
- `ape/parts.py`: one function per part, one slot per area. `SUPERNATURAL` marks what no real ape has.
- `ape/generator.py`: `Spec` -> sprite. Layers are captured by the Mantis engine and painted with
  its material library, so universal materials work on any slot, including eyes.
- `python docs/art/ape/review.py` writes the boards in `review/` (`base_only.png` is the one to judge).
- `python docs/art/ape/test_ape.py` renders every body, stance, part and material.

Needs numpy, scipy, pillow and gcc. Already sketched for after approval, not reviewed: the natural and
supernatural parts in `parts.py`. Not done: walk and attack animation, Monster Builder and game wiring.
