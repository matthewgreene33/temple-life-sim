# Great Tortoise: start here

Handoff for a reviewer who has not seen the conversation. 16 December 2026. Branch `claude/great-tortoise`,
based on `codex/mantis-layers` at `1f64fea2`. All changes are inside `docs/art/tortoise/`.

**Nothing here is approved yet.** Matthew is the art director and final approver.

## The three versions, oldest first
| Folder | What it is | Matthew's response |
|---|---|---|
| [initial_attempt_claude](initial_attempt_claude/) | Four natural anatomy candidates, A to D, with detailed surfaces | Felt "higher resolution" than the Mantis. Preserve exactly |
| [simplified](simplified/) | Same four, broad clean tones, 15 colours | "Much closer to our intended art style." Preserve exactly |
| [foundation](foundation/) | Simplified version plus shell switches and three head options | Awaiting review |

Do not edit the first two folders. New work goes in a new folder or in `foundation/`.

## Look at these first
1. [Shell switches](foundation/review/1_shell_switches.png)
2. [Smooth shell, four facings](foundation/review/2_smooth_shell_facings.png)
3. [Underlying shells of all four candidates](foundation/review/3_underlying_shells_all_four.png)
4. [Heads, close](foundation/review/4_heads_close.png) and [on the body](foundation/review/5_heads_on_body.png)
5. [Initial attempt, simplified and Mantis side by side](simplified/review/1_before_after_mantis.png)

## What Matthew has asked for
- Genuine procedural SDF geometry, raymarched separately for every facing. No image models, painted sprites or mirroring.
- Keep the current body proportions, legs, camera and rendering style.
- Shell scutes and segmented rim independently switchable. Done.
- A slightly more mature, dignified head with a more defined beak and brow. Three options offered.
- No additional categories or materials yet.
- The Mantis is the style and quality benchmark. The Great Cat is unapproved and is not a style reference.

## Open decisions (Matthew's)
1. Which head: current, Elder, Sage, Guardian, or a mix. Claude recommends Elder.
2. Whether A, Mountain Elder, becomes the foundation body. Claude recommends it; heads were only studied on A.

## Known weak points
- In battle angle the near eye is only a few pixels wide, so brow, lid and pupil partly merge.
  Turning the head slightly toward the camera in that pose may help more than extra detail.
- Legs and neck may now be slightly too plain. Two or three bold neck folds were suggested, not made.
- Lighting differs slightly from the Mantis: soft occlusion under the shell, light averaged within each plate or limb
  before the tone cut, and stronger contrast. Not yet explicitly approved.
- Not tested: walking, shell withdrawal, parts swapped between candidates, Mantis materials, Godot.
- The original brief reached Claude cut off partway through section 9 (Xuanwu), so later instructions may be missing.

## Run it
Needs Python 3, gcc or clang, and the packages in `requirements.txt`.

    cd docs/art/tortoise/foundation
    pip install -r requirements.txt
    python generate.py
    python generate.py --one --head elder --no-scutes --out out     # any combination; add --no-rim or --candidate B
    python tests/test_tortoise.py
    python tests/test_foundation.py

Where things are: `tortoise/shell.py` shell profile, plates, switches and anchors; `tortoise/anatomy.py` body, heads, poses;
`tortoise/paint.py` colour and eyes; `tortoise/engine.py` camera and pixel resolve; `tortoise/core/raymarch.c` geometry.
Each folder's README covers its version in more detail.

## Useful questions for a second opinion
- Does the simplified surface sit beside the Mantis at 1x, not just enlarged?
- Which head reads as oldest and calmest while still clearly a tortoise?
- Is the smooth shell's profile strong enough on its own?
