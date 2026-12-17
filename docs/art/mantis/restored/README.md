# Mantis: restored unified generator

One procedural renderer for the whole Mantis catalogue. Every pixel comes from 3D signed distance geometry raymarched per facing at 240x192. It reads no image at runtime, mirrors nothing and uses no image model. It is not integrated into Godot.

**Status:** accepted by the art director on 15 December 2026 as the base to continue from, with 12 known visible differences. See `docs/APPROVAL.md`.

**Keep the original archive too.** The 36 reference boards and the project history are not in this package.

## Run it

    pip install -r requirements.txt
    python generate.py --preset ruby_duelist --out out
    python generate.py --material jade --head crowned --jaw stag --antenna feather --scythe sickle --eyes opal --overlay blossom
    python generate.py --seed 7 --anim scythe --all-frames --layers
    python tests/run_tests.py
    python review/build_galleries.py          # rebuild every generated gallery

A C compiler (gcc or clang) makes it fast. Without one it falls back to NumPy and gives the same pixels.

Each run writes transparent native PNGs, an `.npz` with colour, alpha, depth and owner buffers (plus separate layers with `--layers`), and a `.json` with the exact configuration.

## What is where

- `mantis/generator.py`: `Spec` and `render`. `materials.py`: hides. `effects.py`: attached geometry and volumes. `anatomy.py`: parts and posing. `rules.py`: your approval status and the random pool.
- `mantis/data/`: fitted geometry and eye rules. `mantis/core/`: production geometry plus the C raymarcher. `mantis/legacy/`: your surviving original builders, unmodified.
- `galleries/comparisons/`: original / previous rebuild / restored / difference. `galleries/*/native/`: single sprites and their configurations.
- `docs/`: APPROVAL, MATRIX, DIAGNOSIS, OUTSTANDING, CHANGELOG.
- `review/offline/`: the analysis and fitting scripts, for the record. They need the original archive and contain its old paths. The generator never uses them.
