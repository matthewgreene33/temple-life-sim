# Great Serpent — optional Chimera attachment rig
Review checkpoint, not a runtime change. All approved Serpent foundational anatomy, legacy assets, Mantis and Tortoise source remain intact. No GitHub push.

## What was implemented
- Every generated Serpent model has stable optional sockets sampled from its posed arc length and transported cross-section. They do not add geometry unless requested.
- Body-relative arms/legs/wings/fins, tail and dorsal anchors, head mount and head child anchors (eyes, jaw, horn, crown, muzzle; Mantis also antennae).
- The arm shoulder bases follow the posed spine positions while orienting the Mantis arms upright relative to gravity and actual head yaw, with a slight outward flare. Actual Mantis classic geometry and donor idle arm articulation are preserved, scaled 1.18x to fit the Colossus. The current arms may be visually occluded from some views by the original serpentine neck; this is a first fit, not final art approval.
- Head replacement preserves body and neck, drops native skull, jaw, eyes and head-specific horns/fangs/tongue, instantiates genuine donor head geometry at the head mount, and repositions the child sockets.
- Source copies in donor_sources/ are read-only snapshots from claude/great-tortoise:
  - docs/art/mantis/restored/mantis/core/beast_mantis.py blob 711b274c2272399b81b4e96ed79a77237d62778b.
  - docs/art/tortoise/rim_finished/tortoise/heads.py blob 62dd0a5cd7f1d420d159809b03c4d57575ec6793.
  - docs/art/tortoise/rim_finished/tortoise/fantasy_heads.py (Triceratops Sentinel). Actual original build callbacks are invoked, not manually approximated.
- Triceratops head uses original head-local shapes and features, one uniform fitted scale 1.35x, with original jaw pivot transferred to Serpent neck frame.
- Mantis classic head and classic scythe arms and Triceratops head are supported donor IDs. Each socket may select its own material or inherit the Serpent primary hide. Independent donor material paint supports local surface and eyes, but donor-specific solid material overlays/effects other than the host's effects are not implemented yet.
- Old looks remain valid: missing chimera_attachments means no extras, default SDF anatomy and all existing animations unchanged. New optional look entries use {"socket":"arms_left","donor":"mantis_classic_scythe","material":"inherit","scale":1.0}. See chimera_review/chimera_runtime_look.json.
- Material inheritance applies base pigment and surface; head finishes are retained as horn/beak color if applicable, not all donor-specific material and wrinkle layers. New head children are positioned procedurally.
- Existing gameplay kind names arm/leg/head/wing/tail/fin/mouth/eye/horn are respected. See source scripts/beast_data.gd and scripts/beast.gd (_body_anchors). No actual Chimera gameplay mode found in reviewed branch: this is compatible in naming and look-adapter structure, not an implemented runtime feature. Socket registry reserved for future donor modules; legs, wings, fins and tail have anchors but do not yet have attached donor geometry or locomotion/IK. Head, arms and head children implemented; head swap and individual arm can be removed independently at generation time.
- Per-frame socket transforms and visible part-owner IDs are exported with the usual PNG/normal/emission atlas. New owner.png and sheet.json socket transforms prepare runtime severing/ownership and rendering adapters, not actual damage implementation. No Godot live playtest.

## Reproduce
    python validate_catalog.py
    python chimera_review/render_review.py
    python export_sprite_atlas.py --look chimera_review/chimera_runtime_look.json --out preview_atlas --only-anim idle --only-facing battle --workers 6

The randomized review roll uses seed 11207182510115538401. Triceratops head + classic scythes fixed as requested; material natural, Eclipse eyes, belly plates, ring stripes, blotched spots, no spines or marks; arms/head inherited the rolled body material. If producing different random rolls, remove the review JSON first. GIFs rendered at 7 FPS, nearest-neighbor 2x native pixels. Battle yaw -25°, side -90°, pitch 24°, world scale 1.4px/model unit.

Validated all 52 modeled animation/attachment poses (both head donors, all native animation frames), orthonormal transforms, exactly unchanged spine coordinates/radii, two visible eye primitive entries per donor, socket-root registration, legacy look compatibility, independent removal. Rendered 18 actual review sprites and two animated GIFs. Native and front/rear review sheets are also available. Donor limbs are tested in idle; all poses have structurally valid transforms, not yet visually cleared for moving/attacking Chimera variants or all pairings. 
Atlas smoke test: 6 idle battle cells exported successfully with sprite/normal/emission/owner textures, matching alpha and visible head/arm IDs; every frame has 23 socket transforms.

## Forward / upright scythe fit — follow-up review
User requested the Mantis arms farther forward and their folding motion more up/down instead of splaying outward and inward. The arm socket moved from arc .895 to .923; shoulder offset adjusted, local socket yaw reduced from 17° to 2° each side. The donor's articulated primitive positions are fitted in the host's near-sagittal plane (lateral coordinates scaled .38), with forward reach added to non-root points (6 model units before the 1.18x overall fit; vertical offset -1). This modifies the donor's *fitted* segment positions, not its archived source. The attachment root remains exactly registered to the posed socket. Original head, body, material, layers, and random roll unchanged; no default Serpent geometry changes. Some far-side arm occlusion remains, as expected for a paired appendage at oblique views.

Reproduce with `python chimera_forward_review/render_review.py` (same serialized random look, 6 actual SDF frames per angle, enlarged GIFs at 7 FPS; also two still sheets). Earlier `chimera_review` and `atlas_smoke_test` rendered outputs in this archive are historical, before this fit change. This source is a new review checkpoint only, not a Godot integration or GitHub push.
