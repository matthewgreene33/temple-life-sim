# Temple Life Sim

An HD-2D wuxia temple life sim: *Dwarf Fortress meets Space Station 14, as Chinese temple life.*
This repository holds the **first playable slice**, built in Godot 4 with placeholder art.

The design lives in [`docs/`](docs/): start with [`systems-map.md`](docs/systems-map.md), then
[`npc-minds.md`](docs/npc-minds.md) and [`disciple-sprites.md`](docs/disciple-sprites.md).

## Opening it in Godot

1. Install **Godot 4.3 or newer** (the standard build, not the .NET one): <https://godotengine.org/download>
2. Open Godot, click **Import**, and pick the `project.godot` file in this folder.
3. Press **F5** (or the ▶ Play button at the top right) to run it.

The game opens on the **title screen**: **Load** (your saved Season, or the backup of the save
before it), **New**, **Options** (fullscreen, VSync, scale, volume, starting speed) and **Exit**.

**New** sets up the Season: temple **size** (small, medium, large), a **seed** with a picture of the
temple it grows, how many **disciples** (4 to 14) and **Elders** (0 to 4, plus the Prior), how many
**years of history** to live through first (0 to 100, 20 by default: events that grow out of each
other, so a quarrel leads to a duel, the duel to a bad arm and the arm to a lost place, all written
in the temple's annals, **T**, and clickable with All-seeing), and play or watch.
The **character maker** hand-makes people (name, Sister or Brother, place in the temple, age, home,
quirks, story, fighting, a legendary blade, any of the 16 traits, and their look on the real
layered sprite). Tick who joins the Season, and pick one to **play as**. Characters are kept in
`user://characters.json`; a save remembers the whole setup.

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
| **Crime loop**: a grudge ladder chosen by personality (cold shoulder, malicious rumours, kicking dust over a rival's chores, theft, framing, false accusations). Thieves **case the victim's routine** before striking (empty dorm, at night while they sleep, or pickpocketing a worn pendant at a meal), then stash the loot in one of this temple's generated hiding places. Clues: footprints, a **scent** left on the chest, a torn robe thread whose colour gives the rank, lock scratches, witnesses, gossip, people seen lurking, flour traps. Victims confront, report, search, steal it back, set a trap or let it go. Stashes get stumbled on (and returned, or kept) | `scripts/crime.gd` | §13, §14 |
| **Hall of Discipline**: each temple generates its own Precepts (strictness, proof needed, search seals, whether duels are forbidden, whether a false accuser wears the punishment), punishments per tier, an Investigator (not always honest) and a Ledger of Faults on the board. Wardens mark minor faults (napping, dusty duty rooms, missed prayer); marks add up. Complaints go to an evening **hearing** with evidence, testimony (friends lie), confessions and a judge biased by who they like. Sentences are acted out: kneeling (onlookers mock or bring water), copying precepts, sweeping, the Reflection Cave, expulsion down the mountain | `scripts/discipline.gd` | §12 |
| Gossip: witnesses pass on what they saw at meals and chats | `main.gd` → `share_gossip` | npc-minds §6 |
| **Temple focus**: each Season the temple centres its cultivation on something holy (the Great Buddha, a sword sealed in the mountain, an ever-burning lamp, a dragon pearl, a thunder bell), each with its own prayer blessing | `main.gd` → `FOCI` | design thread |
| **Combat** (rudimentary, auto-resolved): one exchange of blows per game minute, damage types (bruise, cut, internal injury, frostbite, burn), the Down state, fighting styles and generated signature moves. Nobody dies yet | `scripts/combat.gd` | §6 |
| **Legendary blades**: a couple of people carry named magic swords (frost, thunder-stun, blood-drinking, flame, jade) | `combat.gd` → `make_blade` | |
| **Duels**: hot-headed proud disciples with a grudge pin a CHALLENGE on the board; the duel happens at the Hour of the Monkey with a ring of spectators; honour, face and respect shift with the result. Friendly sparring in the training yard | `combat.gd` | §12, §13, §25c |
| **Training stations** round the grounds, not just the stance tiles in the yard: **wooden dummies** (striking), **plum-blossom posts** (footwork) and **stone weights** (strength), each placed as a small cluster in the open courtyard. At training time (13:00) the Elder who leads the drill **picks today's station** (the disciples' weakest skill, the Elder's own style, not the same as yesterday), says why and pins it on the board, then stands there and leads the drill from 14:10. Training at that station while the Elder is there learns 1.5× faster, and a finished set earns merit. Right-click a station (or E on its tile) to train there; an Elder can call a drill at one | `scripts/training_stations.gd`, `elders.gd` | |
| **Procedural beasts** (Forgotten Beast style): a base body (snake, toad, centipede) plus 1 to 3 stacked traits that change palette, add parts and moves: Darkness, Vampire, Horned, Frost, Flame, Iron Scales, Many-Eyed. The first one, always a snake, comes through the gate on day 2. The brave fight it, the timid hide | `scripts/beast.gd`, `combat.gd` | reference talk |
| **NPC minds** (npc-minds.md): 16 traits pushed to spikes, ranked values, loves/fears/covets and one obsession, a planned contradiction, quirks that show up as barks, a coping style, a voice. Six needs, twelve emotions that decay into mood and show as emote bubbles, memories that fade, grow opinions and slowly shift traits | `scripts/mind/mind.gd`, `data/mind/personality.json`, `quirks.json` | npc-minds §3-§5, §8 |
| **"Do everything" action library**: ~96 actions as JSON (chores, cats, ghost stories, pranks, sneaking to the village, inventing terrible techniques, kite flights, love letters, confessions, secret societies, blackmail, framing a rival...). Each lists tags, topics, needs, emotions, partner, risk, rumour text and lines. Utility scoring picks them from personality, needs, emotions, values and ambitions. Some are **gatherings** others join or watch | `data/mind/actions/*.json`, `scripts/mind/mind_system.gd` | npc-minds §1, §7 |
| **Witnesses, rumours and gossip**: people who see something appraise it (loves, fears, values, rivals), remember it and may catch rule-breakers. Rumours spread in chats, grow in the telling, get pinned on rivals by liars, and can reach the Prior | `mind_system.gd` → `_witnesses`, `gossip` | npc-minds §4, §6 |
| **Ambitions and schemes**: a Season ambition each (19 kinds), multi-step, where each step is reached by whichever method fits the person best (the honest ask, the sly steal). Humiliation can create a revenge ambition | `data/mind/ambitions.json`, `mind.gd` → `pick_ambition` | npc-minds §7 |
| **Distinct casts**: every person gets a one-line hook built from their spikes or is rerolled; the cast is balanced against coverage targets (bully, coward, saint, schemer, dreamer, clown, grump, romantic, zealot) and near-copies are rejected | `scripts/mind/mind_generator.gd` | npc-minds §9 |
| **Ranks and jobs**: Outer → Inner → Core → Elder. A daily duty rota mixes dusting with sweeping, carrying water and chopping wood; Inner disciples are sent to a hall (kitchen, works, discipline, scripture, healing) with its own job. Merit from chores, prayer, praise and lectures; the Prior posts **rank examinations** in the training yard and ties new sashes on the spot. Lay disciples keep their hair until a **head-shaving ordination** (or a jade-crown one, if the god forbids razors); friends who come are remembered, friends who don't are too | `scripts/progression.gd` | §2, §25, disciple-sprites |
| **Cultivation**: six skills that improve with practice (sweeping trains stance, water trains strength, wood trains striking...), the first sensing of qi, meditation filling layers of Qi Condensation → Foundation → Core, risky breakthroughs, **qi deviation** (coughing blood, a wild temper, or a rampage that seniors stop by sealing acupoints), meridians as a second health bar, techniques shaped by the temple's focus (and god's domains, once there is a god), teachers who correct students in the yard, treat deviations, and give **lectures** | `scripts/cultivation.gd` | §6, §10 |
| **The Season** (`scripts/season.gd`): a 6 to 9 day clock and a reason it closes. On the last day the **Great Bell** rings and an incense stick burns for two hours; whoever reaches the Mountain Gate in time **descends**. The Prior rings it early when things go badly (or the Elders vote if the Prior is Down or disgraced). **Ruin endings**: fire, the Guardian Array's seal breaking, a raid or army holding the hall, plague, schism, or the god turning away (Divine Favour falls to 0). An end-of-Season Chronicle summary lists every life, every hidden heart's goals and the big moments | `season.gd` | §1, §5, §15 |
| **Hidden hearts** (`scripts/hidden_hearts.gd`): eight secret antagonists with goals and ways to be found out. Planted Disciple (village contact, then night sabotage: Array stones, the altar sutra, poisoned tea, a defiled altar), Black Banner Inside Man (signals the raid, loots the offering box), Schism Leader (whispers a faction, then revolts), Carrier of the Restless Dead (corpse qi spreads, the taken rise at night, a cure takes days), Night Blade (smoke in the woodshed, a knife at a bedside), Gate Kicker (challenges disciples at the gate, confesses a secret when beaten), Yaoguai in Disguise (fox, snake, tiger or crane; tells, weak to the bell; spared or driven out), Petty Thief (the existing theft system). Witnesses and light sleepers add suspicion until the heart is **exposed** | `hidden_hearts.gd` | §15 |
| **Raids** (`scripts/outsider.gd`): the Black Banner Sect by night (by surprise over the back cliff if their inside man signalled) aiming for the altar or an Array stone, or an invading army at dawn with two days' warning. The brave defend, the rest hide; raiders torch halls and flee when beaten | `hidden_hearts.gd`, `outsider.gd` | §15 |
| **Why Scroll** (watch mode, All-seeing): press **why?** beside what somebody is doing, or beside how they feel about someone. It shows the reasons the game actually used ("Mostly", "Partly", "Despite"), each clickable, and the things said and done that built a feeling, dated. Memories, feed lines, injuries and broken things have **why?** too. Nothing is made up: where no reason was kept, it says so | `scripts/why/why.gd` | |
| Inspect panel, event feed, notice board, and an **All-seeing** toggle that shows traits, Fortune, memories, schemes and secret events | `scripts/ui.gd`, `main.gd` → `describe` | §24 |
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
| **I** | Go and see the Sacred Focus: the camera goes to it and its page opens, listing what you can see and why | Same |
| **O** | Switch between the diorama view (the lit HD-2D temple, on by default) and the flat map | Same |
| **Middle-drag** | Diorama: turn the camera round the spot you look at, and tilt it | Same |
| **[** / **]** | Diorama: turn the camera 45° | Same |
| **Shift+wheel** | Diorama: tilt, from almost level to straight down | Same |
| **Home** | Diorama: back to the usual view from the south | Same |
| **F3** | Frame-rate readout: FPS, average and worst frame time, 1% low, CPU time, draw calls | Same |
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
| Key / mouse | Does |
|---|---|
| Click a person | Inspect them (click a name in the feed to jump to them) |
| Click a dusty floor tile | See the footprints on it (who left them is only shown in All-seeing) |
| Click the notice board, or **N** | Read the notice board |
| **Space** | Pause / resume |
| **1**–**6** | Speed: 1x, 2x, 4x, 8x, 16x, 32x game minutes per second (1x ≈ 24 real minutes a day) |
| **Tab** | All-seeing view (watch mode's "god view") |
| **F** | Follow the selected person |
| WASD / arrows / right-drag, mouse wheel | Pan and zoom |
| **R** | Start a new Season (new temple seed, same New Game setup) |
| **Esc** (nothing selected) | Menu: resume, save, options, back to the title screen, quit |
| **B** | Summon a beast now (a watch-mode "nudge", §24b) |
| **G** | Ring the Great Bell now (start the Descent) |
| **H** | Start the Season's raid now |

To replay a Season, select the `Main` node in `scenes/main.tscn` and set **Season Seed** in the Inspector.

### Instruments and music

Fifteen Chinese instruments live in the temple: flutes (dizi, xiao), fiddle (erhu), lutes (pipa, ruan),
the suona horn, the sheng mouth organ, the bangu drum and the wooden fish, which you **hold**; and the
guqin, guzheng, yangqin, bianzhong bells, hall drum and gong, which are too big to carry, so you
**drag** them (right-click it, **Drag it**; walk, and it follows behind you; **Let go** from your own
menu) and play them where they stand.

- **Play a MIDI song.** Right-click yourself while holding an instrument (or right-click a big one)
  and choose **Play a MIDI song...**: a Windows Explorer file picker opens; pick any `.mid` file and
  it plays through that instrument's sound font, heard from where you stand.
- **Join in.** Anyone else with an instrument nearby can **Join** the music. The song's parts are
  shared out: drums take the percussion, low instruments the low parts, and one player alone plays
  every part at once.
- **Sound fonts.** Twelve instruments ship with a real SoundFont in `assets/soundfonts/` (the nearest
  instruments from GeneralUser GS, see the README there); the guqin, bangu and gong use voices built
  in code. To use your own, put a SoundFont named after the instrument in `user://soundfonts/` (on Windows,
  `%APPDATA%\Godot\app_userdata\Temple Life Sim\soundfonts\`), for example `pipa.sf2` or
  `guzheng.sf2`. Its first preset is used.
- **NPCs** have no MIDI files, so they play **generated Chinese music**: pentatonic modes, four-phrase
  tunes, ornaments in each instrument's style, and heterophony when several play together. The tune's
  mood follows theirs. Some compose pieces of their own and play them again later.
- **What it does:** listeners enjoy it (or don't), remember it and warm to the players; playing
  together builds friendships; practice improves your playing (beginners hit wrong notes); loud music
  at night wakes the dormitory and earns grudges.
- **Background music.** Five peaceful pieces (dizi and erhu, xiao and guzheng, temple bells...) play
  in a shuffle while the temple is at peace. A Great Beast, a duel or real fight, a fire, a panic, the
  battle screens, or disciples playing real instruments fade it out; it comes back after a quiet
  spell. They are rendered by `tools/render_calm_music.gd` into `assets/generated/music/calm_*.wav`.

The code is in `scripts/music/` (see `music_system.gd` for the overview).

### Debug testing menu

Press **F1** (or the **`** key) during a Season to open the debug menu on the left. It spawns any of
the fifteen instruments beside you (tick **Put them straight in my hands** to get the small ones in your
hands), spawns all fifteen at once, or removes whatever it spawned. The game keeps running while it is
open. To add more buttons, see `add_section()` in `scripts/ui/debug_menu.gd`.

### Bug reports and notes (F2)

Press **F2** during a Season to write a bug report, idea or comment. The game pauses and takes a
screenshot of the moment you pressed it; **Save** (Ctrl+Enter) writes a folder under
`user://bug_reports/` (on Windows: `%APPDATA%\Godot\app_userdata\Temple Life Sim\bug_reports`,
or press **Open reports folder**). Each folder holds `report.md` (your note, the day and hour, seeds,
who you play and who is selected), `screenshot.png`, `recent_events.txt` (the last 200 events, secret
ones included), `recent_inputs.txt`, `people.txt` (where everyone is and what they are doing),
`selected.txt`, `season.json` (a save of that exact moment) and the end of Godot's log. Esc or F2
closes it without saving. See `scripts/ui/bug_note.gd`.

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
scripts/progression.gd Ranks, jobs and duty rota, merit, exams and promotions, ordination, lectures
scripts/cultivation.gd Skills, qi and realms, meditation, breakthroughs, qi deviation, techniques, teaching
scripts/beast.gd       Procedural beasts: base bodies, stacked traits, behaviour, layered placeholder drawing
scripts/lines.gd       Barks and catchphrases in the house broken-translation voice
scripts/ui.gd          Clock bar, speed buttons, feed, inspect panel, notice board popup
scripts/mind/          NPC minds: mind.gd (one person), mind_system.gd (gossip, gatherings, outcomes),
                       mind_generator.gd (distinct casts), mind_data.gd (loads data/mind/)
data/mind/             Personality tables, quirks, ambitions, and the action library (one JSON array per file)
scripts/ui.gd          Wires the UI together: watch bar, feed, toasts, hint line
scripts/ui/            Clock dial, inspect panel + portrait slot, notice board/journal, pause filter
scripts/player/        The player character (a Disciple the player drives)
scripts/watch/         Play/watch mode, camera, auto-director, what the player knows, the shroud
scripts/music/         Instruments, MIDI and SoundFont reading, built-in voices, generated music, playing together
docs/                  Design documents
```

## Next steps (from systems-map.md §21)

- Room temperature (§4b), now in the design.
- Every temple's Sacred Focus is its own model in the diorama (press **I**): eleven kinds, shaped by
  its origin story, its god (sacred animal, plant, colour, number, domains, temper), its founder, its
  disasters and its wealth (`scripts/worldgen/focus_design.gd`, `scripts/render/temple_foci.gd`,
  `scripts/render/focus_details.gd`).
  The centrepiece itself also differs from temple to temple (posture, blade, bell profile, trunk and
  so on: `SHAPES` in `focus_design.gd`), and its page describes that shape.
  It is assembled from generated parts (plinth, backdrop, freely varying proportions:
  `focus_kit.gd`) and shrunk to fit its alcove if the parts add up too large.
- The diorama view (**O** in a Season) shows the live temple and its people in the HD-2D lit
  scene (`scripts/render/diorama_view.gd`, see [`docs/hd2d-rendering.md`](docs/hd2d-rendering.md)). It has
  curved roofs that fade to show inside and layered foliage. Next: animals, items, fire and emotes in 3D.
