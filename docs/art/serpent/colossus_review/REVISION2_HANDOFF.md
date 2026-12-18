# Great Serpent — review 2: natural hides, cobra, fixed eye pair
Status: owner-approved Ancient Colossus E and restrained slither retained. This is a local, procedural review checkpoint, not an approval for deployment. No GitHub changes or pushes. No Mantis or Tortoise changes. The earlier Library checkpoint Great_Serpent_Complete_Catalog_Review.zip and original reference/ files preserve the pre-revision catalog.

## Changes requested by owner
- Retire Thousand Eye (thousand_eye) as an active material/mark and the body eye overlays. Preserve the legacy IDs and source as historical reference; old serialized look dictionaries map the retired material to natural and drop retired overlays/marks.
- Retire the eye-number modifier entirely. Exactly two eyes on all heads. Old eye count is read for compatibility only and normalized to eyes_2; not a CLI or active generation option. Retain the earlier twelve eye styles and add eight procedural iris/pupil styles: Ringed Amber, Starburst, Spiral, Hourglass, Cross Pupil, Bloodshot, Eclipse and Opal. Spiral orientation is keyed by frame, not a screen-space decal. Both eyes share a style and are shaded in 3D.
- Cobra: same Colossus lower body, radius profile, and length; altered upper neck in stationary/attack poses to support a thin bilateral hood with shaped shoulders and taper below the head. Neck morphology returns to the approved extended slither shape, hood folds while moving. Hood is real SDF geometry; spectacle markings are attached to the actual rear hood/neck coordinates.
- Add eight species-inspired natural materials with body-coordinate scale patterns and belly shading: Eastern Diamondback, Gaboon Viper, Ball Python, Harlequin Coral Snake, California Kingsnake, Green Tree Python, Northern Copperhead, Indian Spectacled Cobra. These are stylized hides for the Great Serpent, not exact biological species replicas, and can combine with other head styles. Aside from the cobra demonstration, the hide review uses the identical default anatomy so the material itself is comparable. Existing supernatural materials other than Thousand Eye are retained.

## Reproduce
Use the environment instructions in CATALOG_HANDOFF.md; its old catalog description is historical and superseded by this document. No changes to original reference/ generator files or foundations/movement code. NumPy, SciPy, Pillow and C compiler on Linux; existing Windows DLL included under reference/.
    python validate_catalog.py
    python natural_cobra_eye_review.py
    python serpent_catalog.py --head cobra --material snake_spectacled_cobra --eye-style ringed --facing battle --out cobra_preview
    python serpent_catalog.py --head cobra --material snake_ball_python --eye-style spiral --anim move --all-frames --facing left --out cobra_move
    python export_sprite_atlas.py --look example_look.json --out atlas --workers 6

Review files in revision2/ include native 1.4 model pixels/unit battle board, 2x enlarged native battle/side, cobra four views, front/rear spectacled markings, native movement GIFs at 10 FPS, side/battle eye closeups (independently raytraced 7px/unit) and actual native eye pixels enlarged nearest-neighbor. Cobra bite/crush raw review frames are also included. Native eye detail can simplify to only a few visible pixels; do not mistake high-res raytraces for final in-game resolution.

## Validation
61 new full-sprite review cases passed image bounds, two-eyes and arc-length checks; max measured nominal arc discrepancy 0.169 model units. Eight eye styles independently shaded from actual SDF captures at both scales and angles (32 images). All 20 eye styles and 155 legacy IDs checked; default non-cobra rest geometry and all eight movement poses exactly match approved source. Cobra lower-body coordinates before upper neck and radius profile unchanged across every animation. Source-level test only; no live Godot integration or playtest. The legacy game look randomizer/layer registry has not been edited remotely. The new exporter and conversion pipeline are standalone, and must still be integrated and reviewed before replacing runtime assets.

## Source guide
serpent_catalog.py — current active catalog, SDF anatomy and paint.
natural_hides.py — new natural material patterns and palettes.
unique_eyes.py — new fixed-pair iris patterns.
natural_cobra_eye_review.py — reproducible review boards, raw and validation.
catalog_manifest.json — legacy IDs and active replacements.
validate_catalog.py — regression checks.
reference/ — unchanged legacy serpent catalog, original C raymarch source and sample assets.
CATALOG_HANDOFF.md — historical, pre-revision handoff.

Do not push without user approval. Keep the older checkpoint and published legacy artifacts.
