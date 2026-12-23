# Living Temple development checkpoint

The goal of this reform is that a story on the feed follows actual state changes. Keep the simulation's current scale and deepen existing systems before introducing new ones.

## Integrated

- PR #67's incident-negotiation work and Dot's implementation checkpoint (including the SDF injury atlas, emergency response, care referrals, and conversation staging).
- Anchored personal chests, robes with their own pockets, undergarments, laundry work on the map, real equipment identities, and the separate active/secondary grip. Recovery, storage, loss and death change actual custody.
- A witness can accept a promise of restitution or a chore, or ask for evidence. Each witness checks only their own promise. The owner checks the claimed permission in person. A lie remains a lie even if the exchange temporarily ends suspicion.
- Shared history records actual training, meetings, promises and social incidents. Conversation callbacks refer to those records. A reservation is not payment until the actual deal completes.
- A world minute is spent for each battle turn. An ordinary passer-by may pick up a sword that an NPC loses during combat. Poor or unusable anatomy gates attacks, weapons, and mobility.
- Emergency responders walk to the well with the actual bucket. Fire and gardening use the same water count. An unsafe hall preserves only unissued food at a safe shelf.
- Animal companions follow paths and stay when trained. The same animal is drawn in the map and diorama. Pet acquisition requires an actual present animal. Death clears the pet record.
- Portable pickle snacks are real gear objects, paid for from the kitchen stores, usable only before expiration. Sharing consumes the single item and reduces both disciples' hunger. A disciple without a snack cannot choose the old share-food action. A player can pack, eat, or share one through map context menus.
- Saves now check physical gear custody, animal state and the legacy keepsake ledger as well as social commitments. Because saves replay a journal rather than serialize the entire sim, an older save can drift across simulation-rule changes.

## Verified season, seed 819 (source 6260a75)

Godot 4.8 headless, ordinary watch mode, one simulation minute at a time. The enhanced audit tool was used; this run precedes the portable snack change and was what exposed the false bun story.

| Evidence | Value |
|---|---:|
| End | Day 5, early descent, Guardian Array failing |
| Events logged | 1,279 |
| Daily snapshots including start/end | 6 |
| Shared-history events | 22 |
| Completed callback conversations | 10 |
| Robe washes | 14 |
| Gear objects at start/end | 87 / 88 |
| Keepsakes recorded in containers | 22 |
| Duplicate gear, chest capacity, pouch custody or pet owner audit errors | 0 |

Examples from the log:

- Day 1 7:54 p.m.: Qian Wen's room-dusting commitment marked kept.
- Day 3 8:06 a.m.: Zheng Dong washed a robe at the well. At 8:26 a.m. he put a clean robe into Song Ming's chest.
- Day 4 8:10 a.m.: Pang Tao washed a robe; at 8:24 a.m. he put a clean robe into Song Ming's chest.
- The two temple cats were real animals throughout this run; no adoption happened during this seed.
- Day 1 3:39 p.m.: Feng Jing supposedly shared a bun with Zhou Zhen. The old implementation did not debit food or require a carried item. This is the specific defect addressed by the subsequent portable snack change.

Focused reruns after the pet/fire commit passed 6 emergency tests and 3 pet tests. The later snack custody test and physical save-fingerprint test each passed. Earlier focused runs also passed the staged encounter, wardrobe, battle and restitution cases. The entire suite has not yet been verified on the final combined revision. Smoke launches of the preceding Windows export were successful, including both staged Talk To roles.

## Remaining constraints

- Gear and older keepsakes still have separate underlying representations. Their custody is mirrored and checked, not fully migrated to one database.
- SDF visual severing currently covers the specific Shell of Many Blades anatomy in the injury atlas. Other procedural families require their own actual loss geometries. Their combat state must not be confused with verified art.
- The small animal system does not implement the broader Great Beast taming feature, and player pet acquisition/training interfaces still need work.
- Portable snacks are deliberately limited to preserved pickles. Full portable cooked meals, food preparation, food trading, and spoilage presentation need their own design pass.
- The audit checks invariants at snapshots and the tested scenarios, not all story text or every intermediate minute.
- The full existing 4.3 CI suite should be checked independently against the tested 4.8 export.

Run the audit from the project root:
```sh
godot --headless --path . -s res://tools/watch_season.gd -- --seed=819 --out=/absolute/path/to/evidence
```

Read the daily snap JSON, feed JSONL, and ending report together. Claims about rumors, aspirations, lies and omens are beliefs or speech, not necessarily literal events.

