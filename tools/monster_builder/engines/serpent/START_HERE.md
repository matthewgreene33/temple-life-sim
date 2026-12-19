# Latest review: Ruby material refinement

Matthew liked the tri-gem Bastion but said the body did not exactly look like Ruby. Recovered actual Mantis Ruby source from Temple_Sim_Creature_Engine.zip, engines/mantis/mantis/materials.py, including its indexed palette and exact cell/reflection slot function. Applied it as the current Ruby implementation in gemstone_materials.py, preserving Sapphire, Jade and every other material. The alternative Deep Crimson Ruby study uses a redder palette and rare sheen; it is review-only and NOT a new permanent material ID. See ruby_review/REVIEW_STATUS.md. **APPROVED AND LOCKED: B, the original Mantis Ruby.** Matthew selected B for looking most gem-like; do not deepen the red at the expense of crystal reflections. C is archived only, not a separate selectable finish unless requested. All Serpent anatomy and approved animation are unchanged. Actual SDF inline review only; no diffusion or runtime changes.

---

# Latest review: Ruby/Sapphire gemstone material port

Matthew asked whether the Serpent's material pass was complete, and proposed Gilded Bastion with a Ruby body, Sapphire back plates and Jade tail tip. The prior roster had 29 choices (including eight natural hides and existing Jade); Ruby/Sapphire were missing. These two new material IDs are now supported using the Great Tortoise's actual facet shader and palettes adapted to the Serpent's posed anatomical coordinates, with original Jade retained. See gemstone_review/REVIEW_STATUS.md and gemstone_review/tri_gem_bastion.json. All anatomy, body accessories and idle/bite/slither are previously approved and unchanged. The new gemstone surface look is pending owner review. Full cross-creature material catalog remains incomplete. No game integration or GitHub push; use actual SDF previews inline.

---

# Latest review: shared full-body bite and idle

Matthew approved the four body accessory designs ("This is all awesome stuff. I really love these", specifically River Dragon and Gilded Bastion). He then noted that the attack still looked like only the neck moved and asked about idle. The new shared length-preserving spine animation is in `serpent_motion.py` and composed after the approved neck rest in `serpent_catalog.py`. Idle is now 10 frames at 7 FPS, bite 8 at 12 FPS; all skulls/neck types move the rear and front coils, and all accessories follow the posed body. Rest frame, established movement and crush remain exact. **Both new animations are APPROVED and LOCKED.** Matthew: "Finally, the bite looks good" and "I think it looks great" (idle). Do not revise either without a new request. Read `full_body_motion_review/REVIEW_STATUS.md` before continuing; prior animation counts and exact motion expectations are historical. Actual engine render previews inline mandatory. No diffusion. No runtime replacement or GitHub push.

---

# Latest review: optional body silhouette layer

Matthew approved all seven tail-tip designs ("Yeah, I like these and they’re good") and expressed interest in independent material overrides, which are already supported. He requested more distinct serpents, acknowledging their mostly tubular anatomy. The four optional spine-mounted body accessories are approved: Imperial Lamellar, River Dragon Sail, Razorback Blades, Abyssal Frills. The prior approved anatomy, Cobra head/hood, bare poses, tail tips and motion are unchanged. Read `body_accessory_review/REVIEW_STATUS.md` for current source, test evidence, rendering and limitations. Earlier pending statuses in this document are historical. Show actual SDF enlarged battle/side and native scale inline. No diffusion. Do not push or replace runtime assets without instruction.

---

# Latest review: independent tail-tip accessory layer

The owner explicitly approved the continuous Cobra head AND hooded neck after the smooth cervical curve pass. These are LOCKED. The new seven tail-tip designs are currently pending visual approval; see `tail_tip_review/REVIEW_STATUS.md`. Bare tail remains exactly as approved. Use actual SDF previews inline, no diffusion.

# Latest review: continuous cobra cervical curve

Cobra head explicitly approved and locked by Matthew. The smooth-neck revision is pending visual approval. See `hood_fairing_review/REVIEW_STATUS.md`. Exact previous module retained. Inline actual SDF images are mandatory. No diffusion.

# CURRENT CHECKPOINT UPDATE — Naturally curved dorsal cobra hood

