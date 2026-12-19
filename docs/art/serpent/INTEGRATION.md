# Great Serpent — approved SDF engine in the game and Monster Builder

Integrated December 19, 2026. The live source is now
[tools/monster_builder/engines/serpent](../../../tools/monster_builder/engines/serpent).
The legacy indexed sprite sheet remains a fallback while the Season renderer
prepares its generated beasts, not the source for new Builder previews.

## Live catalog
- Eight independently swappable heads; plain or continuous cobra hood neck.
- Twenty independent eye styles, eight tail-tip states, five body-silhouette
  accessory states, thirteen pattern shapes, twenty-nine automatic materials.
- Tail tip, body accessory and marking material overrides; canonical shared
  Mantis Ruby in tools/monster_builder/shared_materials/ruby.py.
- Idle 10 frames at 7 FPS, move 8 at 10 FPS, bite 8 at 12 FPS, crush 6 at
  12 FPS. Four cardinal views and the approved -25 degree battle view.
- Hood chance 15%, independent of the head (formerly 50%). Manual selection
  is unrestricted; old specimen JSON explicitly recording a hood still works.
- Thicket/moss and Vampire/veins are quarantined, not deleted. All other
  colors and patterns roll independently; only occupied horn/dorsal slots
  suppress a physically overlapping accessory.

## Running
Open the existing Monster Builder launch script, select Great Serpent, then
Randomize or edit individual parts. Send to game exports the standard
monster.json, sheet.json, sheet.png, and depth battle files. The
Season worker calls exactly the same seeded Serpent randomizer; no separate
JavaScript odds or old layered-sprite composition. The Windows packaging
script copies the engine, canonical Ruby module and x64 renderer DLL from
this repository. Linux recompiles the matching C renderer when necessary.

The SDF engine runs in a separate Python process so Mantis/Tortoise's older
module names cannot conflict. It is CPU-intensive: complete animation
generation takes minutes and uses background workers. The main game uses
its existing fallback when no generated monster is ready. Legacy fallback
cobra (hood baked into head) is now 15%, and retired visual overlays are
excluded from new fallback looks too. Previously exported images remain
unchanged. Cross-species Serpent chimeras are not enabled; existing Mantis
and Tortoise chimeras are untouched.

Run python tools/monster_builder/engines/serpent/random_quarantine_review/validate.py
to recheck the approved random pool and hood frequency.

## Included game-ready example
Ruby River Drake (Ruby body, Sapphire River Dragon Sail, Jade crescent tail,
Eclipse eyes) ships as an optional unticked New Game beast under
assets/generated/monsters/ruby_river_drake. Its 160-frame full atlas and 32
depth-battle frames use the same SDF worker and are reproducible with make_bundled.py.
This is a fixed preview specimen, not an additional random-generation rule.