## Second complete Season, seed 4242 (source aa73d4d, before blade identity/knife refinements)

| Evidence | Value |
|---|---:|
| End | Day 7, normal yearly Rite of Descending |
| Events | 1,814 |
| Snapshots, including start/end | 8 |
| Gear objects start/end | 87 / 87 |
| Keepsakes in containers | 24 |
| Robe washes | 44 |
| Shared-history events | 44 |
| Completed callback conversations | 25 |
| Audit disagreement count | 0 |
| Animals at end | 2 temple cats, 1 owned crane, 1 owned frog |

Day 1 at 6:55 p.m., Gao Rui befriended a crane named Dumpling (owner 3). Day 2 at 9:10 a.m., Lin Tao befriended a very large frog also named Dumpling (owner 5). The two lessons at 9:40 a.m. and 4:00 p.m. are backed by the animal's actual lesson count of 2 and its map tile in all later snapshots. These are small animal companions, not Great Beast taming. Four room-dusting commitments were kept in this run. The two runs did not establish every generated story as physical reality.

## Latest focused validation

On the food-sharing revision, 16 incident-conversation tests, 7 dropped-weapon tests, 5 visual-injury tests, 4 wardrobe tests and 2 snack-custody tests passed. The snack tests cover NPC's actual gift and the player's timed packing and consumption, including same-item custody. The broader save check initially found three replay fingerprint failures. A direct before/after diff isolated the cause to legendary blade IDs using a process-global counter. The fix (4fa0306) derives the identity from the seeded RNG state. One ID regression test and four restore/checksum tests passed after the fix, including the 962-minute replay. The older test driver still emits warnings about the obsolete journal command 'broom'; its feed and checksum nevertheless match.

The Night Blade's assigned knife is now a real small Gear object, can be held or carried in a sleeve, and uses the ordinary tool attack rules in battle. It cannot strike an off-map target or resolve a strike without possessing that knife. A successful attack drops that same item on the map and only records a death if the target actually died. The generic knife-under-pillow quirk no longer invents a weapon.

## More narrative grounding still needed

- Visitors are real Visitor nodes and petition assignments are actual task records. Some petition results (child, red string, pears, granary creature) are currently abstract outcomes; they are not evidence of separately simulated items or NPCs.
- Escort journeys have structured participants, route, injury and result data. The world outside the temple is not generally a fully walkable physical map. Mountain exploration reports are generated findings, not ground objects.
- The Night Blade fix does not build off-map assassination. That would need structured off-map encounters and location evidence, not stale map coordinates.
- Creative actions such as kites, strange pills, ghost hunting and inventions still contain textual details that need physical-system passes. Treat them as unverified until connected to objects or actual entities.

## Local follow-up pass after the build hold

Read `docs/playtest-issue-status.md` for the evidence/remaining graphical checks
by issue. No new export, remote push or main merge was made in this follow-up.
The final pre-follow-up seven-day seed 4242 audit recorded 88 gear items, 24
mirrored keepsakes, 45 history events, 24 callbacks, 44 washes and zero reported
snapshot invariant errors. These numbers are not a certification of every
narrative or runtime minute.

The subsequent local changes distinguish blunt breaks from cutting severing,
make leg damage change the actual map traversal cadence (including verified
one-tile-per-four-minutes grounded crawling), and route real crack/repair state
to the diorama shader without changing wall collision prematurely. Partial
cracks still require GPU review. The F2 report window freezes foreground ATB
and captures the actual battle state, inventory, and dialogue context.
The broad regression exploration was stopped after 16 passes and one preset
failure; the isolated failing preset passed when played via the existing
100-qi strike action instead of waiting for the 500-qi bar. It was not a frozen
revision certification, and the full release gate is still open.

The stone-lantern pastime now searches actual map prop locations, faces the
real target on arrival and aborts its completion if a lantern is no longer
adjacent. Other object-heavy creative actions remain candidates for physical
implementation rather than assuming their narrated effects occurred.

### Physical beast trophy and crime follow-up

Real supported ATB cutting sever events now create one actual map item and
a physical ItemWorld record on each sever (foreground or NPC-only battle).
Repeated synchronization does not duplicate the trophy. Ownership is an award,
not possession; a bystander may collect it during an active fight. A disciple
who receives or recovers a trophy has to walk to their own chest to store it.
An honest finder's trophy handoff requires adjacency and recipient pouch space.
A returning beast uses the actual ground tile, carrier, or verified chest for
its exact target, not the awarded owner's current position.

