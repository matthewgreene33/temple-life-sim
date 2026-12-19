# Temple Life Sim — creature material independence audit
Audited December 18, 2026 against `Temple_Sim_Creature_Engine_Shared_Ruby.zip` (the latest saved combined SDF engine checkpoint). This is a documentation-only commit: it does not publish or change the checkpoint's engine code, and the audit is not a claim that every change has been integrated into GitHub or Godot.

## Standing art direction — universal materials by default

**Going forward, make materials creature-independent whenever practical.** A material name should resolve to one canonical surface definition across the Great Mantis, Great Tortoise, Great Serpent and future beasts. Use the approved Mantis Ruby as the reference for canonical Ruby.

- Share palette, optical field, reflectance, emission and other material parameters in one common library. Do not reimplement a named material for each beast merely to fit its shape.
- Creature adapters supply model/rest-space coordinates, normals, lighting, surface ownership, masks, scale, and geometry-specific anchors; anatomy, wrinkles, scale patterns, scutes, claws, and effects remain independent of the material.
- All applicable material override slots should invoke the actual common material shader, not merely copy its palette. Preserve inheritance and allow different materials on different layers of the same creature.
- Natural animal pigmentation and approved specialty variants can remain distinct when their design calls for it. Do not silently merge distinct looks, lose approved art, or apply a material to an unsupported slot without review.
- Make paired actual SDF previews at battle angle, side angle and native gameplay scale before switching existing approved material looks. Keep prior source, record approval and run regression tests.
- Fix legacy divergences gradually. **Deferred work:** do not begin a broad material overhaul tonight; prioritize this rule when adding new materials or revisiting an existing one.



## Scope and counting
Active generator selections plus documented specialty overrides and recovered experiments. Mantis 36 non-retired primary IDs (24 approved, 11 study, explicit chitin); Tortoise 23 non-control material IDs across skin, shell/scute/rim, claws, tail; Serpent 30 aspects excluding neutral. Combined literal-ID union = 73, ignoring alias-only/gallery/specialty override IDs. These are renderer selections, not all individually art-approved or implemented in Godot. Names alone never prove shader identity. Geometry-attached effects and natural species pigments may remain dependent even if the surface shader is shared.

