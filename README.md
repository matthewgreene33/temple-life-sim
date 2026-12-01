# Temple Life Sim

An HD-2D wuxia temple life sim: *Dwarf Fortress meets Space Station 14, as Chinese temple life.*
This repository holds the **first playable slice**, built in Godot 4 with placeholder art.

The design lives in [`docs/`](docs/): start with [`systems-map.md`](docs/systems-map.md), then
[`npc-minds.md`](docs/npc-minds.md) and [`disciple-sprites.md`](docs/disciple-sprites.md).

## Opening it in Godot

1. Install **Godot 4.3 or newer** (the standard build, not the .NET one): <https://godotengine.org/download>
2. Open Godot, click **Import**, and pick the `project.godot` file in this folder.
3. Press **F5** (or the ▶ Play button at the top right) to run it.

The first import takes a few seconds while Godot builds its `.godot/` cache. Nothing else needs
setting up: there are no plugins, and all art is drawn in code.

> This slice was written without a Godot editor to test in, so expect a small fix or two on first
> open. If something errors, the **Debugger** panel at the bottom names the file and line.

## What's in the slice

You watch a generated temple live its days (the "watch mode" from systems-map.md §24b).

| System | Where it is | Design ref |
|---|---|---|
| A temple: Hall of the Great Buddha, two dormitories, refectory, woodshed, courtyard, notice board, mountain gate | `scripts/temple_map.gd` | §22 |
| Twelve generated people (Prior, cook, incense keeper, nine outer disciples) with spiky traits, quirks, coping style, backstory, sandals and marked belongings | `scripts/cast_generator.gd` | §23, npc-minds §3 |
| Utility-AI minds: goals scored from needs, duty, the clock and personality, turned into walk/act plans | `scripts/disciple.gd` | npc-minds §7 |
| The temple clock (twelve double-hours plus modern time) and a daily routine the Prior pins on the notice board with a duty rota | `scripts/main.gd` | §25 |
| Dust that builds up indoors, a dusting rota, and footprints left in dust | `temple_map.gd`, `disciple.gd` | §9, §14 |
| Morning prayer that grants hidden **Fortune** for the day (cleaner altar and fresh incense help), which quietly tilts every roll | `main.gd` → `grant_fortune`, `roll` | §8 |
| Breakfast seating: people pick seats by who they like, proud people have "their" seat, eating together builds affection, spills near the Elder, mocking and helping | `main.gd` → `choose_seat`, `meal_finished` | §8, §13 |
| One old grudge that grows (rumination, jealousy at the Prior's praise, mockery) until a petty disciple steals from their rival during an event, hides it in the woodshed, and the victim discovers it at bedtime, reads the footprints, asks the dusters and pins a LOST notice | `main.gd` → theft section | §13, §14 |
| Gossip: witnesses pass on what they saw at meals and chats | `main.gd` → `share_gossip` | npc-minds §6 |
| **Temple focus**: each Season the temple centres its cultivation on something holy (the Great Buddha, a sword sealed in the mountain, an ever-burning lamp, a dragon pearl, a thunder bell), each with its own prayer blessing | `main.gd` → `FOCI` | design thread |
| **Combat** (rudimentary, auto-resolved): one exchange of blows per game minute, damage types (bruise, cut, internal injury, frostbite, burn), the Down state, fighting styles and generated signature moves. Nobody dies yet | `scripts/combat.gd` | §6 |
| **Legendary blades**: a couple of people carry named magic swords (frost, thunder-stun, blood-drinking, flame, jade) | `combat.gd` → `make_blade` | |
| **Duels**: hot-headed proud disciples with a grudge pin a CHALLENGE on the board; the duel happens at the Hour of the Monkey with a ring of spectators; honour, face and respect shift with the result. Friendly sparring in the training yard | `combat.gd` | §12, §13, §25c |
| **Procedural beasts** (Forgotten Beast style): a base body (snake, toad, centipede) plus 1 to 3 stacked traits that change palette, add parts and moves: Darkness, Vampire, Horned, Frost, Flame, Iron Scales, Many-Eyed. The first one, always a snake, comes through the gate on day 2. The brave fight it, the timid hide | `scripts/beast.gd`, `combat.gd` | reference talk |
| Inspect panel, event feed, notice board, and an **All-seeing** toggle that shows traits, Fortune, memories, schemes and secret events | `scripts/ui.gd`, `scripts/ui/`, `main.gd` → `describe` | §24 |

### Play mode and watch mode

The Season starts in **play mode**: you are a new outer disciple (gold marker), with a bed, a
belonging, and a line on the duty rota like everyone else. Press **P** to switch to **watch mode**,
where your disciple runs on autopilot and you get the god view (§24b). The choice is remembered
when you start a new Season.

| Key / mouse | Play mode | Watch mode |
|---|---|---|
| **WASD** / arrows | Walk (4-way, tile by tile). While paused: pan | Pan |
| **E** | Interact: talk, read the board, kneel on a cushion at prayer, sit at a bench at a meal, dust a dusty floor, light incense, train, sleep in your bed, sit by the well | |
| **Space** | Pause. The temple holds its breath: you can pan, zoom and inspect, but not act | Pause |
| **1**–**6** | Speed (play mode stops at 4x) | Speed 1x to 32x |
| **.** | | Skip to the next scheduled event (stops early if something big happens) |
| **G** | | Auto-director: the camera cuts between highlights, with "meanwhile" shots between |
| **Tab** | | All-seeing (traits, schemes, secret feed lines) |
| **C** | Camera back to you | |
| Click a person | Inspect (only what you know) | Inspect (fair view, or everything with All-seeing) |
| **F** | Follow the selected person | Follow |
| **N** / **J** | Notice board / your journal | Notice board / journal |
| Right-drag, wheel | Pan, zoom | Pan, zoom |
| **R** / **B** | New Season / summon a beast | |

**What your character knows (§24d).** In play mode the feed shows what you saw: news from
elsewhere arrives later marked *(heard)*, and secrets never arrive. Rooms you have never entered are
shrouded. The inspect panel learns people the way you would: names when you get close, their
spikiest traits first as you spend time near them, habits after a while, how they feel about you,
and rumours you have heard.

**The notice board (§25b).** Read it (N, or E at the board), set **Remind me** on any event for a
chime an hour before, and post your own notice while standing at the board: an invitation to tea
(people who read the board decide whether to come, by how much they like you), a LOST notice, a
CHALLENGE to a duel, or free text.

To replay a Season, select the `Main` node in `scenes/main.tscn` and set **Season Seed** in the Inspector.

### What to watch for

At 8x or 16x speed, with All-seeing on, a Season usually shows its first theft within two or three
game days: look for the red **Scheme** line in someone's inspect panel and the `(secret)` lines in
the feed. With All-seeing off you only see what a bystander would: the LOST notice, the victim's
reaction, and footprints in the dust.

## Code layout

```
project.godot          Godot project settings
scenes/main.tscn       One node with scripts/main.gd; everything else is built in code
scripts/main.gd        The simulation: clock, schedule, notice board, feed, seating, gossip, theft, input, inspect text
scripts/temple_map.gd  Tile grid, rooms, furniture, dust, footprints, pathfinding, placeholder drawing
scripts/disciple.gd    One person: state, the utility-AI mind, plans, placeholder drawing
scripts/cast_generator.gd  Names, traits, quirks, items, beds, and the seeded rivalry
scripts/combat.gd      Fights: exchanges, duels, sparring, beast encounters, styles, moves, legendary blades
scripts/beast.gd       Procedural beasts: base bodies, stacked traits, behaviour, layered placeholder drawing
scripts/lines.gd       Barks and catchphrases in the house broken-translation voice
scripts/ui.gd          Wires the UI together: watch bar, feed, toasts, hint line
scripts/ui/            Clock dial, inspect panel + portrait slot, notice board/journal, pause filter
scripts/player/        The player character (a Disciple the player drives)
scripts/watch/         Play/watch mode, camera, auto-director, what the player knows, the shroud
docs/                  Design documents
```

## Next steps (from systems-map.md §21)

- Ring 2: the Discipline Hall and Precepts, reporting and confronting a thief, finding the hidden item.
- Room temperature (§4b), now in the design.
- Swap the circles for the layered disciple sprites (disciple-sprites.md §12, step 1) in an HD-2D lit scene.
