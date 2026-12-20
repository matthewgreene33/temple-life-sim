# When does defending pay off? (Dec 20, 2026)

Simulated fights with the battle rules in `tools/battle_sim/engine.js` (the reference rules that
`scripts/battle/atb_*.gd` ports; the reaction, damage and AI code match). No game code changed.
About 1.5 million fights. Tables: `results_*.md`.

Run: `node tools/battle_sim/defense_study/defense_sim.js "" 2000 mirror|stat|kungfu|beast`,
`node defense_sim2.js "" 2000 duel|beast`, `node defense_sim3.js "" 1500`.

The tested side ("A") uses a fixed reaction policy; the opponent uses the game AI.
Policies: take (never react), dodge, block, deflect (only), parry / block_all (deflect a sword, block anything else),
mixed (dodge when odds >= X%, else parry), low_hp, big_hits, game_ai (engine's own `aiReaction`).

## Findings

- **Deflect > block > dodge.** Deflect takes 25% damage, block 40% (sword) or 50% (fists, beasts).
  A dodge succeeds at 50% + 40% x (footwork - their striking) and a failed dodge triples their crit odds,
  so on average it only beats a block at about 70% odds (footwork lead of 0.5) and a deflect at about 80% (lead 0.75).
- **Realm 1 and up (bar 150+): defend every blow.** Never reacting wins 0-1%; deflect-only 16%; defending everything 64%.
- **Realm 0 (bar 100): ATB is tight**, since each reaction delays your next attack.
  Deflecting always beats taking the hit. Blocking everything beats taking hits from Stance 0.2 and beats deflect-only
  from Stance 0.6 or Breathing 0.6. Below that, deflect swords and take punches.
- **Kung fu duels:** blocking beats taking hits at every Stance (33% vs 20% at 0, 98% vs 22% at 1).
- **Great Beasts:** block everything. Realm 2 solo: 71% vs 36%; realm 3: 96% vs 62%. Dodging beasts never beats
  blocking, since beasts aim well (precision = skill x 1.2).
- **Dodge** only helps with a big footwork lead: footwork 1.0 vs about 0.5 striking, "deflect swords, dodge at 55%+,
  else block" wins 71% vs 54% (realm 0) and 75% vs 72% (realm 1).
- Defending only when low on HP or against big hits is always worse than defending every blow.
- The game AI under-defends at realm 1+ (skips small hits, blocks at random): always-defend beats it about 66% to 34%.
- At realm 0, equal Breathing makes both bars fill in step, so who can afford a reaction depends on starting order;
  small stat changes swing mirror results a lot. The varied-opponent sweeps (`defense_sim2.js`) smooth this out.
- Not tested: guarding an ally, team attacks.
