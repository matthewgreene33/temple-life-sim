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

## Immediate priority

Return to the Mantis art randomization work. Continue elemental materials
(primary hide versus secondary overlay), coverings, special overlays and
patterns. No battle implementation or gameplay trait changes in this art pass.