Matthew noted the cobra's hood/neck looked detached from the Colossus body, and asked that it arise from the back of the neck and curve around. The new source in `serpent_catalog.py` and review in `hood_curve_review/` use real cobra anatomy references, a relaxed cervical arc, gradual taper, and curved dorsal-offset membrane wings. The head is still independent. The plain neck, all skull shapes, lower trunk, segment lengths and slither spine remain exact; the bite retains the prior body-driven action but bends the new neck. The hood revision needs visual approval. Start with `hood_curve_review/REVIEW_STATUS.md`; the new validator is `hood_curve_review/validate_review.py`. Do not use historical outputs as current or run previous exact-hood preservation assertions against this deliberately revised hood. No GitHub push or runtime integration. Always show actual inline SDF renders and GIFs; no ImageGen.

---

# CURRENT CHECKPOINT UPDATE — Independent head and neck layers

The cobra face and power strike have been approved by Matthew ("Much better"). He then emphasized modular skulls that swap without getting too far into the neck. The actual independent neck implementation is in `serpent_catalog.py` and `neck_swap_review/`. See `neck_swap_review/REVIEW_STATUS.md` first. All 104 prior scenes are exactly preserved; 208 new head/neck animation cases pass. The default hooded cobra battle and side images are pixel-identical. The head/neck cross-fit review still needs visual approval. Use `python neck_swap_review/make_previews.py --out /workspace` for the proven in-chat enlarged and native comparisons. No Godot or GitHub changes; no Chimera work. Preserve approved anatomy/motion and current source.

---

# CURRENT CHECKPOINT UPDATE — Cobra side silhouette and power strike
The owner has confirmed that the in-chat previews in the previous handoff **are working**. He liked the overall cobra but specifically asked for a cleaner side profile and a bite that moves more of the body. Latest working source is now `serpent_catalog.py`. See `cobra_body_strike_review/REVIEW_STATUS.md`. New profile/strike are pending visual approval. Do not confuse old `cobra_face_review/` output with current output. Review actual native and enlarged renders/GIFs from `cobra_body_strike_review/`; use `python cobra_body_strike_review/make_previews.py --out /workspace` for the same inline presentation. Run `python validate_catalog.py` and `python cobra_body_strike_review/validate_review.py` for the new baseline; preserve old source/outputs separately. No runtime integration or GitHub push performed for this new review. All other restrictions and approved foundation/movement from the following historical handoff still apply.

---

# Great Serpent — READ FIRST: continuation handoff

**Updated:** December 18, 2026.  
**Project:** Temple Life Sim / Great Serpent procedural art.  
**Repository:** https://github.com/matthewgreene33/temple-life-sim  
**Working branch:** `claude/great-tortoise`. Review source is isolated under `docs/art/serpent/colossus_review/`; the legacy generator and live game sprites remain untouched.  
**Owner:** Matthew Greene. **Continue from this checkpoint, not the original five-foundation prompt.**

## NON-NEGOTIABLE: SHOW THE ACTUAL ART INLINE IN THE CHAT

**Inline visual display is mandatory, not a convenience or optional extra.** Matthew has repeatedly and explicitly requested that the actual creature images and animations appear directly inside the chat. He is frustrated by previous responses which supplied ZIPs, saved files, download links, or Markdown image syntax that did not actually display on his side.

1. Every art review must show the actual procedural SDF PNG/GIF in the conversation itself, before requesting approval. A link, filename, file card, text description, ZIP attachment, or tool output visible only to the assistant **does not count**.
2. Use the available in-conversation embedded preview capability. The supplied `inline_sdf_preview.py` can create a self-contained image/animation preview from exact rendered PNG/GIF bytes; it never redraws the creature. Display that preview in the response, not as a downloadable HTML file. The previous session created and returned a self-contained preview with all five cobra angles and a bite GIF; the owner's client-side display was not confirmed. **Confirm that Matthew can actually see the result before moving on.** If inline preview is unavailable or fails, stop the art work, diagnose the delivery route, and explain the blocker; do not keep sending the same ineffective links or claim the user has seen art.
3. Every variant review: enlarged **battle yaw -25°** and **side -90°**, plus native gameplay-size comparison. When asked for all views, use front/down 0°, left -90°, right +90°, rear/up 180°, and battle -25°; preserve the same pose and scale. When reviewing animations, embed the actual looping GIF (or equivalent real playback), not a static frame as a substitute. Source/archive downloads may accompany the inline previews but are not a substitute.
4. Only real procedural 3D SDF engine output. **NO diffusion, NO ImageGen, NO AI illustration, NO fake or hand-painted substitute.** Composition, labeling, cropping transparent padding and nearest-neighbor display enlargement are permitted; do not invent creature pixels. Clearly distinguish native pixels enlarged 2×/3× from independent high-resolution SDF closeups. Do not confuse -25° battle with front 0°.
5. Preserve the established SDF generation system, approved Mantis and Tortoise source, and legacy Serpent design ideas/assets. Do not edit approved donors or overwrite live assets. Do not publish unapproved renders or deploy experimental source. Matthew asked to push this handoff and reproducible review source to GitHub; this is not blanket visual approval or approval to replace runtime art.

