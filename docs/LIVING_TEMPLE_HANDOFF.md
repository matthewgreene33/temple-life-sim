# Temple Life Sim — Living Temple development handoff
**Checkpoint: December 22, 2026.** Development branch `living-temple`, draft PR [#68](https://github.com/matthewgreene33/temple-life-sim/pull/68). Do not merge, publish an executable, or release without Matthew's explicit instruction. The user authorized pushing this source checkpoint, not a release.

## Latest verified checkpoint

Resume at the branch tip. Commit 7e3d6b6 registers sealed tools and gourds,
requires physical confiscation and separates local unsealing from arrivals.
The follow-up uses one arrival description for feed, notice to minds and
Chronicle. Keep the true release tile and actor. Never pick filler witnesses.

Next, migrate scripts/kin/ghosts.gd _guide to physical recovery and registered
treasure. For debt theft, crime.hide_loot clears the scheme before letters.tick_sell
normally sees it. That old sale loop would pay for every hidden item belonging
to the victim. A real sale needs the specific stolen ID, retrieval and a meeting
with the porter. Do not enable the label-based loop. Rerun strict Seasons and
replay on the new tip before release testing.

Source 4e9329af8fef1c97bd3b013cb243c7048c8dfd33 fixed the minute-2040
letter failure and the missing player stop in the journal. Read the latest
section of living-temple-validation.md and SIMULATION_INTEGRITY.md. Earlier
"in progress" notes below describe older revisions. Continue enforcing shared
custody and physical action completion. Keep the release gate open until
the entire suite and Windows playtest finish.

## Read this first

Matthew is creative/artistic lead; the development assistant is responsible for reliable simulation, engineering, testing, and continuity. The current mandate is **deeper, not wider**. Do not replace existing art or invent new rules without reason. Preserve Dot's integrated work. Never claim that a narrative line proves an event: corroborate it against actual entities, item identities, location, time, relationships or structured facts. Mark rumors, guesses, lies and bluffs separately. If a feature is not simulated, say so.

Start from the current remote head of `living-temple`, not main, an old export, or a previous handoff zip. Read `docs/living-temple-validation.md` (chronological test evidence and limitations), `docs/playtest-issue-status.md` (report status and release gate), and `docs/windows-playtest.md`. Inspect current code before modifying it. The raw original user F2 report folders were not available here; the issue ledger is not a claim every original report was processed.

## Agreed simulation rules

- Disciples can undress to simple undergarments; undergarments are not washed. Robes are real movable washable items. Laundry duty handles actual dirty robes. Chests hold more than robes and stay anchored to the map; no chest-moving implementation yet.
- Hands, sleeves, scabbards, chests and ground objects must track possession independently of legal ownership. Nothing teleports to storage merely because a feed line says it happened.
- The shared foreground/NPC-only ATB system advances one Season minute per battle minute. Full hands require a draw/swap or drop action (ATB/reaction as appropriate); using actual tools as improvised weapons is supported. Weapon disarms, kicks, recovery and pickup by a noncombatant must remain real on the world map.
- Talk To is one staged composer: intent, subject/details, tone, delivery, confirmation, editable earlier pieces and line preview. Lie/bluff choices are explicitly marked. NPC-to-player and NPC-to-NPC interactions use shared consequences and should be as interesting as player-initiated talk. Favours, meetings, negotiation, witnesses, evidence, promises and debts must refer to real states. Training together should meaningfully increase relationships.
- Art: preserve approved SDF species/materials/rigs, including GPU rendering. The new rendered starter serpents are integrated; later legacy art fallback still exists. Do not claim all beast families have the new injury art. Only Shell of Many Blades has the combined SDF injury atlas in both views. New art requires Matthew's review.

## What was delivered

The branch contains all earlier inventory/robe changes, battle-time/gear changes, Talk To work, Dot's incident negotiations, fire and medical handoff, combat-view integration and SDF injury work, and the Living Temple depth pass. Read the branch history for the exact commit sequence.

- Talk To: staged line construction, truthful and marked deceptive options, an NPC asking the player, threats/information exchange, favours, reciprocal debts, meetings, shared training and restitution/silence negotiations. Playable staged thief and witness scenes are included; hands-on interface review remains.
- Physical inventory: anchored chest storage, actual wardrobe/laundry, snacks, ground weapons, custody history and capacity. Legacy keepsake paths are partly mirrored rather than completely migrated.
- Combat: common ATB timing, actual physical hands, disarm/kick/recover, NPC fights, reinforcements, reconciliation of persistent beast part damage, physical trophy drops on supported cutting severs. Bystanders can collect. NPCs walk to collect, hand over and stow the same object; returning beasts track actual item custody. Blunt cripple does not generate severed trophy; leg injury changes actual movement rate. Core/hide rewards are generated upon death, not harvested from a corpse; no fully simulated beast inventory after leaving.
- World: real cat play with existing named cat rather than spawning replacements or inventing string, real stone lantern interaction, small animal companion movement/training, actual snacks, Night Blade's knife possession and map-local strike, structural cracks/repair signals, emergency fire response, F2 report with live battle state and paused ATB, deterministic blade IDs, atomic world-memory replacement.
- Season and save audit: the latest full headless seed 4242 ended normally on Day 7, 1,746 events, eight snapshots, 26 shared memories, 13 callbacks, 45 robe washes, 88 gear objects, 24 mirrored keepsakes and zero recorded snapshot errors. The real world-history file was written. Earlier run: Song Qing and Qian Ming independently picked up serpent core/hide and transported them to their chests; snapshots verified final custody. The final run did not naturally reproduce that event or cat play, which have separate controlled tests. A 964-minute save replay matched exactly. See validation document for earlier runs and focused test counts.

## Previous checkpoint priorities (superseded in part by the continuation below)

1. **Hall of Discipline:** `scripts/discipline.gd` currently searches an accused's chest/bedding but can magically find an absent suspect's carried item or a remote stash based on a clue. Rework investigation as real travel/inspection, witness approaches, separate follow-up searches, actual confiscation/custody and return. Keep evidence recorded at discovery time and don't relocate loot remotely at hearing. `scripts/crime.gd` personal chest/stash search already requires physical location and ledger; generic restitution remains older/abstract. Add controlled tests for empty chest/absent suspect, real stash, moving loot, capacity, wrong evidence, interrupted pursuit.
2. **Talk To depth:** expand incident replies both ways, real possession/witness evidence and relationship changes, avoid duplicate/telepathic testimony. Preserve staged composer and marked lies. Play actual thief/witness scenes, change earlier selector after preview, check favors and meeting arrival/absence; verify conversations cannot cause impossible handoffs.
3. **Inventory and narrative audit:** keep title and custody separate. Unify legacy keepsake paths, stash travel, confiscation, locks and chest capacity. Continue auditing daily/creative action descriptions (kite, pebble, pills, ghost hunt, inventions, cricket, etc.) and generated props. Visitors exist and petitions are task records, but some outcomes are still abstract; escort travel has structured participants and results but is not a generally walkable off-map world. Off-map assassination unsupported; Great Beast taming is not proven by pet training. Do not widen before grounding existing features.
4. **Battle/rendering:** manually test foreground and NPC-only interactions, clock parity, view transitions, SDF aiming/severing (other rigs unfinished), actual fractional movement, map visibility, cracked walls/repair, canopy clipping and F2 freeze/recording. Inspect on real graphics hardware.
5. **Release gate:** freeze candidate revision, import/parse and run all tests, triage failures, graphical Windows playtest and fresh Season. Start a fresh Season for changed rules; old saves can diverge. The full release gate has NOT passed. No new Windows build has been published from this checkpoint.

## Reproduction

Use Godot 4.x (local focused runs used 4.8; respect project/CI version). Run from repository root with isolated user data. The full gate is `tests/run.sh`; it imports, parses tracked scripts, boots main and runs tests, failing on engine/script errors. Full suite was not certified; an earlier interrupted exploratory suite exposed a Core Formation fixture issue later corrected in a focused rerun.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
godot --headless --path . --import
godot --headless --path . -s res://tests/run_tests.gd -- --filter=test_live_severed_trophy
godot --headless --path . -s res://tests/run_tests.gd -- --filter=test_cat_play
godot --headless --path . -s res://tools/watch_season.gd -- --seed=4242 --out=/absolute/path/to/audit
```

Additional targeted tests: `tests/test_real_beast_battle.gd`, `tests/test_beasts.gd`, `tests/test_beast_minds.gd`, `tests/test_crime_law.gd`, `tests/test_minds.gd`, `tests/test_save.gd`, `tests/test_bug_note.gd`, `tests/test_structures.gd`, encounter/wardrobe/ground-weapon tests. Check stdout for script errors even if a custom runner reports passing. Run a truly clean import after checkout. The older test driver emits an obsolete `broom` command warning; exact replay still passed.

## Prompt to resume

“Continue as lead developer of Temple Life Sim from the newest `living-temple` branch in matthewgreene33/temple-life-sim. Read docs/LIVING_TEMPLE_HANDOFF.md, the validation report and issue ledger. Matthew is creative/art lead. Preserve all inventory, Talk To, ATB, Dot, beast art and Living Temple work. Begin with physically grounded Hall of Discipline investigations and restitution, then deepen the existing systems and verify with controlled tests and full Season evidence. No fictional claims, no new build or main merge without approval. Keep the next checkpoint and test status accurate.”

## Continuation: grounded discipline and restitution (December 22)

Source candidate `c401a1a9b23874a78f707f64a0f1e62c015af24c` on
`living-temple` (local-equivalent tree `a96ce45e22e84403cd100af84231c0ad12995462`).
This is a development checkpoint, not an executable or release. The draft PR
remains open. The source candidate was frozen before regression runs.

- Search plans now have separate actions for obtaining a seal from the actual
  judge, walking to the accused's anchored bed, asking available people at
  conversation distance, and inspecting a reported hiding place. An empty chest is
  not proof of guilt or innocence. A witness's lead is not a discovery.
- The exact physical holder and container membership must agree. Discovery
  captures the item ID, site, tile, time, investigator, and subject. A full
  pouch leaves the discovered object at the site. A verdict cannot transport
  any item; recovered keepsakes are queued for a physical chest return.
- General legacy return plans, private recovery, ground pickup, chest storage,
  hide/plant actions and Talk To restitution now use checked custody transitions.
  A promised return only marks placement after successful chest deposition.
  Ownership does not change during recovery. Past theft records survive return
  so that return is not mistaken for acquittal. The log is a registered stash.
- Hall testimony requires physical presence or an actual prior interview,
  duplicate evidence is rejected, and hearsay is distinguished from direct
  testimony. The investigator interviews at most six nearest eligible people
  rather than selecting witnesses telepathically. The limit is a scheduling
  decision, not a new creative rule.
- Automated five-test Hall filter and all sixteen existing encounter tests
  passed with zero reported script errors; the player theft/log/return scenario
  also passed. The Hall tests include absent suspect and investigator, stale
  lead, wrong object, interrupted search, full pouch and full destination chest.
  These are controlled state-based tests, not claimed emergent Season events.
- Remaining: custody searches of a suspect's person (not implemented), seized
  evidence retry if investigator has no pouch space, broader chest lock behavior,
  actual in-person player investigator interaction, more original Talk To
  inspection and evidence options, legacy pickpocket and generic failed-route
  completion paths, return scheduling/backoff when chests remain full, full graphical
  playtest and complete release regression. Do not claim those are finished.

See the accompanying validation update for the final observed test/Season
status. Continue on the development branch; do not release or merge to main.

### Subsequent follow-up
The actual Woodshed log now has an explicit prop/access tile independent
of the generic scenic hiding coordinate. Players click that prop and walk
to the same registered stash tile as NPCs. The corrected hollow-log and
context-theft tests and five Hall checks passed. Talk To now supports showing
the exact marked keepsake or requesting to inspect it. A confirmed, physically
present inspection creates a historical custody observation, cannot pay
for silence or transfer the object, and does not count as a second witness.
The two new tests passed, including a stale preview after the item moved.
See validation for the complete first-candidate Season audit and the still
open full release gate.

### Outdoor attire and sect authority
Matthew requested a robe requirement in 99% of temples and flagged modern
"search warrant" terminology as tonally wrong. A separate deterministic draw
from the Season seed now creates the outdoor-robe precept in 99% of temples,
leaving the prior law-generation RNG stream unchanged. The rare exception
does not post or enforce it. Underwear indoors is allowed; dirty and padded
robes count as robes. An actual worn robe, walkable outdoor tile, and awake,
nearby Judge/Investigator with map visibility determine whether a fault can
be marked. The player receives a rule reminder without a remote punishment.
An excursion can receive one minor mark; returning indoors or dressing resets
that state. Sleeping, downed and actively fighting disciples are exempt from
being marked at that moment. NPCs can plan a return to their bed chest and
wear an existing robe, preferring clean if available; nothing is spawned.
This is a social precept, not an invisible navigation barrier.

The Hall's permission is phrased as the Discipline Elder's seal. The existing
variable that determines whether a temple requires this permission is retained;
the Investigator must petition the Elder in person and then separately go to
the actual chest. The seal is case permission, not a newly created inventory
object or proof of wrongdoing. The notice board, activity text and event logs
use sect terminology instead of modern legal paperwork.

Three focused attire tests (including a 10,000-seed distribution check) and
six Hall-related tests passed. These are deliberately controlled checks.
See the validation report for follow-up replay and Season status.

### Systemic integrity reform
Matthew requested fixing common causes rather than chasing individual bugs.
Read `docs/SIMULATION_INTEGRITY.md` before continuing. The first reform
centralizes checked item custody, rejects duplicate/stale/failed transfers,
adds a shared NPC arrival gate, moves loot reads and pickpockets off the
silent legacy mirror helper, and checks physical presence for chest theft.
The watch tool has strict minute-level auditing and a separate committed
custody trace. Batch compilation of all 289 eligible tracked GDScripts
passed; `PARSE_ISOLATED=1 tests/run.sh` preserves the slower per-process
diagnostic. The broad 40-test investigation/encounter/item/wardrobe filter
passed; it preceded the final trophy registration guard and watch trace
changes. Latest-source strict Season, trophy checks and exact replay must
still be verified. Gear/keepsake convergence and unregistered sealed vessels
are explicit follow-up migrations, not solved by a location-label workaround.
