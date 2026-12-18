# Great Tortoise — accessory review 29 (approved)
2026-12-18. Actual procedural SDF review, no diffusion. Base: approved head checkpoint f0c9016f811e0dd2ff3996ef45bb3744a04079d6 on claude/great-tortoise, plus candidate review 28. Matthew approved all seven refined accessories on 2026-12-18.

## User directives
Remove Spirit Lanterns, Ruined Shrine, Bronze Bell, Traveler's Packs and Thunder Rod from the available accessories, not just previews. Keep and refine Volcano, Crystal Outcrop, Mushroom Colony, Lotus Garden, Fossil Ribcage, Coral Reef and Standing Stones; enlarge especially the ribcage and lotus; integrate into the carapace and check alternate shell profiles/chutes. Existing trees and bare-shell selection remain available.

## Implementation
- All seven accessory geometries use shape-aware SDF surface anchors on the actual shell and chute relief. Bases are embedded; no generic pedestal.
- Volcano: broad rock flanks along the shell, lava rim/rivulets; rock inherits shell base material. Crystal outcrop: large rooted cluster. Mushroom colony: broad caps, curved stalks, moss/shelf fungi. Lotus: wide aquatic garden in a localized shallow carve in the shell SDF, organic terrace shoreline, pads and blooms. Fossil ribs: five pairs of oversized swept arches wrapping the shell with raised vertebral ridge. Coral: rooted branching growth. Standing stones: organic shell-material crags.
- Added localized pond-shell fields to CShell and corresponding C struct in tortoise/core/raymarch.c plus supporting primitive. Only lotus changes shell SDF. Other accessories use surface anchoring.
- Accessory primitives rigidly follow body frame in walk. Proposed standalone random chooser is 40% bare, 5% existing tree, 55% new catalog; not an approved probability or linked to game's monster builder.

## Verification
- accessory_review29.py produces 78 final SDF views (seven accessories on five shell/chute pairings in battle and side, plus four volcano material variants in both views). No frame clipping according to metrics.json. Battle/side at native resolution, enlarged with nearest-neighbor.
- validate_accessory29.py checked 70 accessory/shell pairings across all ten current profiles and nine active chute patterns sampled pairwise, not a full Cartesian sweep. All sampled roots valid within 0.06 SDF units and primitives transported correctly at a sampled walk pose. Natural no-accessory loggerhead rendering matched prior Review 22 pixel-for-pixel. Final swept rib geometry revalidated on all ten shells; lotus water plane clears shell peaks on all ten sampled pairs.
- Full game integration, destruction/collision behavior and animation sequences not verified; water/lava static. Existing trees not redesigned. Further material combinations remain to check. The historical no-accessory regression assertion requires its earlier render (Review 22) in the adjacent directory.

## Resume
Read this document first, then tortoise/accessories.py, tortoise/shell.py, tortoise/core/raymarch.c, generate.py and accessory_review29.py. Render review sheets with the supplied script. Art approved; gameplay integration remains separate.
