# Great Cat — Foundation Polish Review 13
Independent art candidate, based on the five approved Great Cat bodies. The approved Git checkpoint is unchanged. No changes to production Godot shaders or integration. No image generation: all cats are procedural SDF geometry.
 
## Changes
- Raise shoulders and reduce exaggerated croup elevation; more natural stalking posture, stronger scapular contours and a readable neck.
- Maintain the existing species-specific limb thickness and head proportions across the motion. Thicker toe pads, smaller exposed claws in idle.
- Improve eye and muzzle construction, cover teeth when the jaw is substantially closed, and retain an articulated jaw for attack and roar.
- Geometry-aware local occlusion sampled from actual SDF surface positions. Palette and fur-pattern cleanup, slightly quieter patterns, layered lion mane.
- Twelve frame cyclic stalking idle, ~7 FPS, with breathing, head motion and tail motion per species. Five native scale idles. Tiger claw swipe and bite adapted from previously approved timing; a new braced lion roar still. Attack motion for other four species is not yet refined, and no walking animations were changed.
- Game battle yaw −25° (local renderer +25°), 18° pitch; side local +90°, native 1.4 px/unit. Battle board enlarges cat 3× and the existing disciple reference 2× for illustrative relative scale, not a game-camera simulation.
 
## Replay
Python dependencies: numpy, scipy, pillow. Optional GPU renderer requires wgpu; GPU-first geometry falls back to CPU when unavailable. Local occlusion uses C SDF reference sampling in either mode. This review rendered on CPU because wgpu was not installed. GPU Godot implementation remains future work.
```sh
gcc -O3 -shared -fPIC reference/raymarch.c -o reference/raymarch.so -lm
OPENBLAS_NUM_THREADS=1 python polish_run.py --workers 8
OPENBLAS_NUM_THREADS=1 python polish_boards.py
```
The raw PNGs and per-frame geometry caches are included, along with the exact baseline images, generators, pose configs, GIFs and test manifest. No assets were flattened into arbitrary art-only outputs.
 
## Verified
All 92 frames have matching raycast masks, finite unit hit normals, one 8-connected silhouette, sprite bounds, and 51 sockets. Idle planted paw/socket stability and chain lengths are checked to numerical tolerance. Tiger attacks return pixel-exactly to the idle starting pose. GIFs preserve every RGB frame. This is an offline art-review check, not a production hitbox, compatibility matrix, or game runtime test. 