## Current shared and partially shared implementations
| Material family | Mantis ID | Tortoise ID | Serpent ID | Finding |
|---|---|---|---|---|
| Ruby | ruby | ruby | ruby | Canonical shared_materials/ruby.py. One palette/field. All approved comparison views pixel-identical in prior validation. Serpent horn/spine, secondary pattern/fill, and chimera paths still use palette assignment rather than the full Ruby optical field; audit and fix these separately. |
| Sapphire | sapphire, royal_sapphire | sapphire | sapphire | Tortoise/Serpent identical standard palette and closely related body optical formula; serpent spine coordinate wrap; Tortoise shell facets independent. Mantis palette(s) and optical field differ. |
| Jade | jade | jade | jade | Mantis nephrite field, Tortoise faceted gems, Serpent jade legacy inlay/surface. Three definitions. |
| Amethyst | amethyst | amethyst | — | Mantis indexed crystal, Tortoise gem shader. |
| Other gems | — | amber, aquamarine, garnet, topaz, obsidian | — | General-purpose candidates, not intrinsically Tortoise-specific. |
| Gold | gold, blade_gold | fixed accessory/gold vein colors only | golden | Mantis indexed reflections; Serpent legacy metal + gilt. |
| Silver | silver | fixed details only | — | Mantis indexed metal; candidate universal. |
| Bronze | bronze | fixed details only | bronze | Separate palettes and metal shading. |
| Steel | steel (blade override) | steel (tail only) | — | Separate ramps/reflectance; historical stainless steel shell not in active registry. |
| Brass | brass, brass_regent (hilt) | fixed accessory finishes only | — | Specialist Mantis ramps; candidate shared metals with distinct names. |
| Living Ink | living_ink | — | ink | Original seven-color palette, reflection terms and rivulet equation ported to Serpent; separate code and lighting inputs; geometry anchored differently. Good centralization candidate. |
| Shadows | heartless, living_darkness, hollow_night; darkness overlay | darkness (claw/tail only) | darkness | Distinct shadow looks, not interchangeable. Tortoise uses near-black violet foot/tail field without shadow volume. |
| Bone | living_bone | fixed fantasy head/parts | bone | Mantis skeletal anatomy, Serpent rib overlay/legacy bone surface. Share pigment/reflectance, keep skeleton geometry adapter. |
| Fire | living_flame, fire | historical Living Fire; Living Magma experiment | burning | Mantis stone-seam/living flame and flame geometry vs serpent burning. Living Magma separate from fire. |
| Living Magma | — | experiments/living_magma.py | — | Pure coordinate+light field already species-neutral; adapter not wired into live engine; documented Ember Vessel D approval. Preserve. |
| Ice | pure_ice, ice | — | frost | Distinct cellular pure ice vs gallery ice vs serpent legacy frost/icicles. |
| Stone | stone, stone_slab | lunar_stone, moon_terrain, moon_highlands | stone | Separate stone shaders. Lunar terrain shell coordinates reserve as adapter. |
| Living wood and plants | living_wood, blossoming_thicket, thicket alias | wood is natural wood turtle skin, not living wood; separate plant accessories | thicket | Different plant/bark/covering geometry. |
| Mist | mist | — | mist | Separate volume/overlay methods. |
| Thunder | thunder | — | thunder | Separate emission/spark methods. |
| Plague | plague | — | plague | Separate surface/boil implementations. |
| Vampire | vampire | — | vampire | Separate pigment/vein effects. |
| Ghost | ghost | — | ghost | Separate spectral/transparency methods. |
| Natural | natural, chitin, eight natural chitin IDs | native skin/shell pigments | natural, four native recolors, eight species hides | Preserve species anatomy-specific patterns and colors. Shared pigment helpers possible. |

## Exact active material inventories (not every entry individually approved)
### Great Mantis
Approved primary (24): natural, jade, gold, silver, bronze, ruby, sapphire, amethyst, heartless, living_darkness, living_ink, living_wood, blossoming_thicket, living_bone, grass_green, olive, dry_grass, woodland, dead_leaf, bark, lichen, orchid, hollow_night, royal_sapphire.
Study primary (11): stone, stone_slab, pure_ice, ice, living_flame, fire, thunder, mist, plague, ghost, vampire.
Additional explicit primary: chitin.
Retired: thousand_eyed, thousand_eyed_study; thousand_eyed overlay. Not randomizable.
Specialist indexed overrides: arm_chitin, pale_chitin, steel, brass, brass_regent, cord, blade_gold, blade_ruby. Preserved distinct named looks; not automatically canonical equivalents.
Other explicit alias/study IDs: thicket, living_bone_study, ink_gallery, darkness_gallery, bone_gallery, jade_gallery, gold_gallery, silver_gallery, bronze_gallery, ruby_gallery, sapphire_gallery, amethyst_gallery. Gallery palette keys also include anatomy/environment/effect sub-colors; these are not top-level hides.
Overlay IDs (excluding retired): frost, fire, thunder, thicket, blossom, mist, darkness, ink, plague, vampire, gilt, stone. Overlays are not independent primary materials.
Mantis natural chitin patterns rely on rest-space primitive/arm regions; retain species patterns as separately named pigment presets.

