> **Latest handoff:** Read [MANTIS_HANDOFF_2026-12-15.md](MANTIS_HANDOFF_2026-12-15.md) first; restore the complete final checkpoint using [checkpoints/README.md](checkpoints/README.md). This older document is historical where it conflicts.

> **Repository preservation update:** All 14 available Python review scripts and their requirements are archived in [`source/`](source/), and 36 original review boards in [`reference_boards/`](reference_boards/). The Git blob hashes match the originals. The notes below predate this archive. Earlier missing anatomy generators still need recovery or recreation; the reference boards are not playable sprite sheets. No production assets or gameplay rules were changed.

# Temple Life Sim — Mantis art handoff
**Updated 2026-12-15. Read this first in the next thread.**
This replaces the need to carry the entire old conversation. User is Matthew/Grongy, the art director and final approver. This thread is about Great Beast art, specifically Mantis. Keep the Cat work separate.

## 1. Non-negotiable working agreement
- Make actual procedural 3D geometry and model-space materials, rendered to native pixel sprites through the existing SDF pipeline. No diffusion/image generation, hand-painted pixel substitutes, screen-space decoration masquerading as model-space art, or invented screenshots. The user twice caught off-pipeline approximations. If a technical blocker prevents real rendering, say so rather than substituting.
- Show actual rendered images directly inline in chat, usually using `python_user_visible` with `display(Image.open(path))`. On the user's phone, ordinary download links were inconvenient. Use 3× nearest-neighbor pixel magnification; include front, left, right, rear for approval. For animations, show actual frames or an actual rendered loop. Be clear about what has been tested.
- User decides visual approval. Present a small labeled gallery of genuine alternatives; take feedback, revise only affected parts, show again. Avoid repeatedly redoing approved designs without a reason. Preserve source frequently, preferably commit art-only code to the working branch. Never imply that a local preview is game-integrated.
- No changes to combat, gameplay, balance, trait roll tables or mechanics in this art thread. New names and material rules below are art decisions, not authorization to change gameplay. Existing trait tables are inspiration/constraints for integration only.

## 2. Repository and original architecture
Repository: https://github.com/matthewgreene33/temple-life-sim (private, GitHub connector available).
Working branch: https://github.com/matthewgreene33/temple-life-sim/tree/codex/mantis-layers
Serpent reference: https://github.com/matthewgreene33/temple-life-sim/tree/claude/beast-layers
Godot version 4.3. Read the original Serpent handoff if available and `docs/reference/df-procedural-beasts-talk.md` for the design philosophy.

Important files:
- `assets/tools/sdf3d.py`: SDF primitives, orthographic camera, raymarch, lighting, indexed images, normals, depth.
- `assets/tools/beast_snake.py`, `assets/tools/palettes.py`: established reusable layer, palette, material, pattern and sheet build conventions.
- `assets/tools/beast_mantis.py`: current committed Mantis pose, motion sheet, anatomical layer study.
- `assets/generated/beasts/mantis_motion/sheet.json`: committed opt-in neutral motion sheet.
- `scripts/render/beast_look.gd`, `layered_sprite_3d.gd`, `beast_sprite_2d.gd`, `sprite_sheet.gd`; `shaders/hd2d/palette_sprite.gdshaderinc`.
- `scripts/render/diorama_view.gd`, `temple_diorama.gd`, `hd2d_camera.gd`; actual temple screenshot route.
- `tests/test_beast_look.gd`, `tests/lib/sim_harness.gd`, `tests/test_mantis_motion.py` (locate actual test path in repo).
- `scripts/beast_data.gd`, `scripts/beast.gd`: existing beast data, inspect only unless an explicit gameplay request is made.
- `docs/battle-presentation-notes.md`: separate future battle design, commit `0619e6b30f6c4adb1c2e25a29585c26b9f119f99`.

