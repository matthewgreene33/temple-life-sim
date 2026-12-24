# Headless tests

Every push and pull request runs `.github/workflows/headless-tests.yml`, which downloads Godot 4.3
and runs `tests/run.sh`. That script:

1. imports the project (`--import`),
2. parses every `.gd` file (`--check-only`),
3. boots the main scene for 600 frames,
4. runs every `test_*` method in `tests/test_*.gd`,

and fails if any step fails **or** Godot printed a `SCRIPT ERROR` / `ERROR:` anywhere, so a runtime
error deep in the sim fails CI even if no assertion caught it.

## Running locally

```sh
GODOT=/path/to/Godot_v4.3-stable_linux.x86_64 tests/run.sh            # everything
godot --headless --path . -s res://tests/run_tests.gd -- --filter=season   # just the tests, filtered
```

On Windows/macOS use your Godot binary the same way (the console build on Windows).

## Whole Seasons

The tests above check one thing at a time. To have many whole Seasons played and summed up:

```sh
python3 tools/season_playtest.py --godot /path/to/godot --seeds 1-30 --out /tmp/seasons
python3 tools/season_playtest.py --godot /path/to/godot --seeds 423701 -- --elder="Lin Hao" --stir
```

`summary.md` in the output folder lists engine errors, broken invariants, saves that load back
differently, slow minutes, every fire and who fought it, thick smoke and the most repeated lines.
Each Season takes a few minutes, so this is not part of CI. Only the first four seeds also check
save/load (`--save-checks`), because that check plays the Season again. The runner fights your own character's
spars and duels in the simulation, so it says nothing about the battle view.

## Writing a test

```gdscript
# tests/test_my_system.gd
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")

func test_something() -> void:
    var sim := H.start(tree, 123)     # real main scene, fixed seed, clock frozen
    H.advance(sim, 3 * 1440)          # step 3 game days, minute by minute
    assert_eq(sim.day(), 4, "day")
    H.stop(sim)
```

Assertions: `assert_true`, `assert_false`, `assert_eq`, `assert_ne`, `assert_between`, `assert_gte`,
`assert_not_null`, `assert_has`, `fail`. Tests may `await`. `before_each` / `after_each` hooks exist.
A test that makes no assertions is reported as failed (it almost always means it hit a script error).

`H.advance(sim, minutes, on_minute)` calls `on_minute.call(sim)` after every minute, which is the
place for invariants that must hold all the time. `H.plain_feed(sim)` gives the event feed without
BBCode.

## What `test_season.gd` covers

- the temple starts with 12 people in the right roles, all on the map with dorms
- 5 simulated days: needs stay in 0..1, no NaNs, nobody leaves the map, the clock rolls over each
  day, prayer/breakfast/bedtime happen, the day-2 beast arrives, notices get pinned, people form
  relationships and memories
- the same seed gives the same first day, line for line (determinism)
