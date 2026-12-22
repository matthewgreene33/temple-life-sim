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
