# Great Serpent — Ancient Colossus catalog migration
## Status
The owner approved Ancient Colossus (E), and the restrained slither review 02. Both original checkpoint sources and review images are retained. This package replaces the *foundational anatomy for newly generated previews*, not any checked-in game sprite or other creature. No GitHub changes or pushes were made. The original serpent generator, palette registry, legacy sheet and selected old layer samples are preserved unchanged under reference/.

## Scope
- 155 legacy layer IDs explicitly mapped in catalog_manifest.json. No legacy design concept removed.
- All four head profiles: blunt (approved rest), viper (wider cheeks), cobra (continuous swept hood), whip (longer narrow muzzle).
- One/two/three/six eye counts, 12 styles, single horn, twin swept horns, dorsal spines, tongue, opened hinged jaw and fangs.
- All 13 original pattern functions: 4 belly, 5 stripes, 4 spots.
- All 21 existing aspect palettes (+ neutral approved review); 16 special-material rules from the original sheet, seven surfaces, their crack fills, seven painted overlays, seven attached solid/air overlay IDs.
- Four animations: idle 6 at 5 FPS; move 8 at 10 FPS (approved restrained cycle); bite and crush 6 each at 12 FPS. Orthographic 24° pitch; battle -25°, side -90°, gameplay directions down 0°, left -90°, right +90°, up 180°. 1.4 model pixels/unit. All looks share one articulated SDF spine, with texture coordinates attached to arc length and to the skull, not the screen.
- Each render has RGBA plus emission and (per identical geometry in review) normal maps. No diffusion, images from previous assets, or generated illustrations used as creature pixels. The neutral foundation screenshot matches the approved rest pixels in both views after translating the common canvas pivot, and all move poses are compared to the approved movement source.

## Reproduce
Python 3.10+ with NumPy, SciPy, Pillow. Original reference/raymarch.c and reference/sdf3d.py are the established Mantis SDF C raymarcher and camera. On Unix, GCC builds raymarch.so from source automatically. On Windows the included checkpoint DLL or its original build script is used. The only edit to foundations.py after the checkpoint is a platform check for loading Linux .so instead of Windows .dll.

    python validate_catalog.py
    python serpent_catalog.py --head viper --material stone --mark burning --horn horns --spines --pattern stripes_diamond --anim move --all-frames --facing battle --out my_serpent
    python catalog_review.py --workers 6
    python export_sprite_atlas.py --look example_look.json --out atlas --workers 6

The standalone exporter accepts the resolved look dictionary shape previously emitted by beast_look.gd (see example_look.json). The source supports all defined animation frames and facings. It outputs a full composited sprite sheet, matching emission and normal atlas, and JSON with per-row frame count, FPS, shared 500x288 cell, pivot 250,160 and look contents. The much wider cell allows the entire extended slither while retaining native gameplay pixel scale. Export battle in addition to the four game directions with --battle.

## Review and validation
catalog_review/validation.json lists rendered examples, their exact spec, material plan, bounds, visible SDF-owner pixel counts, arc-length error, and traced normal ownership. In each gallery the crop is fixed per view, with nearest-neighbor enlargement only. Review examples are not every possible Cartesian combination. No live Godot playtest was performed; the new full-look atlas output must be wired into the runtime and its pivot/collision/render bounds reviewed before deployment. The old 176x112 indexed layer renderer cannot simply load a 500x288 precomposited atlas as a drop-in replacement. The selected legacy assets remain untouched, as do Mantis and Tortoise. Keep original assets and source available and do not push unapproved artwork.

## Completed review measurements
181 catalog render cases passed frame bounds and arc-length assertions. Max measured discrepancy from nominal arc length: 0.169 model units (under 0.05%). The neutral idle pixel comparison was exact for both approved views. Sixteen more actual renders comprise the full Stone + Burning slither (eight battle, eight side). A six-frame composited idle battle atlas using the resolved game-look adapter was actually exported and checked, with matching normal/emission images; full four-direction multi-animation export remains available in source but wasn't run end-to-end in this review.
