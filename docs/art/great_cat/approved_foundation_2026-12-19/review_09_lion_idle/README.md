# Great Cat — lion stalking idle review 09

An SDF-only review of a male lion on the existing stalking combat idle. This is a review candidate, not a committed or approved game asset.
 
## Anatomy and mane
- Lion-specific proportions: broad shoulders and thorax, shorter torso and smaller pelvis than the tiger candidate, enlarged skull; articulated lower jaw.
- Separate cascading mane is composed of SDF volume and tapered swept locks. Dark chocolate and copper mane tones with model-space directional fur variation. A tawny natural coat and tufted lion tail complete the candidate.
- Mane can be disabled with `mane='none'`. The underlying body retains the same 51 named attachment sockets at the same positions in the mane-on/off comparison.
- Shared Great Cat modularity remains the goal. Species affinities should bias random generation only, not restrict manual creature-building.

## Motion and camera
- 12-frame looping stalking idle, nominal 7 FPS (GIF delay quantizes to 140 ms). Breathing shoulder rise, slight articulated jaw opening and continuous tail swish. Feet are planted by IK.
- Game yaw −25° corresponds to renderer camera yaw +25°, pitch 18°. Side view camera +90°. Native scale 1.4 pixels per world unit; previews use nearest-neighbor 3× and native views. Battle comparison uses the real existing disciple sprite as a static illustrative scale marker (cat 3×, disciple 2×), not actual integrated game zoom.
- Mane follows head rig. Independent mane physics and fit across all other body types/materials are not verified.

## Reproduce
Run `python lion_idle.py --workers 7` and then `python lion_boards.py` from this directory. Requires NumPy, SciPy, Pillow, C compiler for CPU fallback; optional wgpu backend. The renderer attempts GPU first; this review used CPU fallback because wgpu was not installed. The Godot production GPU integration is not modified by this review.
- Review GIFs, stills, source, raw pixel frames, depth/normal hit buffers, manifest and validation are included.
- All 26 SDF renders validated for connected silhouettes, hit masks, finite depth and unit normals. 51 consistent sockets; zero paw drift, chain-length drift within numerical precision; exact GIF decoded frames.
