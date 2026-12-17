# Foundation study: shell switches and head options

**Status: unapproved.** Built on the simplified version. Body proportions, legs, palette, light and camera are unchanged.
`../initial_attempt_claude` and `../simplified` are preserved as they were.

## Shell switches (`ShellSpec.scutes`, `ShellSpec.rimseg`)
| scutes | rimseg | Result |
|---|---|---|
| on | on | 37 plates; identical to the simplified version |
| on | off | 13 dome plates that run down to the shell edge |
| off | on | smooth dome with 24 rim segments |
| off | off | the underlying smooth shell |

The profile, flare and 37 named anchor positions exist in every state; anchors settle onto whichever surface is present.
The Ridgeback's peaks belong to its scutes, so they go when scutes are off. The smooth dome uses a gentler light cut, same palette.

## Heads (`Tortoise.head`, table `HEADS` in `tortoise/anatomy.py`)
`current`, `elder` (balanced, blunt beak), `sage` (narrower, longer hooked beak), `guardian` (broadest, heaviest jaw).
All use the same neck joint, head frame and head scale. The beak uses darker tones of the skin ramp: no new colours.

## Run
    python generate.py                                        # everything on the boards
    python generate.py --one --head elder --no-scutes         # any combination; add --candidate B
    python tests/test_tortoise.py ; python tests/test_foundation.py ; python build_boards.py
