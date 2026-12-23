# Great Cat — 21-layer art checkpoint

This is an art-only SDF continuation of the reviewed Great Cat foundations. No game integration or Git branch changes were made.

## Preservation

- The source bundle contains untouched copies of the prior Ear Review (includes jaw and all 24-frame tiger locomotion source/frames) and the earlier Review 13 Replay, in `original_checkpoints/`. The original 57 MB Great Cat Polished Foundation Review 13 is still separately in the owner's saved files.
- The current constructor uses the original tiger SDF marcher, original 51 socket names, approved 24-frame gait, 36-degree movement view and -25-degree battle view (local camera +25).
- Original tiger native side/down/up images match the archived ear-round PNGs pixel for pixel: 0 changed pixels. The archived standing battle reference reproduced pixel-for-pixel before extension; the random gallery's Tiger control uses the established stalking battle pose. 
- The exact original approved shader is preserved for default Cat(), including the original tiger coat, stripe, face and tail fields. Baseline primitive values agree within floating point roundoff (<1e-12).
- Retimed walking GIFs from the previous checkpoint use all 24 frames at average 8 FPS (three second loop). New mixed leg sets preserve fixed segment lengths during walk, with a stable continuous backward elbow pole.
- The generator retains the GPU-first shader and original CPU marcher fallback; the cloud environment did not have the GPU runtime installed. The previews were rendered using genuine CPU SDF, with no generative images.

## Run
- Python 3.10+, NumPy, SciPy, Pillow, optional wgpu for GPU.
- Linux: `gcc -O3 -fPIC -shared reference/raymarch.c -o reference/raymarch.so -lm`
- Windows: original `reference/build.bat` and compiler setup from the archive. 
- `python cat_builder.py --seed 42 --views all --prefix newcat`
- `python cat_builder.py --config review/random_configs.json` is NOT a valid individual config; extract one named object, e.g. `python -c 'import json; d=json.load(open("review/random_configs.json")); json.dump(d["N01"],open("n01.json","w"))'`, then `python cat_builder.py --config n01.json --prefix n01`.
- `python review_all.py test render` runs geometry/cross-skull tests and replays the gallery configs.
- `python cached_material_preview.py` uses the actual SDF ray hits of the preserved tiger (material-only preview; Living Ink real geometry is previewed separately).
- `python parts_review.py` renders part-level comparisons for eyes/tails/mane/cheek/tuft/other accessories.
- `python gallery.py` constructs the visual board, not creature geometry.
- `python export_animation.py --name N04 --view down --motion walk` produces an 8 FPS 24-frame GIF (120/130ms alternating).
- The complete selectable catalog is in `catalog.py`; all base/pattern/finish material recipes in `materials.py`, universal Ruby imported unchanged from GitHub shared_materials/ruby.py. The new silver, jade, living magma etc are *cat-specific material studies*, not claims of exact other-beast materials.

## Layer options
All 21 are independent selectors. Species affinities merely seed defaults, not restrictions. Extra materials for mane and accessory finishes are optional independent settings. Foo Dog face pieces remain individually selectable (brows, whiskers, nose) as well as the entire set. All artwork is a candidate pending random-combination review. There is deliberately no separate material file for each color.

## Review
- `review/random_configs.json`: exact deterministic eight randomized creatures plus Tiger control.
- `review/validation.json`: individual layer options at idle, walk and roar, plus cross-skull jaw/ear checks.
- `review/render_validation.json`: four directional renderer checks for each gallery cat.
- `review/walk_chain_validation.json`: 24-frame fixed length verification on all five leg sets.
- `review/geometry_preview_validation.json`: sampled single-layer rendering checks.
- 21 selectors supported. This is not an exhaustive render of the astronomical combinatorial space. New material styles and fantasy shapes are review candidates and may need visual tuning in further random-cat passes.

## Refinement 01
- Russet remains active; Living Magma (cat study) retired from coat selection/randomization, retained for historical config replay. 20 selectable coats; 157 total options across the 21 selectors.
- `review/GITHUB_MATERIAL_INVENTORY.md`: verified GitHub source paths and remaining cross-creature materials. No new source-based material adapters installed yet.
- New part previews: individual unchanged standard tiger with one part swapped; `partside_*` shows profile views. Independent guardian bell's clasp now has a chest-rooted anchor; battle and profile render checks pass. Original full set unchanged.
- The renderer used CPU fallback (GPU runtime unavailable). Old random images and old coat sheets are historical reviews and may show the retired magma study; the catalog is authoritative.