## Where work stopped

| Item | Status / direction |
|---|---|
| Foundation | **APPROVED: E – Ancient Colossus.** Retain the massive, muscular, tapered asymmetric coiled resting stance. It is the stationary pose, not the travel pose. Do not choose a new foundation. |
| Slithering | **APPROVED: restrained movement review 02.** The original movement swayed too much; head should stay relatively steady while the body slithers. Preserve approved `slither_review02.py` and its motion, do not simply translate the stationary coil. |
| Catalog migration | Local procedural implementation supports all four established head concepts (blunt, viper, cobra, whip), horns, mouth/fangs/tongue, spines, patterns and primary/secondary materials on Colossus. Visual polish remains; not all combinations independently approved. |
| Cobra | Current focus. Hood was rebuilt as true bilateral thin rib membrane on raised neck, folds during slither, and has species-specific rear spectacle mark. First round skull looked too round/friendly. Latest pass widened and lengthened the head, flattened the maxilla, added sloped brow ridges, smaller lateral eyes, thinner hinged jaw and smaller nostrils. **Awaiting visual approval**; far-side eye still protrudes in side view and the head could still be more threatening. |
| Eyes | **Exactly two eyes.** Owner retired eye-number modifier entirely, and retired Thousand Eye material. Legacy IDs preserved only for migration; do not reintroduce them as options. Original 12 eye styles plus 8 distinct procedural styles: Ringed Amber, Starburst, Spiral, Hourglass, Cross Pupil, Bloodshot, Eclipse, Opal. |
| Natural hides | Eight species-inspired materials: Eastern Diamondback, Gaboon Viper, Ball Python, Harlequin Coral Snake, California Kingsnake, Green Tree Python, Northern Copperhead, Indian Spectacled Cobra. Computed in model-space; materials can mix with supernatural looks. |
| Ink | Owner disliked the charcoal/matte Ink appearance. Ported approved Mantis wet Living Ink B palette and exact reflection/specular function, plus gravity drips, droplet ellipsoids and pools adapted to snake head/hood/neck/body. Primary and secondary Ink coating supported. Darkness/Mist remain smoke-based. Review pending; no new visual approval claimed. |
| Chimera | **PAUSED.** Optional rig and donor source retained, off by default. Real Mantis scythes and true Triceratops Sentinel / Mantis head donors demonstrated. Forward/upright scythe fit was rejected: snake's asymmetry makes mirrored limb positions difficult. Do not work on Chimeras now. No Godot mode implementation. |
| Runtime | Standalone procedural exporter exists, including normals, emission and owner/socket data. No Godot integration/playtest of the new system. Old art and game look code remain active. |

## Source and checkpoints

The portable ZIP includes the latest complete generator, prior source snapshots, review renders (including the approved foundation and movement previews), material and eye source, the optional Chimera experiment, and reproducible review/test scripts. Use `serpent/START_HERE.md` inside the archive. The same current source is in the GitHub review directory; unapproved review images remain in the private checkpoint, not in the live repository. Previous documented reviews are historical if they contradict this handoff.

