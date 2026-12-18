# Great Serpent / Foundation review 01 — UNAPPROVED

Repository: `matthewgreene33/temple-life-sim`, handoff ref `claude/great-tortoise`. Read `docs/art/serpent/START_HERE.md` (blob `918e36b41026cbea06b48c4d7a74b55b11bf8f10`). The branch was 87 commits ahead of `claude/beast-layers` and not behind, and the compare showed no change to the legacy serpent generator or sprite sheet. No remote writes, no game asset replacements, no changes to Mantis/Tortoise.

## Reproduction

`python foundations.py` using Python 3.12, NumPy, SciPy and Pillow. `reference/raymarch.c` and `reference/sdf3d.py` are the approved Mantis raymarch/camera sources copied from `docs/art/mantis/restored/mantis/core/`, not a separate art engine. `foundations.py` adapts the packing/capture/palette approach used by the approved Mantis and Tortoise renderers. On Windows, `reference/build.bat` was used to compile the unmodified C file via local Visual Studio MSVC; the minimal header/link shim is for this machine's missing Windows SDK only. On a Unix-like system with GCC, the script builds the C file automatically. No diffusion or drawn substitution is used. Preview sprites are RGBA, 240x192, fixed pivot (120,138); orthographic 1.4 px/unit, 24° pitch, -25° battle and -90° side, 2x2 sample resolve, coverage 3/4, nearest-neighbor 3x comparisons. Texture is low-contrast model-space natural pigmented skin, not a selected fantasy pattern.

## Anatomy candidates

A heavy grounded constrictor, B upright sentinel, C uncoiled stalking S, D compact strike coil, E wide figure-eight colossus with elevated crossing. They are provisional review models, not approved catalog entries. Same wedge-like neutral face and palette; head scaling varies with anatomy. Arc-length resampled cubic 3D spine, taper, flattened elliptical cross-section and transported belly frame. All body, skull, jaw and eye primitives are depth-resolved together in one SDF scene. The jaw has a head-local hinge parameter, not yet a validated animation system. Any material/accessory/animation migration comes only after approval.

## Legacy catalog inventory (preserve identifiers)

`reference/sheet.json` is the actual existing catalog snapshot; the original generator and palette source are in `reference/beast_snake.py` and `reference/palettes.py`. The game's `beast_look.gd` selects randomized heads/patterns and palette styles, so there is no single hard-coded legacy default pose+trait combination. For scale only, the actual checked-in body, blunt head, plated belly and two slit eyes in natural palette are composited from idle frame 0 of the front (0°) and side (-90°) rows without resizing. The front baseline is clearly labeled differently from the -25° battle renders.

- Animations: `idle` (5 FPS), `move` (10), `bite` and `crush` (12), six frames each, four facings.
- Heads: `blunt`, `viper`, `cobra`, `whip`; retain as later concepts, not new geometry constraints.
- Parts: `horn`, `horns`, `mouth`, `spines`; eyes `eyes_1`, `eyes_2`, `eyes_3`, `eyes_6`. Game eye families: `slit`, `round`, `compound`, `socket`, `glow`, `fire`, `frost`, `thunder`, `mist`, `jade`, `ink`, `plague`.
- Belly: plates, plain, wide, checker; stripes: bands, dorsal, diamond, rings, zigzag; spots: blotch, dots, rosette, speckle. Full IDs in sheet.
- Surfaces: stone, bark, metal, ice, bone, jade, rot; each owns its surface and cracks. Materials: stone, thicket, golden, bronze, frost, bone, jade, plague, burning, darkness, ink, mist, thunder, vampire, ghost, thousand_eye. Body, solid, air and head overlays retained in the snapshot. Legacy mixing: dominant hide, all overlay contributions, first other material able to fill cracks, and pattern coloration for otherwise unrepresented words.
- `assets/tools/beast_materials.py` and `tools/monster_builder/animals.py` were not present at the specified handoff ref; the generator, sheet, palettes and game renderer are present and authoritative for this review. No replacements for the missing ref paths were written.

## Validation scope

Static outputs only. Native frame bounds are checked for clipping; the 3D arc spines, sample counts and bounds are recorded in `renders/validation.json`. Approximate nonlocal radius-sum separation is checked between arc samples >30 units apart; E has intentional vertically separated coil crossing (circular broad-phase overlap is less than one unit; flattened body cross-section gives clearance). Full collision, limb ownership and animation tests are deferred. The provisional eye and jaw treatments are solely for readability, not approval of those layers. Approval gate: choose/revise A–E in chat before porting anything further or pushing to GitHub.
