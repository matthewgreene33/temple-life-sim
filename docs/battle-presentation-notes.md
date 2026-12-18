# Future battle presentation — design notes

Recorded 2026-12-15. Discussion notes only; not an implementation specification.
The new battle mechanics are being designed separately by Grongy. Art work can
continue independently; do not change combat or gameplay traits for this note.

## One fight, two presentations

- Retain the existing overworld presentation for fights the player is not
  participating in and has not chosen to watch.
- The overworld should display a truncated presentation of the new mechanical
  battle, not a separate set of combat rules.
- Selecting Watch, or participating in a fight, opens the detailed battle view.
  Watching versus not watching should not change the underlying resolution.
- In the detailed view, the player and allies occupy the lower left and enemies
  occupy the upper right, facing diagonally toward each other.
- Show fully animated attacks, including procedurally generated kung fu.

## Simulation time and environment

- Each battle turn represents one minute on the temple simulation clock at 1x
  simulation speed. This is not a requirement to wait 60 wall-clock seconds
  per turn.
- The battle remains part of the temple simulation, not an isolated RPG arena.
  Environmental hazards continue to matter: e.g. a combatant fighting in a fire
  still suffers fire damage as simulation time passes.
- Other simulation interactions should remain meaningful. Exact timing of
  hazard ticks, reinforcements, and player decision pauses is to be specified
  with the combat mechanics.

## Escape and pursuit

- When a beast successfully flees, let it move away in the actual overworld
  before pulling up another detailed battle screen.
- Avoid immediate re-engagement that prevents the fleeing creature from
  physically creating distance.
- Exact retreat distance, timing and re-engagement conditions are undecided.

## Art direction / implementation notes

- Reuse the existing procedural 3D-to-2D disciple and beast skeletons,
  interchangeable layers and palette/normal-map pipeline.
- Render dedicated opposing diagonal battle facings (allies toward upper
  right, opponents toward lower left) rather than relying on side-view mirrors.
- Existing pose animations are a starting point; additional kung fu poses and
  attack sequences can be generated from the same skeleton.
- Consider dedicated battle sprite-sheet canvases as needed for extended
  weapon reach, readable anticipation, impact and follow-through.
- Keep overworld sprites intact. Environmental backdrops/effects, damage
  reactions and retreat animations are possible later art tasks, not agreed
  gameplay requirements.

## What is built (battle simulator, F6)

- **The live scene.** With the lit 3D view on, a fight happens in the temple itself: the diorama
  camera flies down to an open spot near you (no furniture, clearest view from one of four
  sides) and drops to an 18° pitch (`diorama_view.gd` `battle_focus`). Roofs between the camera
  and the fight lift away, the overworld sprites near the spot step aside, and time of day,
  lanterns and shadows carry on. Closing the fight flies the camera back. The flat map still
  shows the fight over a still of the screen.
- **Disciples.** `assets/tools/build_battle.py` renders every layer variant (body, clothes, hair,
  face, gear, blade...) on the same skeleton at the two battle angles (allies yaw 155, enemies
  yaw −25) at that pitch: the guard and bare-hand stances and four strikes (slash, thrust,
  punch, kick), into `<body>/battle/`. Each layer gets a grey-index sheet, a normal map and a
  **depth sheet**, so a disciple keeps their own palettes and clothes.
- **Depth sprites.** `shaders/hd2d/battle_sprite.gdshader` stands each layer up facing the
  camera and writes every pixel at the depth the renderer found for it, so feet meet the floor
  and nothing sinks into it; layers sort by their real depth. Lit by the scene's lights through
  the normal maps, and they cast shadows.
- **Beasts.** Monster Builder tortoises and mantises get the same treatment
  (`tools/monster_builder/add_battle_depth.py` → `battle3d.*`). Any other beast is its own
  flat-map art filmed in a small viewport and held in front of its spot.
- Still to come: the animations themselves need work (noted by the user), more strikes and
  reactions, and depth frames for chimeras and the serpent.

## Immediate priority

Return to the Mantis art randomization work. Continue elemental materials
(primary hide versus secondary overlay), coverings, special overlays and
patterns. No battle implementation or gameplay trait changes in this art pass.