### Great Tortoise
Skin (16): night, reeves, coin, terrapin, wood, radiated, painted, ruby, sapphire, jade, amethyst, amber, aquamarine, garnet, topaz, obsidian.
Shell/scute/rim (19): moon_terrain, moon_highlands, lunar_stone, reeves, coin, box, terrapin, painted, spotted, radiated, ruby, sapphire, jade, amethyst, amber, aquamarine, garnet, topaz, obsidian.
Claw (10): ruby, sapphire, jade, amethyst, amber, aquamarine, garnet, topaz, obsidian, darkness.
Tail (23 material IDs + inherit control): night, reeves, coin, terrapin, wood, radiated, painted, ruby, sapphire, jade, amethyst, amber, aquamarine, garnet, topaz, obsidian, moon_terrain, moon_highlands, lunar_stone, box, spotted, darkness, steel.
Independent facial accessory overrides may inherit skin or select skin registry; shell accessory shell-finish parts inherit shell material. Minor growths/accessory fixed colors (e.g. metal, tree, mineral, flower) not counted as selectable body materials.
Native pigment IDs: night, reeves, coin, terrapin, wood, radiated, painted, box, spotted. Shell terrain IDs: moon_terrain, moon_highlands, lunar_stone. Moon tree is accessory, not material.
The handoff documents original experimental stainless steel and Living Fire source unavailable in the present checkpoint. Living Magma D source is preserved as a standalone species-neutral field, not active. Post-material archive filenames and review handoff inspected, no recovered original standalone fire/steel implementation established. Do not treat source-missing items as deleted or replace them with approximations.

### Great Serpent (30 active aspects + neutral control)
Natural/default palette variants: natural, natural_brown, natural_black, natural_red, natural_slate.
Species hides: snake_diamondback, snake_gaboon, snake_ball_python, snake_coral, snake_kingsnake, snake_tree_python, snake_copperhead, snake_spectacled_cobra.
Other aspects: darkness, vampire, jade, golden, burning, frost, bronze, stone, thicket, plague, mist, thunder, ink, bone, ghost, ruby, sapphire.
Retired: thousand_eye. Neutral control is not a separate material.
Tail tip and body accessories permit independent aspect selection, or inherit. Secondary marks may be tint patterns, fills, or overlays rather than full material shading. Horn/spine and some experimental chimera paths use palette-only assignments. This distinction matters for the universal material contract.

## Recommended next steps (not yet applied)
1. Sapphire comparison, then Jade and Amethyst. Use shared gemstone optics and canonical approved palettes; keep Royal Sapphire as distinct variant, not merged. Fix remaining Ruby palette-only paths after visual review.
2. Gold, Silver, Bronze, Steel and Brass. Compare actual common metal shader vs existing part finishes. Preserve named designs.
3. Port and centralize Living Ink's identical reflection field; anatomy-specific liquid anchors. Test Living Magma from existing pure function, not a recreated Living Fire. Recover original Living Fire/stainless sources before choosing a replacement.
4. Standardize common pigment and volume/effect interfaces for Stone, Ice, Darkness, Fire, Mist, Thunder, Bone, Plant, Plague, Vampire, Ghost. Keep distinct approved variants and separate geometry adapters.
5. Maintain species pigment presets independently from universal materials. Shell scutes, wrinkles, scales, wings, skeletal anatomy, eyes and accessory shapes are geometry/pattern layers, not material IDs.

## Sources in audited archive
- shared_materials/ruby.py; SHARED_RUBY_APPROVAL.md; tools/validate_shared_ruby.py.
- engines/mantis/mantis/generator.py (PRIMARY, OVERLAYS, part override dispatch), rules.py (approval/retirement), materials.py (INDEXED, ALIAS, slots), natural_chitin.py; legacy/mantis_living_ink.py.
- engines/tortoise/tortoise/materials.py (skins, shells, GEMS, claw_materials, tail_materials, material dispatch), accessory/face/fantasy-head/minor-shell paint modules; REVIEW_16_HANDOFF.md; experiments/living_magma.py.
- engines/serpent/serpent_catalog.py (ASPECTS, MATERIALS, material_plan, paint), gemstone_materials.py, living_ink.py, natural_hides.py, legacy_shaders.py, reference/palettes.py, INK_HANDOFF.md.
- Archive is the latest saved combined source; no live game build audit or full random combination sweep. No source modifications from this audit.
