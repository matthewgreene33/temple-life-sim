# Items, legendary blades and eternal relics

Code for systems-map.md §14 (belongings), §18 (Resonance, the relic pool, "Build on the ruins")
and §26 (legendary blades). Everything lives in `scripts/items/`; tests in `tests/test_items.gd`.

| File | What it is |
|---|---|
| `item.gd` | One object: kind, owner, mark, holder (where it physically is), history, past owners, Resonance, optional blade. JSON save/load. |
| `item_world.gd` | All items and containers for a Season: chests (lockable), sleeves, pouches, back straps, hiding spots, altars, the treasury. Moving, stealing, swapping in fakes, gifting, proving ownership by mark, loot ranking for thieves. Adds Resonance and names things when they Awaken. Signals: `moved`, `owner_changed`, `stage_changed`. |
| `resonance.gd` | Points from prayer, daily use, cultivation, battle, killing a beast, Chronicle moments, retellings and emotion, with per-day caps. Stages: Dormant, Touched (small bonus, faint glow), Awakened (true name, legend, blades may grow a will), Eternal (only granted by the relic pool). |
| `blade.gd` | A legendary blade: form, material, stacked aspects (Frost, Thunder, Burning, Thirsting, Singing, Weeping, Shadow, Mirror, Gentle), lineage, told vs true legend, will (temperament and wants), per-wielder bonds, choosing a wielder (sword-in-the-stone), sulking, failing, leaving, curses (whispers, qi deviation, possession), flying sword (send or ride), hiding tells. |
| `blade_forge.gd` | Procedural generation with broken-translated names ("Little Thunder Who Bite", "The Saber That Is Kill the Darkness Snake"), and late-Season forging from a beast's horn or bone, where beast traits become aspects. |
| `relic_pool.gd` | The cross-Season pool: at most 3 new Eternal objects per Season, 24 in the pool. Relics return as found by foragers, dug up, a new temple's Sacred Focus, carried by a visiting master or rival sect, in a beast's lair, or haunted. Their legend grows each return; old owners are remembered. |
| `ruins.gd` | "Build on the ruins": records graves, statues, a scorched foundation and Eternal things left at the site (last 3 temples), and plans the next Season's ruin features and half-remembered NPC stories. |
| `world_memory.gd` | What persists between Seasons, saved to `user://world/world_memory.json` (atomic write): relic pool, ruins, past Season names, the `build_on_ruins` setting, and an `extra` dict other systems can use. |

## Already wired in

- `combat.gd make_blade` now generates blades with `BladeForge`. The dictionary keeps its old keys,
  plus `item` (the full Item) and `effects`. It uses its own RNG so Seasons replay the same as before.
- `main.gd` builds `item_world` after the cast and adopts everyone's belongings and blades.

## Hooks for other systems

- Prayer / Sacred Focus: `item_world.add_resonance(id, "prayer")`.
- Duels and beast fights: `add_resonance(blade_id, "battle")` and `blade.on_event("battle", who)`;
  the killing blow: `"kill_beast"` and `blade.on_event("taste", who, beast_name)`.
- Combat strength: multiply by `blade.power_for(who)`; roll `blade.fail_chance(who)` at bad moments.
- Daily tick: `blade.daily_tick(rng, used_today)` returns sulk, leave, whisper, deviation and possess events.
- Notice board (§25): `blade.choose_wielder(candidates, rng)` returns the order of attempts and the winner.
- Theft (§14): `item_world.move(id, sleeve_of(thief), thief, "steal")`, `is_misplaced`, `can_prove`, `swap_fake`.
- Season start/end: `WorldMemory.load_from()`, `begin_season(rng, name)`, `end_season(world, temple_name, scorched, graves, statues)`, `save_to()`.