| File | Purpose |
|---|---|
| `foundations.py`, `slither_review02.py` | Exact approved E geometry and restrained movement. Do not change casually. |
| `serpent_catalog.py` | Active composed SDF model, anatomy, pose, material shader, exporter-compatible look adapter. Current cobra head revision here. |
| `reference/` | Unaltered original Serpent script, material palette/legacy layer manifest, Mantis C SDF/camera sources, legacy layer samples. |
| `catalog_manifest.json`, `legacy_shaders.py`, `natural_hides.py`, `unique_eyes.py`, `living_ink.py` | Legacy mapping and active materials, patterns, new iris styles, Mantis-derived Ink. |
| `cobra_face_review/previous_catalog.py` | Byte snapshot of prior catalog before the latest face revision; comparison only. |
| `cobra_face_review/render_review.py` / `validate_review.py` | Rebuild current cobra all views, native and old/new high-resolution comparisons, and bite GIF. Verify exact prior body/hood in every pose. |
| `inline_sdf_preview.py` | Reusable helper to embed real SDF PNG/GIF pixels in a self-contained conversation preview. This solves delivery only, never renders a new creature. |
| `chimera_rig.py`, `donor_sources/`, `chimera_review/`, `chimera_forward_review/` | Archived optional attachment experiment. Unapproved; keep disabled. |
| `validate_catalog.py`, `export_sprite_atlas.py`, `example_look.json` | Source regression tests, full-look atlas export, original-game-format look adapter. |
| `CATALOG_HANDOFF.md`, `REVISION2_HANDOFF.md`, `INK_HANDOFF.md`, `CHIMERA_HANDOFF.md`, `COBRA_FACE_HANDOFF.md` | Detailed historical decisions/provenance. This new handoff takes precedence. |

Latest private checkpoint: `Great_Serpent_Cobra_Face_Review_Checkpoint.zip`. New full handoff: `Great_Serpent_Handoff_2026-12-18.zip`. All previous review versions are retained. Earlier raw/output folders show historical revisions, not necessarily current head art.

## Reproduce and verify

Requires Python 3.10+ with NumPy, SciPy, Pillow and a C compiler. Unix build of original `reference/raymarch.c` is automatic when the shared library is missing; Windows DLL is included in the portable checkpoint (or build from unchanged C source). On Unix use GCC. From the `serpent/` directory (or GitHub `docs/art/serpent/colossus_review/`):

```bash
python -m pip install -r requirements.txt
python validate_catalog.py
python cobra_face_review/validate_review.py
python cobra_face_review/render_review.py
python serpent_catalog.py --head cobra --material snake_spectacled_cobra --eyes slit --facing battle --out cobra_preview
python serpent_catalog.py --head cobra --material ink --horn horns --spines --anim bite --all-frames --facing battle --out ink_cobra
python export_sprite_atlas.py --look example_look.json --out atlas --workers 6
```

For inline display, make a preview from completed render files (not just links):

```bash
python inline_sdf_preview.py \
  --item 'Battle and front' cobra_face_review/Great_Cobra_Revised_Battle_Front.png \
  --item 'Native size' cobra_face_review/Great_Cobra_Revised_Native.png \
  --item 'Bite' cobra_face_review/Great_Cobra_Revised_Strike.gif \
  --out /workspace/cobra-preview.html
```

Use the conversation's supported in-chat preview delivery capability for that generated fragment. Do not simply send `/workspace/cobra-preview.html` as a hyperlink. If the preview grows above 1 MB, split it into separate visible previews. Preserve original pixels and GIF timings. Confirm the viewer can see it, ask for visual feedback only after delivery.

**Validation:** Existing catalog tests pass; exact base and all 8 approved non-cobra move poses retained; 155 legacy layer IDs archived; 20 supported eye styles; 8 natural hides; old retired eye/material looks normalized; Ink primary/secondary and old look normalization; 52 attachment poses structurally valid (not art-approved). Additional regression compared the current and previous cobra spine and packed body/hood SDF primitives across all **26** idle, move, bite and crush frames: exact match. The revised cobra is visibly rendered in all five views and six bite frames; it is not a finished or approved face yet. Camera is 24° pitch, 1.4 native px/model unit, 500×288 atlas cell, pivot 250,160. Actual high-res head details use 7 px/unit; not gameplay resolution.

## Next session: what to do first

1. Read this handoff, the current source and the latest review; check out the specified branch or extract the ZIP. Run the two validation scripts. Do not restart the five-base exploration.
2. Immediately display the latest cobra, at minimum enlarged battle/front, enlarged side/rear, native scale and actual bite GIF **inline**. Do not send another link-only response. Ask Matthew whether the skull and eyes read as aggressive enough **only after he can see it**.
3. If the cobra still looks soft, reduce protrusion of the far eye while keeping the eyes readable at native pixels; sculpt a coherent cobra skull and strong but realistic brow without changing approved body, hood or motion. Keep previous version available. Review any changes from all directions and during a bite.
4. Once the cobra is approved, continue auditing and polishing the other existing serpent layer combinations, using recognizable natural materials alongside supernatural looks. Use visual review before treating a category as approved. Randomized tests should demonstrate whole creatures and attacks. Do not resume Chimera development unless Matthew explicitly asks.
5. Keep prior source/assets; no destructive edits or runtime replacement before owner approval and integration tests. Save complete source checkpoints and push only explicitly authorized review source or approved work. Do not publish unapproved rendered art.

