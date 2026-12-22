# Simulation integrity reform

Creative lead: Matthew. Engineering rule: no generated narrative may stand in
for a simulated action or outcome. This document records common failure classes,
the boundaries that prevent them, and the remaining migrations. A failed
invariant is a development failure, not an in-world event.

## Root causes and policy

| Common failure | Shared boundary | Required verification |
| --- | --- | --- |
| Legacy item location strings override physical custody | ItemWorld is authoritative for keepsakes. Check the actual holder and exact membership; transfer from the expected source atomically. The old dictionaries are presentation and compatibility mirrors. | A missing, duplicate, destroyed, stale, full or wrong-source object cannot be moved; failed transfers emit no successful move. |
| Plans treat an empty path as arrival | Disciple's shared plan runner distinguishes already arrived from unreachable and checks arrival before the dependent action. Ordinary moving targets must still be in range and visible; a hunt may inspect its last-known location. | Unreachable fixed destination and moved target cancel their dependent steps; a valid zero-length walk still works. |
| Search or theft is triggered without the actor | At completion, validate reachability, current location, target identity, and exact custody; distance checks are not a substitute for the plan runner. | Test interrupted actions, stale targets, no space, and absent actors. |
| Narrative claims completion before mutation | Commit actual domain state first, then publish a fact or response. Failed mutation must not create a theft, recovery, trophy or completion story. | Watch mode exports real transfer signals separately from feed text. |
| Invariant checks run only at dawn | Strict Season watch checks every simulated minute and fails on first inconsistency, preserving the snapshot. | Run multiple seeds to full Rite or actual early ending, plus deterministic player journal replay. |

## Current implementation

- `ItemWorld.contains` and `move_from` centralize two-way custody checks.
  The low-level move rejects ambiguous membership, missing source, overfull
  destination and invalid objects before mutating; same-container moves are
  idempotent. Spawn rejects duplicate identity and invalid/full containers.
  Destroy is checked/idempotent. Reverse verification reports holders whose
  container is missing them, and destroyed items still present.
- Chest and worn-loot reads use physical custody. The old silent
  `locate_keepsake` helper was removed: pickpockets commit before modifying
  their mirrors. Chest theft and player pickpocket need physical presence.
- The generic NPC arrival gate cancels dependent actions on a failed route,
  including when an ordinary approach target moves before the next step.
- The watch driver has `--strict-audit`. It detects gear UID duplication,
  chest capacity, holder/membership disagreement, missing/duplicate legacy
  custody and pet ownership disagreement, and writes the actual committed
  item transfers to `custody.jsonl`. Initial state remains in snapshots.
- Trophy publication now follows successful registration in ItemWorld.

## Not complete yet

The ItemWorld keepsake ledger and the gear/robe/sword UID system still have
separate storage models. Do not claim migration to one inventory engine is
finished. Legacy sealed vessels (`beast_encounter.gd::_vessel_item`) also
bypass ItemWorld registration, and the strict audit now detects them if
encountered. Their conversion requires decisions about actual storage and
physical confiscation rather than creating a magical pouch or remote transfer.
Other old direct writes must be mapped and migrated to shared guarded
operations. Some event systems still use text without structured causal
records; transfer tracing is the first independent evidence stream, not a
complete replacement for event publishing. Old saves may diverge if replay
includes actions whose semantics changed; fresh replay must be tested.

## Regression policy

1. Run controlled tests against shared boundaries first, including negative
   cases; never manufacture a Season outcome as proof.
2. Freeze the source candidate and use a separate worktree for subsequent
   architectural changes so test logs correspond to actual code.
3. Run strict headless Seasons with isolated user data and an output folder.
   Example:
   `godot --headless --path . -s res://tools/watch_season.gd -- --seed=4242 --strict-audit --out=/absolute/path`
4. Examine actual feed, committed custody trace, invariant snapshot, and
   replay fingerprints. Then run the complete release gate `tests/run.sh`.
5. Do not release a Windows build or merge to main without Matthew's approval.
   An incomplete gate is incomplete even when earlier focused checks passed.