Eleven real-beast battle scenarios passed together, followed by a separate
NPC-only sever regression (1/1). Trophy-path scenarios passed 3/3 (blunt
break, NPC movement and storage, physical handoff); the earlier ground pickup
and beast reclaim focused checks each passed. The new crime search regression
also passed: an absent person's pocket cannot be discovered by inspecting a
chest or mattress, and actual hidden loot is only discovered at its tile.
These are constructed test cases, not a claim that all occurred naturally in
a Season. Core/hide are still generated on death; no physical corpse harvesting
is simulated. Limb/eye trophies, hidden stash scenting, chest lock breaking,
and fully physical beast-carried inventory outside the temple are not included.
Other legacy keepsake return/restitution still abstracts transport after a
correct discovery. No build or remote push was made.

### Latest full Season (seed 4242)

The local watch-mode run ended naturally at the Day 7 Rite of Descending.
There were 1,679 recorded events, eight start/day/end snapshots, 35 shared
memory events, 13 callback conversations, 37 robe washes, 88 gear objects,
26 mirrored keepsakes at the end, and zero recorded snapshot disagreements.

Actual emergent trophy chain: the Burning Frost Serpent died on Day 2 at
3:34 p.m. Its two generated rewards stayed in the Main Courtyard. At 3:37
p.m., Song Qing collected the beast core and Qian Ming collected the hide.
Song Qing deposited the core at 3:50 p.m., and Qian Ming deposited the hide
at 3:51 p.m. Both are listed in the respective disciple's actual chest at
the final snapshot. No cutting-sever trophy was observed in this natural
run; those are verified separately in the battle scenarios.

The run also exposed a world-memory save error at the end. The temporary
file was written but the relative rename failed. The local follow-up uses
an absolute replacement without deleting the old history first. Two
focused world-memory tests passed (carry-forward and nested overwrite);
the final full Season was on the pre-persistence-fix revision, so the
actual full ending on the fixed revision still needs a repeat. Other
outstanding issues include the Hall's abstract search of an absent
accused's pocket and cat play's replacement animal/string assumptions.


### Actual temple cat pastime

The subsequent local pass removes replacement cat spawning from the cat
pastime. A disciple chooses a reachable existing temple cat, walks to it,
and only starts if a cat is actually nearby. The specific participant is
reserved for the activity and must still be alive and adjacent at the end;
the log names that cat and no longer invents a string. No cat means this
pastime is unavailable. The cat reservation and expiry now participate in
the replay fingerprint. The focused test passed, including no replacement
spawn, no reward after separation, real completion and no eligible action
after all cats are removed. General wildlife search and cricket capture
still have different, partly abstract mechanics.

### Final Season rerun after persistence and cat fixes

The final seed 4242 run ended on Day 7 normally. It recorded 1,746 feed
events, 26 shared-history events, 13 callbacks, 45 washes, 88 gear objects
and 24 mirrored keepsakes, with no recorded errors across eight snapshots.
No trophy or cat-play completion occurred in this run; the preceding
Season and controlled cases provide that evidence instead. The engine
produced no script errors or world-memory warning, and the actual nested
world_memory.json file was created. The exact save/replay regression also
passed on the final source (964 minutes replayed, exact); only the legacy
test driver's obsolete broom command warning remained.

## Grounded Hall continuation (source candidate c401a1a)

Godot 4.8 headless. Candidate tree a96ce45e22e84403cd100af84231c0ad12995462
matched the development branch commit exactly. Focused results: five Hall
checks, sixteen encounter checks, the player theft/return scenario, ground
pickup/recovery, absent-suspect search, hearing, and the 964-minute exact
save/replay passed. The broader player and wardrobe exploration initially
revealed a failing hollow-log fixture and also exposed a real map mismatch:
the generic HIDE_SPOT can be assigned to a scenic region; the actual log is
a Woodshed prop. The subsequent fix routes both player and NPC actions to
the actual prop's adjacent access tile; log, context-theft and Hall reruns
passed. A sleeping test actor is explicitly awakened before searching.
The latest Talk To follow-up supports voluntary marked-item inspection,
captures historical custody (not a new theft witness or transfer), and
tests cancellation, duplicate prevention, moved items and report retention.
The two new inspection tests passed on the follow-up source.

### Completed Season for the first candidate (seed 4242)

