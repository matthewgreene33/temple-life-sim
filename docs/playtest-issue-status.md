# Living Temple: playtest issue status (2026-12-22)

This is a working issue ledger from the integrated Dot checkpoint, the current
Windows playtest checklist, and the local regression/audit runs. It is not a
verbatim inventory of the user's original F2 report folders: those raw folders
are not available in this checkout. "Implemented" means source behavior exists;
"verified" means the specified automated scenario actually passed. A graphical
check remains necessary for rendering and UI behavior. No new build is authorized.

| Area / report | Current source status | Verification / remaining work |
|---|---|---|
| December 21–22 playtest, idle turns and NPC moonwalking | Player and NPC activities now share a facing target across the flat map and diorama. Talk To faces both speakers. Idle retains diagonal travel until an interaction turns the character. | Headless tests checked the diorama sprite direction, dummy, serving shelf, NPC seat, conversation and journaled turn. Recheck under camera rotation on Windows. NPC moonwalking during travel remains unconfirmed. |
| Talk To staged construction, editable earlier fields, lie/bluff markers, negotiation | Implemented | Focused encounter suite 16/16; hands-on review of dropdowns/preview still needed |
| Sick disciple asks for help; tell actual physician | Implemented | Check the in-person handoff and actual treatment in a Season |
| Fire witnesses ignore the danger or extinguish from afar | Implemented physical alarm, routine interruption, bucket pickup, well refill, movement and douse checks | Six emergency cases passed; test blocked route, simultaneous responders and actual map visuals |
| Refectory damaged during meal service | Implemented usable-table check and safe-shelf emergency rations; unissued hot bowls separate from already-issued meals | Emergency suite passed; relocation of already-issued meals to an alternate physical space remains incomplete |
| Battle view duplicates combatants on map | Dot's live-stage visibility and position changes integrated | Recheck both map views, noncombatants and mid-fight arrivals graphically |
| Beast attacks and aiming | Real serpent attack clips and pose aim regions integrated; disabled parts gate moves | Visual injury suite 5/5; other beast rigs and the timing of windup/zoom need visual review |
| Severing has no persistent/visible effect | Permanent physical part flags; combined SDF injury atlas in both views for Shell of Many Blades | Same-beast reengagement verified; other procedural families and amputated gait geometry remain incomplete |
| Beast trophies appeared in chests without collection | Supported detached trophy parts drop at the beast's map position, with the same item identity in the ground wrapper and ItemWorld; NPCs recover and walk to the chest, bystanders can pick up mid-fight, and a returning beast tracks the exact trophy's current physical holder | Foreground and NPC-only sever scenarios, physical pickup/storage, NPC walk and handoff regressions passed; core/hide rewards are still generated on death, not harvested; hidden stashes and lock breaking by beasts are not simulated |
| Loot returned directly to the owner's chest after NPC found a trophy | Trophy handoffs now require the finder to approach the actual owner, with receiving pouch space, followed by separate travel to store | Physical handoff, full pouch and distance checks passed; generic keepsake restitution still uses older chest transfer |
| Search uncovers a missing object in the pocket of an absent suspect | Chest/mattress/stash searches require the searcher to be at the actual tile and the item ledger to list the actual searched container | Focused regression passed, including actual stash discovery; post-discovery legacy return still abstracts transport |
| Injured legs do not meaningfully slow movement | Local source now computes actual fractional map movement; a grounded legless creature crawls one tile per four minutes, flight independent | Actual map-path regression passed: first three minutes stationary, fourth minute walks the tile |
| Blunt horn injury falsely produces detached trophy | Local source now distinguishes actual cutting sever from a cripple; no trophy is produced on a blunt break | Focused regression passed after fixing the scenario's encounter setup |
| Cracked walls look intact in diorama | Local source notifies renderer at the real crack/repair transitions and passes the crack flag to the wall shader; wall remains solid until broken | Crack/repair signal and solidity regression passed; visual shader still needs GPU playtest |
| Core Formation quick battle setup may end before automated player aims | Full suite exposed this: test waited for full 500 qi instead of using the 100 qi strike button. Updated the test to use the existing player action | Focused rerun passed; no combat balance changes made for this failure |
| F2 reports from active foreground battles | Local source freezes ATB/world progression while writing, records actual inventory/keepsake, dialogue, beast and battle state, preserves lie labels | Focused freeze/state/lie-label and full report-folder tests passed; report remains local, not automatically uploaded |
| Inventory/robe/chest and dropped weapons | Physical custody, anchored chests, laundry, weapon drop/recovery and bystander pickup implemented | Wardrobe 4/4, ground weapons 7/7; extended hands-on UI test and unified keepsake migration remain |
| Save replay drift | Deterministic blade identity fixed; exact restore tested including 962 minute replay | New version should start a fresh Season; old rules/saves can still diverge |
| Impossible assassin knife stories | Actual knife identity, current custody and map location checked before an attack | Focused Night Blade checks; off-map assassination still not supported |
| Conversations with a nonexistent stone lantern | Local source selects an actual intact map lantern with a walkable adjacent location, rechecks at arrival/completion and does not reward or log a missing prop | Presence, actual activity facing and effect regression passed; corrected report-folder run passed without script errors |
| Watch-mode narrative/object consistency | Real snack, small animals, duties and callback evidence tracked in Season audit | Latest seven-day seed 4242 run: 26 memory events, 13 callbacks, 45 washes, 88 gear objects, 24 mirrored keepsakes, zero errors at recorded snapshots. Previous seven-day run naturally demonstrated two trophy pickups and separate chest deposits. Visitor petitions and off-map outcomes still abstract |
| World history could fail to save at Season end | Latest full Season exposed a failed rename (temporary file existed). Changed to absolute atomic replacement without deleting old history first | Both carry-forward and nested file replacement tests passed; final seven-day run completed and wrote actual world history without warning |
| Cat play could spawn replacement cats or narrate a nonexistent string | Only living existing temple cats can be approached; play reserves the specific animal, then checks the same animal remains nearby to grant effects or name it in the feed. No invented string prop. Cat reservation contributes to the replay check | Focused positive and negative tests passed, including removal of all cats; final seven-day run completed but no cat-play action occurred naturally; graphical review remains |
| Hall investigator still abstracts searches | Open issue: investigators can currently find an absent suspect’s carried item in furniture and remotely discover stash clues | Next grounding pass should use real investigator travel and physical discovery, followed by actual restitution |

## Acceptance gate before a release

- Complete the regression suite on a frozen source revision and classify failures.
- Manually play the staged thief and witness scenes; play a fresh normal Season.
- Verify temple and battle rendering with an actual graphics device, including
  partial damage, camera transitions, injury art, trees/canopy clipping and UI.
- Compare the original F2 report folders against this ledger if provided, so no
  report is silently forgotten.
