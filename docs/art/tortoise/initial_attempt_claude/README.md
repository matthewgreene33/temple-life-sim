# Initial Attempt Claude

Great Tortoise anatomy candidates, round 1. Saved 16 December 2026 as a snapshot; later rounds go in their own folders.

**Status: unapproved.** Matthew is the art director. Four natural candidates, standing pose only. No materials,
accessories, supernatural effects, animation or game integration yet.

## Run it
    pip install -r requirements.txt        # plus gcc or clang
    python generate.py                     # native sprites, buffers, anchors -> renders/
    python tests/test_tortoise.py          # technical checks
    python build_boards.py                 # review boards -> review/ (scale board needs ../../mantis)

Every pixel is raymarched from signed-distance geometry, once per facing. No image is read, mirrored or painted over.
`renders/*/anatomy.json` holds each candidate's full configuration, 37 shell anchors and all body frames.

## Candidates (data only, in `tortoise/anatomy.py`)
| | Idea |
|---|---|
| A Mountain Elder | High full dome, columnar legs, calm low head |
| B Saddleback Sage | Shell swept up at the front, long upright neck, tall forelegs |
| C Stone Bastion | Broad, squared, serrated rim, the heaviest forearms |
| D Ridgeback Ancient | Peaked plates in three rows, heavy beak, long tail |

All four share one palette, so the comparison is about anatomy.

## Reused from the Mantis / new here
- Reused: camera (24 degree pitch, 1.4 px per unit, 240x192, pivot 120,138), light direction and formula, 2x2 coverage rule,
  five tones plus ink, outline rule, round-cone and ellipsoid distance fields. `core/sdf3d.py` is an unmodified copy.
- New: shell solid, scute segmentation, reptile skin relief, frames with two-bone limbs, occlusion.
- Not connected yet: Mantis material shaders. The buffers they need (rest coordinates, normals, tone, owner) exist.

### Deviations to review
1. A soft occlusion term darkens flesh under the shell. `engine.AO = 0` removes it from the light; a further small skin term is in `paint.py`.
2. Shell and skin tones are stretched slightly (x1.22 and x1.12) before the five-band cut.

## Shell system (`tortoise/shell.py`, `core/raymarch.c`)
Shell frame: origin at the centre of the rim plane, +x screen-right at yaw 0, +y up, +z toward the head.

Profile -> scutes -> relief -> pigment -> anchors, each independently adjustable:
- Profile: width, front/back length, height, squareness, shoulder fullness, egg, lean, neck and tail arches.
- Rim: flare, marginal height, serration, thickness. The shell is hollow underneath.
- Scutes: 5 vertebral, 8 costal, 1 nuchal, 22 marginal, 1 supracaudal. Borders are weighted cell boundaries between
  growth centres on the real surface. IDs 0-36 are stable model-space identities; names are in `shell.NAMES`.
- Relief: plate bulge, seams, growth rings (shrinking copies of each plate's own outline), pyramiding, dorsal and lateral keels.
- Pigment: separate, in `paint.py`; keyed to plate identity and position, never to the screen.
- `wear`, `pyroff` and `legarch` are reserved names with no effect yet.

## Attachment interface
`shell.anchors()` gives position, outward normal and ID per plate, solved on the finished relief.
`build()['frames']` gives `body`, `head`, `neckN`, `tailN`, and `<leg>_up/_lo/_foot`. Patterns are evaluated in these frames.
The shell hangs on `body`; feet are planted in world space, knees are solved, and limb lengths are fixed.

## What the tests cover
Repeatable pixels; left is not mirrored right; one connected sprite inside the canvas; over five poses: plate identity,
limb lengths, eyes and claws seated, anchors on the surface, no flesh through plates. They do not cover walking,
withdrawal, swapped parts between candidates, or Godot.

## Branch audit
All branches searched by file name and file contents (16 December 2026). No earlier Tortoise or Turtle art or generator
was found, only flavour text. Great Cat work was not used as a reference.

## Feedback on this version
Matthew, 16 December 2026: it almost feels "higher resolution" than the Mantis. Not an approval of any candidate.