- Day 7 normal Rite of Descending, elapsed simulation minute 9660.
- 1,820 events; eight snapshots; zero recorded snapshot invariant errors.
- 88 gear objects, 24 mirrored keepsakes, 45 robe washes, 26 shared memories,
  12 callback conversations at the final snapshot.
- A wine complaint and hearing occurred naturally; no matching natural
  theft-stash confiscation occurred. The controlled tests, not the feed,
  establish those theft investigation mechanics.
- This Season predates the log-location and marked-item Talk To follow-up.
  It is not evidence of a complete Season on the subsequent code.

### Release gate status

Import completed on the first candidate, then the all-script parsing stage
was interrupted when the subsequent hollow-log issue was found and fixed.
Exploratory failed/partial runs do not certify the final tree. A fresh,
complete regression, fresh Season on the newest rules, and graphical Windows
playtest remain required. No release or main merge was performed.

### Sect attire and authority checkpoint
- Three focused outdoor-robe tests passed, including 10,000 seeded rule draws,
  a permissive temple, unwitnessed/witnessed exposure, repeat prevention and
  real spare-robe custody. The live player journal test walked through the
  dormitory to outdoors without a robe and replayed the active excursion at
  minute 6 exactly. The existing 964-minute replay also passed on the
  attire/seal source, with its pre-existing obsolete broom command warning.
- Six Hall-related tests passed, including a new in-person seal petition test.
- Subsequent private-search fix: chest contents and capacity query actual
  ItemWorld membership instead of legacy location labels, and a private
  search checks chest presence on start and completion. New targeted
  test passed (initial fixture incorrectly assumed its generated item
  started in a chest; corrected to deliberately supply stale labels).
- Broader regression started after that fix. A new watch-mode Season on
  the preceding attire/seal source is in progress. Neither establishes
  a finished release gate on the subsequent private-search source.

### Systemic integrity source candidate
The preceding robe/seal Season (seed 4242, before private-search changes)
ended normally on Day 7, minute 9660, 1,820 events. All eight snapshots
reported no audit errors; final counts were 88 gear, 24 keepsakes in
containers, 45 washes, 26 memories, 12 callbacks. No new natural robe
violation was claimed. The six-test chest filter passed on the private
search source, including the corrected stale-label fixture.

The first systemic candidate passed a 40-test targeted batch (Hall,
Talk To encounters, custody, player searches, theft, pickpocket, wardrobe,
and failed-walk protection), without reported engine/script errors.
The batch ran before the final trophy-registration guard and watch trace
changes. Batch compilation of 289 eligible tracked scripts on the extended
candidate returned zero failures. An initial strict Season run from a fresh
worktree was interrupted because generated WAV import metadata was missing;
it is not clean evidence. The worktree was then imported normally and the
latest-source strict rerun started. The older release gate was interrupted
at parse to avoid spending time certifying superseded code. Full completion
and graphical release playtesting are not certified.

### Verified mail and arrival checkpoint 4e9329a

Godot 4.8 strict watch, seed 4242, reached Descent on Day 7 at minute
9660. The minute-by-minute audit completed and all eight snapshots had
empty error arrays. The feed recorded 1,781 entries. The independent
transfer trace recorded 17 porter-bag to chest deliveries, including six
at minute 2040 where the previous revision failed. Final snapshot contained
45 registered items in containers, 88 gear objects, 38 washes, 31 shared
memories and 16 callbacks. No theft transfer was observed in this run.
These are summarized observations from the test environment.

The five focused checks passed, including forged letters, debt, full-chest
retry, duplicate delivery, the 964-minute exact journal replay and the
six-minute active outdoor excursion replay. The older test driver still
warns about its obsolete broom command. Mail delivery is a scheduled
inventory transfer. The porter does not yet walk to each bed. The previous
full gate was stopped after 41 passing tests when the source changed.

## December 22 — physical seals and Chronicle

Godot 4.8 headless at 7e3d6b6 passed 13 tests with filters seal,
test_letter_custody, test_live_severed_trophy, test_spill_stains and
test_every_beast_arrives. The confiscation fixture verifies remote denial,
nearby custody, stale access denial and ItemWorld integrity. Release checks
the tile, a separate Chronicle event and unchanged gate notice count.

The follow-up passed all five tests matching test_every_beast_arrives,
test_partial_seals, test_every_voice, test_all_templates and test_show_opens.
This includes two reruns. Arrival records check location, tile and absence
of invented actors. The scroll smoke test does not establish visual quality.
The earlier strict Season and replay predate these changes. Full release
regression and Windows playtest remain open.
