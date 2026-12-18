# Natural head review 06 — candidates, not approved

Nine reference-driven head anatomies, each independently selectable with `--head`: giant, snapper, bighead, matamata, pignose, softshell, hawksbill, loggerhead, snakehead. The natural head selection in generate.build applies a uniform 1.10 multiplier to the body head scale, including the skull, jaw, eyes and attachment position. Historical `current`, elder, sage and guardian remain unchanged to preserve replay.

Removed protruding standalone brow/lower lid volumes; seated paired eye ellipsoids against the skull/muzzle envelope; eye colors are model-local, not camera-facing masks. Eye readability still needs artistic approval, especially Snapper in battle view.

Cobblestone scutes ID 10, Mountain Dome A, Beta Sage neck, smooth neutral skin on all nine. New experimental shell gem finishes, independently registered: jade, ruby, sapphire, amethyst, amber, aquamarine, garnet, topaz, obsidian. These use shell-local per-scute facet shading and glints, not the original mantis gemstone implementation or new physical facet geometry. Existing non-gem material paths remain intact. Head/material pairings in head_review.py are for comparison only.

27 final renders (9 heads × battle, side, front); no clipping assertions failed. Nine checks confirm 1.10 head scale and matching geometry with ruby vs jade. No exhaustive neck/head or animation clearance test has been performed. Nothing pushed to GitHub. All previous neck and wrinkle work retained. Reproduce: `OMP_NUM_THREADS=4 OPENBLAS_NUM_THREADS=1 python head_review.py`.