Committed anatomy split: `6568de66cbff522a1cff73d07e1a17d51a1bf125` added `model(..., anatomy=True)` and `--anatomy-study`; body, head, eyes, mandibles, antennae, left/right arms separate. The original neutral motion sheet is opt-in with `-- --mantis-motion`; it does NOT implement the new materials. Earlier motion commit `45be76ba285b3fb780497f2f2cb3cf69ac9c8852`.

Technical convention: 4 actual facings, no mirroring; 24° pitch, 1.4 px/model unit, 2× supersampling reduced. Mantis cell 240×192, pivot (120,138), six frames per animation: idle, move, scythe, praying. Motion sheet idle 5 fps, move/scythe/praying 10 fps. All variants share pose and joint anchors; grounded legs use planted foot targets. In game 32 px/world unit; Huge 1.35×, Colossal 1.8×, Giant 2.4×. Adult monk ~44–48 px tall. Store palette slot k as grayscale k*16+8: 0 empty, 1 outline, 2–6 ramp, 7 sheen, 8 iris, 9 slit, 10 tongue, 11 fang, 12 round pupil, 13 facets, 14 shine. Glow is per-slot; pupils do not glow. Ghost translucent. Local-coordinate marks must ride with the body in all poses; normal maps and depth occlusion must agree with geometry.

## 3. What is locked in (do not reopen without a reason)

**Living Bone is primary-only.** The user explicitly approved B (paired forearm bones), with open skeletal structure, vertebrae, ribs, skull recesses and recognizable bone scythes. Reject secondary Bone/external ribs over another material. Do not force Bone into an ordinary overlay or pattern to satisfy the material mixing rule. Future runtime design should resolve any conflict with existing trait combinations deliberately, with user approval before modifying the roll table. A Bone beast may still receive other compatible overlays (e.g. mist or fire); Bone itself is the structural conversion. Use body-specific skeletal adapters driven by the original joint anchors rather than one generic rib decal. The last review suggested thicker legs/ribs for readability, but B's design is locked. Reference `mantis_bone_skeletal.png`, row B; row C is rejected.

| Material | Approved treatment / decision |
|---|---|
| Living Darkness | B, Flowing Shadow: near-black hide with flowing violet surface currents and rising shadow tendrils. Animated currents intended. Darkness secondary = shadow effect without replacing the hide. |
| Heartless | A, formerly Eclipse: independent nearly black light-absorbing material, cool narrow highlights. User specifically renamed it Heartless. No gameplay trait added. |
| Ink | B: glossy black-blue wet body, hanging physical viscous droplets and pooling. Secondary ink uses glossy streaks and drips; puddles should eventually be a separate environment effect (not attached permanently to the sprite), no mechanic added. |
| Thicket / Living Wood | A: bark, moss, sprouts; keep unchanged. |
| Blossoming Thicket | Revised C with bigger flowers, not more flowers; five pink petals and golden centers at existing anchors. User accepted. Blossoming can be an independent covering as an art direction; don't add trait to gameplay without permission. |
| Living Bone | B as above, primary-only. |
| Jade | Deep polished green with mineral clouding and broad highlights. |
| Gold, bronze, silver | Distinct metallic reflected highlights. |
| Ruby, sapphire, amethyst | Restrained gemstone facets; strong readable color. |
| Frost | Earlier look accepted aesthetically, but some first images were invalid screen-space studies. Genuine later model-space renders exist; no final separate explicit approval after rebuild. |
| Mist | User requested much more misty; refined volumetric pale ribbons curl around and trail behind body. The last combined Mist/Darkness previews were liked for Darkness B; Mist is usable for ongoing review, not separately finalized. |
| Thousand-Eyed | Raised, larger, rounded mantis-like compound eyes; dense primary hide vs sparse secondary. No slit pupils for these extra eyes. Real geometry rebuilt after invalid early study, final approval still outstanding. |
| Thunder, Fire, Plague, Ghost, Vampire, patterns | Genuine gallery studies exist. Not all explicitly approved individually. Review as needed; do not equate 'gallery rendered' with 'approved'. |

