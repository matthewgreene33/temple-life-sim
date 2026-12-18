# Great Tortoise — minor shell accessories, review 31
2026-12-18 — Finalized for this art checkpoint; Matthew authorized pushing the completed work.
Base: approved shell accessory commit 77c5c8732ab8ee7483e6cee6b480a15947732746; facial accessory review 30 included in the completed checkpoint. Matthew requested separate smaller shell accessories (especially moss) and neck accessories; start with the minor shell slot.

## Finalized catalog
- Velvet Moss: irregular forest-green shell-local colonization plus low SDF tufts.
- Silver Lichen: weathered, clustered rosettes in the actual shell surface pigment; intentionally flat.
- Creeping Ivy: little conforming SDF vines and leaf lobes, surface sampled, broken paths avoid major accessories.
- Wildflower Patches: low SDF stems, leaves, pink/violet blooms and golden centers.
- Shelf Fungi: small layered bracket caps, not the large central Mushroom Colony.
- Gem Inclusions: scattered shallow faceted ruby/jade/sapphire deposits, partially embedded in shell; fixed demo palette.
- Golden Mineral Veins: gold accents in selected scute grooves, with a procedural mineral path fallback for smooth shells; intentionally a flat material detail.
Default none. Independent major and minor slots; one minor at a time for now. The implementation does not yet expose color or density selection or the combinations in gameplay.

## Geometry and material
tortoise/minor_shell.py ray-samples final shell SDF, then samples gradients for oriented local normals. Minor geometry has unique owner and finish tags, avoids areas occupied by previous major accessory at root positions and follows rigid body frame during the walk. Pigments are model-local surface shading, not pasted 2D assets. No change to C engine. No modifications to approved base, shell profiles, existing major accessories or existing head/face layer. build accepts minor_shell_accessory and CLI --minor-shell-accessory. Optional per-minor material/colors should follow later; facial color/material expansion and neck accessory layer remain future art reviews.

## Tests
Reproduce via OMP_NUM_THREADS=1 python minor_review31.py and OMP_NUM_THREADS=1 python validate_minor31.py. Primary gallery with bare baseline (eight choices in battle and side), seven combined major/minor builds across alternate shell/chute patterns and materials (both views); 30 renders total. Validation samples all ten profiles and nine active chute patterns through paired coverage, each of the seven minor designs, and seven major/minor pairings. Root distance <0.07 where applicable; rigid movement at sampled walk pose; earlier approved volcano render with no minor accessory unchanged. This is not exhaustive combinatorial clipping/clearance or continuous animation testing, and does not implement contact/damage behavior, flexible vines or runtime game integration. A missing visible minor piece behind a larger accessory is expected occlusion. Review 31 closed for current art scope; next active species is Serpent.