## Copy/paste prompt for a new ChatGPT thread

> Continue Temple Life Sim's Great Serpent from the attached Great_Serpent_Handoff_2026-12-18.zip and the current START_HERE.md. Read the entire handoff and relevant source before changing anything. Ancient Colossus E and restrained slither movement are approved: do not regenerate the five foundations or alter them. All artwork must be actual procedural 3D SDF engine rendering, never diffusion or ImageGen. **MANDATORY: put the actual PNG images and animated GIFs directly inside this chat where I can see them. Links, ZIPs, filenames and inaccessible image previews are NOT acceptable substitutes.** Use the embedded in-conversation preview workflow and provided inline_sdf_preview.py. Show enlarged battle yaw -25°, enlarged side -90°, and native gameplay-scale comparisons; show all five angles when requested. First show the current cobra head/hood across those views and bite animation, with no Chimera attachments; its revised skull still needs visual approval. Then help polish the established Serpent layers and natural/supernatural materials. Retire Thousand Eye and the eye-count modifier; retain exactly two individually styled eyes. Use the Mantis Living Ink B wet shine and dripping effects. Chimera is paused, keep its source disabled and do not work on it. Preserve approved Mantis/Tortoise and legacy Serpent source/art. Do not push unapproved rendered art or alter live game assets. If you cannot actually display pictures in this chat, stop, resolve that problem, and do not continue art work until I can see the results.

## Latest review — supernatural heads (2026-12-19)
Read SUPERNATURAL_HEAD_REVIEW.md before continuing. The prior cobra head/hood, full-body bite and idle, and silhouette accessories are approved. The new four supernatural heads are only review candidates. Use supernatural_review/looks.json and the real SDF PNG renders in supernatural_review/raw for the next inline review; do not regress the approved baseline.

## Ossuary cleanup and stripe review (2026-12-19)
Read ossuary_cleanup_review/REVIEW_STATUS.md. The owner likes the supernatural heads; only Ossuary received a cleanup pass, awaiting feedback. Existing stripes (bands, dorsal, diamond, rings, zigzag) are selectable and independently palette-overridable. New review protocol: isolate the requested part/layer on the standard neutral base, no competing accessories or materials. Render actual SDF views inline (enlarged battle/side and native scale).

## APPROVED baseline and five random snakes — December 19, 2026
Matthew explicitly approved the Serpent work to date, including the supernatural heads and cleaned-up Ossuary. See APPROVAL_2026-12-19.md for the accepted baseline, known limitations, and review protocol. The independent first-draw random review is in random_five_review. Do not restart the foundations or regress the approved body, neck, heads, eyes, materials, accessories or motion. This checkpoint does not imply approval of the separate Chimera experiment or a live game integration.

## Generated-look quality guardrails (2026-12-19)
Use serpent_randomizer.py for all new random review draws. The archived random_five_review/generate.py is only for reproducing original unguarded diagnostics. Two observed crowding failures (Briarblood Crescent and Sapphire-Sting Viper) prompted a conservative primary motif + one secondary accent policy, palette compatibility rules, and horn/dorsal slot exclusions. See random_quality_review/README.md and serpent_random_quality.py. Manual authored builds remain unrestricted, and prior approved art remains unchanged. The Godot randomizer still requires integration of the policy.

## Open random pool and needs-improvement quarantine (2026-12-19)
The owner rejected v1 aesthetic restrictions. The active randomizer now independently rolls all remaining materials, accents and markings; retain only occupied horn/dorsal attachment-slot guards. Thicket primary and overlay, Vampire veins and automatic Vampire material eligibility are quarantined, NOT deleted. See needs_improvement/manifest.json, its preserved source snapshots and neutral-base references. Do not add them back to automatic rolls until the owner approves rework. The historical v1 rules are archived and all preceding looks remain reproducible. Current first-draw examples and validation: random_quarantine_review/README.md. No runtime or GitHub change requested.
