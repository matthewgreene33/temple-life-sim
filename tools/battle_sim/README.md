# Battle simulator (browser)

A playable test bench for the battle rules in `docs/battle-system-design.md`. Pick teams of
disciples and Great Beasts, set their stats, and fight with the ATB system: aim at body parts,
dodge, block, deflect, sever limbs, disarm, guard allies and launch team attacks. A "Many fights"
tab runs hundreds of AI-only fights to check balance, and a "Tuning" tab exposes every number the
design doc leaves open.

Open `index.html` in any browser (double-click works; no server needed). It also works on phones.

| File | What it is |
|---|---|
| `engine.js` | The battle rules. No DOM, so it also runs in Node. Port this to GDScript once the rules settle. |
| `ui.js`, `index.html` | The page. |
| `data.js` | 246 beasts and the name lists, exported from the game's real generators by `tools/battle_sim_export.gd`. |
| `sprites/` | Disciple sprites and portraits from `assets/tools/generator.py`, and the six Monster Builder beasts' sheets, built by `make_sprites.py`. |
| `test.js` | `node tools/battle_sim/test.js` runs batches of fights and prints win rates. |

Regenerate the data after changing beasts or names:

```sh
godot --headless --path . -s res://tools/battle_sim_export.gd
python3 tools/battle_sim/make_sprites.py
```

Beasts without Monster Builder art are drawn as simple stand-ins from their generated parts.