### Material mixing principle (from Serpent)
One dominant material wins the hide (made-of aspect > covering > element; Thousand-Eyed strongest in the Serpent rules); it supplies the surface. Every compatible material contributes independent overlays; first other compatible crack-filling material fills cracks. A losing material with no overlay can tint a pattern. Avoid bespoke pair-by-pair art, mud/clashing colors, excessive clutter. **Bone primary-only is the new explicit exception**; do not render secondary Bone as ribs or silently alter the old game priority table. The art priority of new Heartless/Blossoming is not yet finalized in runtime. Stone + Frost = stone slabs, frost deposits/icicles, ice in cracks. Keep underlying material readable. Distinguish Ink (liquid) from Darkness (supernatural shadow) and Mist (pale vapor). Mist and shadow volumes use actual depth-clipped ray integration, not screen-space painting. The preview shadow/mist color mixing is not yet the game's indexed/normal-map pipeline.

## 4. Approved anatomy catalogue (older art pass)
These designs were approved visually on genuine procedural studies, but the earlier local scripts were lost between environments. Reference PNGs are included in the archive; **recreate/recover source, do not pretend the PNGs are implementable geometry**. The currently preserved renderer uses the committed neutral base, not all these variants.
- 10 heads: classic, arrowhead, shield, crowned, longface, hammerhead, conehead, hooded, broadjaw, domed.
- Standard two primary eyes; skip variable eye counts for Mantis. Thousand-Eyed is a separate full-body material effect.
- 24 eye styles: slit, round, compound, socket, glow, fire, frost, thunder, mist, jade, ink, plague; ruby slit, sapphire facets, amethyst, ringed, horizontal pupil, cross pupil, spiral, opal, bloodshot, eclipse, amber mosaic, star pupil. The eye style named eclipse is separate from the Heartless material.
- Mandibles: classic, hooked, serrated, crusher, needle, stag, tusk, shovel; wild forms accepted only crescent reapers and antler maws. Reject trident, axe, corkscrew, scorpion claw, cage, scythe split.
- Antennae: classic, whip, hook, club, feather, fork, beaded, spiral (revised loop visible in side view; do not revert).
- Scythes: classic, saw, sickle, cleaver, hook, fork, thorn, straight sword, inward reversed scimitar with grip/hilt and shortened/angled blade. Crescent scythe permanently rejected. Preserve common wrist/elbow/shoulder anchors and test attack clipping.
- Ruby Duelist reference: shield head, loop antennae, ruby body, emerald eyes, classic mandibles, inward steel scimitars. User loved it.
- Sapphire Regent: crowned head, feathered antennae, hooked mandibles, sapphire body, amber eyes, straight gold swords. User loved it; also tried spiral eyes and matched ruby blades.
- Experimental viper-head chimera showed future standardized head attachments; not integrated. Chimeras are a later goal.
- Next large art task: body type/silhouette variation (abdomen/thorax shapes and proportions, leg proportions, later wings/shells/spines/tails). Preserve shared animation anchors; do not randomly change the gameplay part count.

