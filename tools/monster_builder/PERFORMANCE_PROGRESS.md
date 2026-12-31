# Beast renderer performance: progress

Targets: GTX 1660 Ti and RTX 2060 (6 GB). Rule: not one pixel changes.

## Tools
- `python perf/bench.py [--send]` times views, camera, animations and Send to game on this computer (benchmark.json).
- `python perf/regress.py save ref.pkl` with trusted code, then `check ref.pkl`. `TEMPLE_GPU=0` tests the
  processor path, `TEMPLE_GPU=any` the shaders on a software adapter (Linux: mesa-vulkan-drivers + wgpu). `--quick` is one look per beast.

## What profiling found
- Processor path: the C marcher is most of the time, and it is already multi-threaded (OpenMP), so
  running views in several processes made it slower. Processes are used only with a graphics card.
- Card path (measured on lavapipe only): the card round trip, then painting in NumPy (crane about 0.2 s a view).
- PNG encoding is about 1 ms a frame: not worth changing transport or compression.

## Done
- Finished pictures kept in memory (200 MB limit, `monster_builder.py`).
- Big view first; small views wait, then one request (`/api/views`).
- `fastpool.py`: render processes that stay running, used for views and animation layers. Send to game keeps its
  own all-core pool: moving it to the shared one was slower without a graphics card (mantis 8 s to 12 s) and is unproven with one.
- Serpent worker keeps its pool; five Serpent views are drawn together.
- Shaders skip prims that cannot change a pixel (`beyond()` in raymarch.comp and tr.comp).
- Serpent/Mantis card path only marches and reads back the box the beast can reach.

## Not yet done
- Timings from a real card (run perf/bench.py on the player's PC).
- Persistent GPU buffers; less readback for the Tortoise-family marcher (18 floats a ray, about 100 MB a crane view).
- Resolving the four rays and painting on the card.
- Spatial acceleration beyond the per-prim bound.
- Kept pictures on disk between runs.
