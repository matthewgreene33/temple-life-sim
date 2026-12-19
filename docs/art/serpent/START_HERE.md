# Great Serpent — approved and game-integrated

**Updated:** December 19, 2026. The approved Colossus SDF catalog is now integrated on main.

- [Live integration, layer inventory, runtime and Windows packaging](INTEGRATION.md)
- [Complete live SDF engine and current art handoff](../../../tools/monster_builder/engines/serpent/START_HERE.md)
- [Actual approved SDF preview gallery](approved_previews/README.md)
- [Universal materials policy](../UNIVERSAL_MATERIALS.md)

Use the live engine for new work. The notes below are the original pre-rebuild handoff, retained for context; do not treat its pre-approval status or older paths as current.

---

# Great Serpent — 3D SDF anatomy rebuild handoff

**Updated:** 2026-12-18  
**Status:** Ready to begin. The Serpent conversion has not yet started.  
**Repository:** [matthewgreene33/temple-life-sim](https://github.com/matthewgreene33/temple-life-sim)  
**Handoff branch:** `claude/great-tortoise`  
**Completed Tortoise source checkpoint:** [72b8963051e04b6f533b1747936529ceb1727802](https://github.com/matthewgreene33/temple-life-sim/commit/72b8963051e04b6f533b1747936529ceb1727802)

## 1. Matthew's current direction
The Great Tortoise art work is concluded for the present scope and committed. The next species is the Great Serpent.

The old Serpent is not the visual target that must be reproduced exactly. Matthew thinks it needs to look substantially better and is open to replacing the base anatomy. **Preserve the existing design ideas and procedural variation system, not necessarily their old geometry or sprites.** The existing layer system already defines the ideas we need: use it as an inventory and reference. Do not invent an unrelated second catalog, discard established variants, or blindly preserve the old silhouette.

The goal is a convincing, threatening serpent rendered from a unified 3D procedural SDF scene, using the same visual standards as the approved Mantis and Tortoise. Sprite output is still pixel art.

## 2. Where to begin in the repository
Inspect the actual files on the current relevant branch/commit before changing them. The original development reference is `claude/beast-layers`; confirm its differences against the current repository rather than assuming it is current.

| Path | Purpose |
| --- | --- |
| `docs/beast-layers.md` | Legacy Serpent layer architecture and rules for surfaces, cracks, fills, overlays and materials. |
| `assets/tools/beast_snake.py` | Existing Serpent generator: spine, poses, heads, attachment anchors, patterns, materials and animation tables. |
| `assets/tools/sdf3d.py` | Legacy SDF/camera/raymarch tools. The existing art already uses SDF to produce separate layered sprites; the change is to resolve the whole creature in one coherent scene. |
| `assets/tools/beast_materials.py`, `assets/tools/palettes.py` | Reusable material, surface, crack, overlay and palette systems. |
| `assets/generated/beasts/serpent/` | Existing generated layers and `sheet.json`; preserve as reference and fallback. |
| `tools/monster_builder/animals.py` | Current Serpent Monster Builder adapter stacks the layered sheets. |
| `scripts/render/beast_look.gd`, `scripts/beast_data.gd`, `scripts/beast.gd` | Game representation, rendering, procedural traits and combat part ownership. |
| `docs/art/mantis/restored/` | Approved unified Mantis renderer, anatomy, materials, presets and documentation. |
| `docs/art/tortoise/rim_finished/` | Approved Tortoise SDF renderer, module architecture and final Review 31 handoff. |

The previous branch was private; use the connected GitHub account or a permitted checkout. Do not assume uploaded ZIPs include the complete repository.

## 3. First task — five new foundational Serpents
Before porting accessories or materials, inventory the old catalog and reproduce the old default Serpent at its current native gameplay scale as a baseline. Then create a **separate, reversible prototype**, for example `docs/art/serpent/sdf/`. Do not overwrite the legacy sheets or established game model.

Use five substantially different silhouette candidates, with neutral, anatomically believable heads and the same neutral natural material for fair comparison. The following are suggested starting directions, not approved names or fixed specifications:

1. **Heavy Constrictor:** thick, muscular trunk, weighty grounded coils and a gradual tapered tail.
2. **Raised Sentinel:** pronounced elevated front body/neck and a strong striking posture; stable coil supporting it.
3. **Long Stalker:** noticeably longer proportions and a flowing elongated S-curve, without a bulky mound of coils.
4. **Compact Viper:** compact, tightly coiled, muscular strike-ready silhouette and a strongly defined neck.
5. **Ancient Colossus:** exceptionally substantial body and majestic broad posture; readable as a Great Beast rather than a small ordinary snake.

These are anatomy/pose candidates, not separate species or permanent body presets. Explore better silhouettes wherever needed. Keep all five free of horns, beards, ornaments, fantasy overlays and other accessories for this first review. Show a recognizable belly, tapered body, clear head silhouette, believable muscle and continuous curves. Avoid disconnected links, obvious tubular segments, flat stacked layers, a spherical head, awkward threading between coils, or a generic identical base recolored five times.

### Implementation expectations
- A continuous tapered spine representation with a stable local coordinate frame along the body, a coherent belly, and smooth transitions from neck to trunk to tail.
- Real posed 3D head volume and a physical jaw hinge. A future head layer, eyes, fangs and head attachments should share stable model-local coordinates.
- True depth and self-occlusion for coils; no camera-dependent painted shortcuts. Body, scales, relief, materials and effect ownership should remain consistent as the model rotates and moves.
- Keep an eye on gameplay scale and silhouette. Compare to the old sprite at native size and the established Beast render conventions; do not change creature scale simply to make enlarged previews prettier.
- Body arc length and articulated anchors should support later animation and battle damage. Do not implement damage or the full animation suite before the base anatomy is approved.

## 4. Review and display contract
- **Use actual procedural SDF engine renders. No diffusion, no ImageGen approximations, no AI-generated substitute assets.**
- Approved camera conventions: orthographic, native 1.4 px/unit, 24-degree pitch, **battle yaw -25°**, side yaw -90°. Verify the game camera and registration against the existing art. Front/rear views can be included when relevant.
- Show the five candidates in chat, enlarged battle view and enlarged side view, plus a separate native-scale sheet. Enlargement must use nearest-neighbor scaling of actual rendered pixels, not a higher-resolution repaint.
- Neutral material and consistent framing for comparison. Include legacy baseline if possible.
- Preserve hard pixel-art edges, coherent palette lighting, readable shading and appropriate detail.
- Ask Matthew to choose or revise the bases. Do not automatically approve five presets or proceed to the full catalog. Wait for anatomical sign-off. Do not push unapproved artwork.
- Source checkpoints and clear handoff notes are important. The user wants images visible directly in chat, not merely ZIP links; no need to send a ZIP for every individual variation.

## 5. After anatomy approval — port the established ideas
Inventory exact legacy identifiers, defaults and optional variants rather than guessing that the following broad categories are exhaustive. Keep an explicit legacy-to-new mapping; any retired design should be an approval decision. Reuse proven material behavior from Mantis, Tortoise and the existing Serpent.

Suggested review order:
1. Body profiles and posture options.
2. Head shapes, mouth/jaw/fang layer, eyes and head-specific attachment points.
3. Existing horns, spines, tail and other accessory ideas.
4. Body and belly patterns, scales, surface relief and skin materials; preserve the distinction between primary and secondary materials.
5. Existing hide surfaces, crack filler hierarchy, color patterns and material overlays, including effects that must follow and be owned by their part.
6. Pose/animation work: idle, slither/move, bite and crush, retaining the original categories and testing appropriate animation timing. Validate arc length, body-ground contact, planted coil motion, jaw articulation, depth ordering, tail follow-through and frame registration.
7. Battle-damage/severing design and integration, preserving part ownership. Keep existing game assets active until new runtime exports and Monster Builder integration are explicitly validated.

The legacy material mixing rules are valuable: one hide/surface, overlays from all appropriate material words, crack fillers determined by existing hierarchy, and patterns for additional material words. Preserve these semantic distinctions, modernizing how they are rendered rather than collapsing them into flat compositing.

## 6. What is complete and what is not
**Tortoise:** Completed current art scope; approved source committed through Review 31. Main shell accessories, eight facial accessories and seven minor-shell accessories are included. Validation passed 136 sampled head/accessory combinations and 77 sampled shell/chute/accessory combinations; 66 facial/minor-shell review renders were checked for frame clipping. Prior volcano rendering remained pixel-identical. Combat polish, gameplay integration and proposed neck/Rim/limb adornments and further material variations are deferred.

**Serpent:** Existing layered source and ideas are available. No new SDF foundation, approved new anatomy or migration has been implemented yet. Keep the Serpent prototype isolated until reviewed. Do not modify the finalized Mantis or Tortoise art to make it work.

## 7. Copy-paste prompt for the next ChatGPT or coding session

> Continue Temple Life Sim's Great Serpent art development. Read this handoff and the repository sources first. The old layered Serpent contains our existing design ideas, but the snake itself needs substantially better anatomy, and Matthew is open to a new base. Do not blindly recreate the existing geometry or rebuild material ideas from scratch. Preserve the old system as a reference. Build five genuinely different foundational serpent silhouettes using our real unified 3D SDF renderer, with consistent native gameplay scale and no accessories. Show actual enlarged battle (-25°) and side (-90°) views plus the native comparison in chat. Use the Mantis and completed Tortoise source as reference; no diffusion. Stop at the anatomy review for Matthew's approval before adding the established procedural layers or pushing any new art. Keep all legacy files intact and document the new source and tests.
