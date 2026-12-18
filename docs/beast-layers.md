# Beast layers: the serpent as the template

Great Beasts are drawn the Forgotten Beast way (see `reference/df-procedural-beasts-talk.md`):
one shared body, then stacks of small layers, each recoloured by a palette row. The serpent is
the first body built this way and the template for every other one. Nothing below is
serpent-specific except the shapes themselves.

## Files

| What | Where |
|---|---|
| Art generator for one body | `assets/tools/beast_<body>.py` (serpent: `beast_snake.py`) |
| Shared raymarcher | `assets/tools/sdf3d.py` |
| Palette rows | `assets/tools/palettes.py` (`BEAST_ASPECTS`, `BEAST_FILL`) |
| Built sheets | `assets/generated/beasts/<body>/*.png` + `sheet.json` |
| Beast words to layers | `scripts/render/beast_look.gd` |
| Examine panel text | `scripts/beast.gd` `traits_text()` |

Rebuild a body with `python3 assets/tools/beast_snake.py` (about ten minutes), then re-import in Godot.

## The categories

Every category is a list or table near the top of the body's generator. To add a variety,
add one entry and the code that draws it; the game picks it up from `sheet.json`.

1. **Body pose and animations** (`ANIMS`, `pose()`, `spine()`). Every layer is built on the
   same spine, so one pose animates every variant. The serpent has idle, move, bite and crush,
   6 frames each, in 4 directions (`FACINGS`).
2. **Heads** (`HEADS`, `HEADSPEC` in `model()`). Each head is its own layer and carries its own
   anchor points for horns, eyes, fangs and the jaw hinge, so parts sit right on every head.
   The lower jaw and the snout turn on a hinge, so every head opens the same way.
3. **Parts** (`HEAD_PARTS`, spines). Horns, eye counts, mouth. A part is drawn per head
   (`horn__viper`). Broken parts drop their layer in play.
4. **Patterns** (`PATTERN_SETS`, `PATTERNS`). Belly, stripes and spots, several shapes each,
   painted in body coordinates so they ride along with the body.
5. **Materials** (`MATERIALS`). Each material says three things:
   - `surface`: what a hide made of it is built from (rock slabs, bark, metal plates, ice
     facets, bone plates, polished jade, rot).
   - `overlays`: how it shows on any hide (frost crust and icicles, rocks, moss, gold veins,
     jade inlay, red veins, outer ribs, boils, smoke, sparks, flames).
   - `fills`: whether it fills another hide's cracks (ice, lava, gold, moss...).
6. **Surfaces** (`SURFACES`, `SURF_FN`). Each returns the hide's shading and a crack strength.
   Every surface makes two layers: `surf_<x>` (in the hide's colours) and `cracks_<x>` (in the
   filler's `fill` row).
7. **Overlays** (`BODY_OVERLAYS` painted on, `SOLID_OVERLAYS` stuck on, `AIR_OVERLAYS` around
   it; `HEAD_OVERLAYS` also go on the head).

## The mixing rule

Any mix of materials looks right from one rule, so no pair needs its own art:

1. The first material word wins the hide: a made-of aspect beats a covering, which beats the element.
2. The hide draws its **surface**.
3. **Every** material (the hide included) adds its **overlays**.
4. The hide's **cracks** are filled by the first other material that fills; otherwise they are
   the hide's own dark shades.
5. A material with no overlay of its own colours a pattern instead, so no word goes unseen.

A Stone Frost serpent: rock slabs (stone surface), rocks fused to it (stone overlay), a crust
of frost and icicles (frost overlays), and ice in the cracks (frost fills).

## Making the next body

Copy `beast_snake.py`, keep the category tables and the build/`sheet.json` code, and replace
the shapes: the spine and pose, the heads and their anchors, and where solid overlays sit.
Surfaces, cracks and painted overlays need only a body-coordinate function (`body_uv`), so most
of them carry over unchanged. `beast_look.gd` reads everything else from `sheet.json`.

## The Great Cat: the Mantis process with the serpent's categories

`assets/tools/cat/beast_cat.py` is the second body built this way (its builder has its own folder, `assets/tools/cat/`, with a README). Its motion follows the Mantis
(`beast_mantis.py`): one skeleton (`rig()`) drives every layer and every frame, legs are
two-link inverse kinematics chains so a planted paw stays on its spot while the body moves over
it, and each attack has a gather, a held wind-up, the strike and a follow-through. Its variety
follows the serpent: the same category tables and layer names, so `beast_look.gd` reads it from
`sheet.json` with no special cases.

| | |
|---|---|
| Rows | `idle`, `move`, `pounce`, `claws`, `bite`, each in four facings, six frames |
| Heads | `round`, `tufted` (ear tufts and cheek ruff), `long`, `broad`; each with its own horns, mouth and eyes |
| Tails | `long`, `plume`, `curl` are rolled; `fox` (seven tails fanned out) only for a Seven-Tailed cat |
| Patterns | `belly_pale`, `belly_bib`, `belly_socks`; `stripes_tiger`, `stripes_dorsal`, `stripes_mackerel`, `stripes_bands`; `spots_rosette`, `spots_dots`, `spots_blotch` |
| Optional parts | `mane`, the serpent's horn, spine and wing styles, `claws` (out only while striking) |

The tail is drawn last and hidden only by the body, head and the parts that usually stand in
front of it, so a broken tail never leaves a hole. It carries the hide's patterns, surface and
overlays on layers of its own (`<look>__tail_<style>`), so they go with it when it breaks.
Material functions shared by every body are in `beast_materials.py`.

Checks: `python3 -m unittest discover -s assets/tools/cat -p "test_*.py"` (bone lengths, planted
paws, walk steps, and the order of each attack) and `tests/test_cat_look.gd`.
`python3 assets/tools/cat/cat_previews.py DIR` writes review pictures from the built sheets.
Rebuild with `python3 assets/tools/cat/beast_cat.py` (about twenty minutes on four cores).