## 5. Source preservation and known limitations
Attach `mantis_continuation_bundle.zip` to the new thread together with this handoff. It contains `source/` and reference boards. Extract it to a working directory. Local sandbox files are not guaranteed to survive new sessions. The source files are actual procedural review code, not final Godot assets.
Dependencies: Python 3, NumPy, Pillow, threadpoolctl, SciPy (volumetric integration); system DejaVu Sans font for board text. Use a fresh Python process for each preview script (some temporarily wrap `G.shade`, so importing/running multiple scripts in one process can stack wrappers). Run from `source/`, or set PYTHONPATH to it.
- `sdf3d.py`, `beast_mantis.py`: transcribed/reconstructed subset of the committed repository renderer and pose functions; not replacements for the full repo files.
- `mantis_material_gallery.py`, `render_mantis_gallery.py`, `mantis_compound_study.py`, `mantis_compound_refine.py`: broad seven-board gallery, 54 material/pattern studies. Earlier run reproduced all seven boards byte-for-byte. Some designs superseded by newer scripts.
- `mantis_volumetric_mist.py`, `mantis_mist_darkness.py`: true depth-clipped model-space volumes. `python mantis_mist_darkness.py <outdir>` reproduces mixed studies.
- `mantis_living_darkness.py`: A Heartless, B approved Flowing Shadow, C not selected. Run `python mantis_living_darkness.py`.
- `mantis_living_ink.py`: A without pools, B with pools approved; C natural overlay, D stone overlay. Run `python mantis_living_ink.py`.
- `mantis_thicket_refine.py`: A Living Wood approved; B roots not selected; C old flowers superseded. Run `python mantis_thicket_refine.py`.
- `mantis_thicket_large_blossoms.py`, `render_accepted_blossoms.py`: revised larger flowers; the latter includes the golden-center geometry previously defined in a notebook. Run `python render_accepted_blossoms.py`.
- `mantis_bone_skeletal.py`: B approved paired bones; A alternate, C rejected secondary bone. Run `python mantis_bone_skeletal.py`.
- `mantis_compound_refine.py`: actual eye socket/ellipsoid generation, not invalid painted studies.
All included Python files syntax checked at handoff; not all independently re-run at packaging time. Source for some older local studies is missing; the PNG references are not a substitute. The latest volumetric, surface and skeleton review scripts are not committed to GitHub yet. Preserve them in the new thread before further work. No normal-map export, full animation review, runtime material picker, or in-game preview verification has been completed for the new materials.

## 6. Godot temple visualizer — user explicitly wants this
Workflow: https://github.com/matthewgreene33/temple-life-sim/blob/codex/mantis-layers/.github/workflows/mantis-temple-screenshot.yml
Commit `e60e9b123d3b5169328c1974a6c1a2a4efc40263`.
Run: https://github.com/matthewgreene33/temple-life-sim/actions/runs/49612013195 (job 152783606392).
It should download Godot 4.3, import, run a SceneTree capture under Xvfb, instantiate a real season through `tests/lib/sim_harness.gd`, place neutral Huge Mantis beside two disciples, switch to temple diorama, save right/down screenshots, upload artifacts. This is intentionally art-only; it uses the committed neutral `mantis_motion` sheet, not new materials.
**Last checked at handoff: completed/failure.** No job steps, logs (404 BlobNotFound), or artifacts returned by connector. A rerun request was accepted, but latest fetch still reported failure, run number 1. Do not claim success or guess why it failed. Check jobs/steps/logs/artifacts again in the next thread; if necessary fix workflow and retry. Cloud local Godot installation was previously reported blocked by download/network restrictions; recheck actual environment if feasible. Use real in-game screenshot, never a mock temple composite passed off as one. The user wants to see the new materials in the temple as soon as possible, but first prove screenshot path works with neutral base. Once integrated, review size, lighting, transparency, clipping, animation, all facings. A workflow run may continue on GitHub, but the agent cannot claim to monitor it between turns unless an actual automation is configured.

## 7. Start here in the new thread
1. Acknowledge Bone B locked, no secondary Bone. Do not ask the user to repeat decisions.
2. Extract and inspect the attached source bundle. Confirm actual files and repo branch; preserve source rather than losing it again. If continuing Godot, check run status and diagnose failure; don't hold up art reviews while that is blocked.
3. User was moving toward finishing material decisions and body shape/silhouette randomization. Suggest a focused 3–5 body-form gallery from actual SDF geometry using approved base style and shared poses; if user wants remaining overlays first, finish those instead. Keep approved materials unchanged.
4. Continue normal review flow with actual inline images. Show new designs against the neutral control. When approved, save/commit source art-only; validate all four views and motion, then export indexed/normal sheets and test actual temple rendering. Do not merge into gameplay branches or alter rules without explicit user approval.

## 8. Future battle note (only context, not current task)
User wants diagonal battle view: allies lower-left facing upper-right, enemy upper-right facing lower-left, procedural kung fu animations; detailed battle if player participates or watches, otherwise abbreviated overworld view of same mechanics. One turn = one temple-sim minute at 1×; environment matters and retreat must physically move before another battle. Notes already committed separately. Do not implement here.
