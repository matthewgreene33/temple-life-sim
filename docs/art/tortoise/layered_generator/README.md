# Great Tortoise — independent material system

Species-wide procedural art implementation. The original foundation and review assets remain historical; this is the next development checkpoint. Skin and shell are independent optional IDs on `Tortoise`, selected at render time without changing geometry. Scutes and segmented rim inherit shell pigment/material by default; optional per-region material IDs override that selection. The current material registry contains six organic skin and seven natural keratin shell presets; pigment and pattern are bundled for these study presets. Material substance and relief can evolve later; these are not yet metal/gem shaders. Skin texture remains controlled by anatomy (`scale`, `scale_amp`, `wrinkle`) separately. Beak/claws follow the historical study treatment; plastron retains its legacy skin-palette association. Per-part material and damage overrides beyond these slots are future work. No automatic harmony weights, gameplay integration, or additional material artistic approvals implied.

Use Python 3.10+, NumPy, Pillow, GCC/Clang. `OMP_NUM_THREADS=6 python test_materials.py` checks all 42 pairings in two views, slot pixel isolation, 20 historical material hashes, legacy colors, and spot checks with different bodies, shells and scutes. `python reproduce.py` verifies 58 original shell/scute/wild renders. Example:

```
python generate.py --body A --shell G --scutes 8 --skin-material terrapin --shell-material coin --out out
```

All ten shell profiles and eight approved scute styles plus bare are active. Rejected styles 2 and 5 stay in catalog for replay only. Existing shell/scute wild tests rebuilt torso/plastron; `generate.build` instead keeps anatomy independent. Plate-dependent shell pigments are disabled on bare shells rather than inventing plates. Rim switch is experimental, not approval of rim morphology. No guarantee of full cross-body attachment clearance, animation or Godot integration yet. `BATTLE_DAMAGE_DESIGN.md` records universal future damage architecture; no battle damage implemented.
