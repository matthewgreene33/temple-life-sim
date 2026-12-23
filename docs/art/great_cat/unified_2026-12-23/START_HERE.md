# Great Cat — Claude continuation (2026-12-23)

**Scope: art assets and procedural creature generation only.** Do not change the live game or Creature Builder integration as part of this handoff. Continue on `codex/great-cat-anatomy`. Older approved art remains in the parent commits and `../approved_foundation_2026-12-19/`.

## Non-negotiable workflow
- Actual SDF geometry/rendering only; never substitute diffusion/image generation. Use the original tiger as control: default `Cat()` must retain the approved shape, color, markings, camera and pixel scale.
- Display the actual rendered images directly in chat, not merely file links; show enlarged −25° battle, side/profile, native scale, and other directions when relevant. Animate at 8 FPS for movement. User must see the renders before approving. Keep a separate exact source checkpoint.
- GPU-first rendering via the original shader/marcher when available; CPU SDF fallback is valid for preview and regression. Last cloud previews were CPU because wgpu was unavailable. Godot GPU shader pipeline is the integration target, not a reason to replace this geometry.
- All 21 layers are independent; species affinities weight random combinations rather than prohibit manual choices. Materials belong in `materials.py` and shared canonical shaders, not individual Dark.py or per-color scripts. Preserve natural marks/readability; compare universal shaders before replacing approved looks.
- User explicitly corrected: **Russet stays. Retire Great Cat Living Magma only.** Keep original Tortoise Ember Vessel D untouched. Old configs can replay cat magma but it is not selectable/randomized.

## What to read
1. `README_UNIFIED.md` — reproduction, preserved baseline and validation, original archive locations.
2. `catalog.py`, `cat_builder.py`, `materials.py` — current unified generator and selectors. 21 layers, 157 current options, 20 selectable coats, 8 skulls.
3. `review/GITHUB_MATERIAL_INVENTORY.md` — exact GitHub source references for remaining materials. Recovered sources are **not yet installed** on cats. Read the universal material audit; preserve distinctions between approved and experimental shaders.
4. `review/validation.json`, `review/render_validation.json`, `review/walk_chain_validation.json`, `review/geometry_preview_validation.json` — historical validation snapshots. Earlier catalog snapshot includes magma (21 coats); use active catalog for current count. 
5. `review/` and `renders/` — actual SDF previews. Old sheets/random configs may show retired magma. `part_* ` and `partside_* ` compare one changed part on default tiger.

## Layers (in order)
Chest/shoulders; rib cage/waist; hindquarters; neck; coordinated four legs; paws; head/skull; jaw; ears; eyes; tail shape; base material; body pattern; pattern material; facial markings; tail markings; fur texture; mane; cheek ruff; tail tuft; other accessories. Mane and accessory finish slots are optional overrides.

## Current checkpoint and next task
- Anatomy preservation: prior native approved tiger side/down/up reproduce exactly; same 51 sockets and original stripe/face/tail fields. Razorface skull fits the head direction in every view. Approved down pose and 24-frame gait retained, retimed to 8 FPS; left foreleg chain pole stabilized. Four jaw options and six ear profiles; user does not need more jaw variants now.
- Candidate new shapes: short crest/royal bib/windswept manes; tiger ruff/long cheek/split ruff/beard; bobtail/thick/whip tails; brush/spear/fan tufts; horns/crown/dorsal spines/ankle guards; expanded eye set. Recovered Foo Dog temple curls, spiral brows, whiskers, nose, ceremonial collar/bell/limb scrolls/full guardian set from Dot. Independent bell clasp attachment fixed and battle/profile rerendered (original full set unchanged).
- New options are candidates, not all individually user-approved. User is in random-cat refinement phase; show natural and supernatural randomized examples and judge fit/readability at game scale. Don't quietly overwrite earlier approvals. Bring the remaining material implementations over from GitHub into Materials, using actual surface equations/fields and proper cat adapters, rather than inventing approximate recolors; review before active pool additions. 
- Full exact 4.36 MB checkpoint is `Great_Cat_Layer_Refinement_01.zip` (SHA-256 `e730c8805b969237e63019f46de83513098335e80dccbcc82afcf3297dc6ffc9`), including 493 files and two original checkpoint archives; no compiled binaries. If needed retrieve from [Library](https://chatgpt.com/library?file_id=libfile_5d2161f526b88191b69de67b5331df90&account_id=personal). Older 57 MB polished foundation remains separately saved as [Great_Cat_Polished_Foundation_Review_13.zip](https://chatgpt.com/library?file_id=libfile_4d79f06608f08191a2527cd3f8225f76&account_id=personal).
- Exact deterministic fresh random configs and corresponding preview boards are in the sibling `fresh_review/` folder. Re-run individual configs as described in README. 

## Quick start
From this directory (Python 3.10+, NumPy/SciPy/Pillow, optional wgpu):
```sh
gcc -O3 -fPIC -shared reference/raymarch.c -o reference/raymarch.so -lm
python cat_builder.py --seed 42 --natural --views all --prefix next_natural
python cat_builder.py --seed 123 --views all --prefix next_fantasy
python review_all.py test
```
See README for 8 FPS animation export and individual render review scripts. Do not run the game or change unrelated code.
