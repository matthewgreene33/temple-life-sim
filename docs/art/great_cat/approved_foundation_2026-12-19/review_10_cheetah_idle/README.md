# Great Cat — cheetah stalking idle review 10

SDF-only cheetah candidate, on the established stalking battle idle. Review only; not integrated into the game.

## Anatomy and coat
Based on original shared Great Cat cheetah proportions, re-articulated using the lion/tiger combat rig: small head, slender neck, long narrow limbs, deep ribcage, tucked waist, narrow pelvis and long, slightly thick-tipped tail. Articulated jaw, 51 named sockets. The coat uses deterministic model-space solid black spots, independent head tear markings, cream countershading and dark tail-tip rings. Limb spots and tail rings use articulated coordinates; the trunk pattern uses model-space coordinates. Mane and tuft geometry remain optional and off for this look. The candidate is not yet a fully unified interchangeable asset system; cross-species fitting and universal material compatibility remain to be verified.

## Motion and camera
12 looping frames at nominal 7 FPS (GIF quantizes delays to 140 ms), shoulder breathing, gentle jaw opening, tail swish. Planted paws use IK. Game yaw −25° corresponds to local camera +25°; pitch 18°; side camera +90°. Native 1.4 px/world unit; previews nearest-neighbor enlarged 3×. The battle comparison uses the project's actual disciple sprite at 2× for illustrative relative scale, not integrated smart zoom.

## Reproduce
Requires Python with NumPy, SciPy, Pillow. For local CPU fallback on Linux, first compile: 
`gcc -O3 -shared -fPIC reference/raymarch.c -o reference/raymarch.so -lm`.
Then run `python cheetah_idle.py --workers 7` followed by `python cheetah_boards.py`. GPU-first renderer attempted; this local review used CPU fallback due to missing wgpu. The game’s Godot GPU shader integration was not changed. Raw frames, SDF hit/depth/normal buffers, code, previews, manifest and validation included.
