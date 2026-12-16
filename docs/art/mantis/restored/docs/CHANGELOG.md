# Changelog

**Update: Hammerhead eyes.** Their outer edges looked cut off. The eye keeps its full original size, is moved by 0.3 units and is rounded, and the head is drawn on whole pixels. Two bigger round sizes are stored as `eye_options` in `mantis/data/heads.json` and shown in `galleries/comparisons/hammerhead_eye_sizes.png`. This deliberately departs from the original board. The board's exact eye is kept as `eye_board` in `mantis/data/heads.json`.

**Update: Swirl eyes.** The first package guessed the swirl pixel by pixel, so it broke into specks on any head but Classic, including the Regent. An error in the comparison script also left Swirl out of the report. It is now the recovered curve, a two-armed spiral about the pupil axis. Wrong eye pixels on the Regent's four views fell from 88 to 16.

- Unified generator with one `Spec`: any body, head, jaw, antenna, scythe, eye, hide, overlay, pattern and accessory, in four facings and four animations.
- Recovered hides: gems, metals, Jade, slab Stone, Pure Ice, Living Flame, and the Fire and Frost seam treatments.
- Re-solved 9 heads, 9 jaws, 7 antennae and 8 scythes against the original boards. Saw teeth, Thorn spikes, Fork prongs, Antler tines and hilt wraps were rebuilt individually.
- 24 eye styles as 3D rules, plus the Duelist emerald, Regent amber and serpent eyes.
- Every effect is owned by the body part it is attached to, including mist and shadow. Removing the part removes the effect.
- C raymarcher with a NumPy fallback that gives identical pixels.
- Original source and archive left untouched.
