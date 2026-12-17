# Blade rim refinement — 2026-12-16

Art director selected B3 (Long radial spikes) and B4 (Swept saw teeth), requesting slightly increased thickness before review. The updated presets retain the original horizontal tooth profiles, with half-thickness 1.25 → 1.65 and 1.40 → 1.80 model units respectively. These are 32% and 28.6% thicker at the full-thickness part; edges still taper to 25% of the full thickness. Revised appearances are shown for review.

B6 (Razor disc) was retained as a developer-selected candidate at the art director's discretion: 26 longer swept teeth instead of 32, reduced band width, greater thickness, a 5.5-unit physical bevel, and bevel-specific tone selection based on the SDF surface's radial distance to the tooth edge and its lighting. No image painting or diffusion. The standard natural shell material is retained. B1, B2 and B5 remain archived candidates, not newly approved; their parameters were not changed. `originals/` preserves the prior three renders per revised profile and the previous full preset catalog.

All 9 revised battle/side/top renders passed canvas bounds and finite normals checks; neck margin 5, leg/tail margin 2. Four original blade battle renders were reproduced exactly with the previous presets. Full cross-shell, swept-pose, joint-intersection and accessory validation is outstanding. No spin animation or game integration. Not pushed to GitHub.

Reproduce the comparison: `OMP_NUM_THREADS=6 python review.py`.
