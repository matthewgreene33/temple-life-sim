# Simplified surface study

**Status: unapproved.** Same four tortoises as `../initial_attempt_claude`, which is unchanged. This pass answers the note that
the first version felt "higher resolution" than the Mantis. Camera, pixel density and shell profiles are the same.

- No growth rings, skin scales or neck wrinkles. One plain light centre per plate; quiet seams on the rim.
- Light is averaged over each pixel's neighbours on the same plate or limb before the five-band cut, for broad clean tones.
- One shell ramp, one skin ramp, claws and eye: 15 colours in place of 28-31.
- Head 16% larger, larger eyes, three big claws per foot in place of four small ones. Hind knees tucked slightly.

Run: `python generate.py`, `python tests/test_tortoise.py`, `python build_boards.py` (needs `../../mantis` and `../initial_attempt_claude`).
