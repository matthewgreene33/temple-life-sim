# Great Cat — combat motion review 08

Review prototype after the user selected the low stalking/ambush posture as the battle idle; requested breathing, tail flipping, slight mouth opening, primary claw swipe and secondary bite. Uses the Review 07 anatomy, mouth rig, 51 sockets and original procedural SDF geometry. No gameplay implementation or repository push.

## Animations
- Idle: 12 frames, source timing 143 ms/frame (~7 FPS). Shoulders/chest gradually rise and lower, head bobs slightly, mouth opens 3–9 degrees, tail waves through independently rotated segments. Paws remain planted. Smooth cycle sampled without duplicate end frame.
- Primary claw swipe: 12 frames, staged windup (raised near-side R forepaw, weight on planted far side), forward inward slash with retractable claws, follow-through and recovery. Review impact is frame 6 (zero-based). Variable frame timing with short contact hold. No game effects/hitbox added.
- Secondary bite: 11 frames, retract/rear before forward shoulder/head lunge, gape then close/snapping contact, recovery. Review impact is frame 6 (zero-based). Variable timing; no damage or hitbox implemented.
- Both attacks start/end at the exact same raster frame as idle start, verified in both views.
- Static actual disciple used as a scale reference in battle GIFs; no simulated opponent hit response. Cat enlarged 3× and disciple 2×, same previous 1.5× relative size proposal, not engine scaling. All native previews use true unscaled 1.4 px/model-unit sprite crops with common fixed bounds. GIF delay quantized to 10 ms; manifest preserves source milliseconds.

## Rig
Each fore and hind chain has two-link IK with fixed per-side lengths measured from the selected Review 07 ambush stance (left/right length differences inherited from static pose and not yet normalized). Planted paw socket drift was 0.0 model units across all frames; tail polyline length preserved to floating point error. Right paw target may be clamped to reachable distance as part of IK. Shoulder and torso move while ground anchors remain fixed; head/upper and lower tooth articulation retained. Tail rotates and integrates original segments. Pattern projection compensates for front/rear body shift and follows live limb/tail chains, but full texture transport, animation skinning, socket accessory fit and collision checks remain future work. This is an early authored motion review, not combat integration or final approval.

Battle enemy yaw -25° = local camera +25°, 18° pitch. Side -90° game = local +90°, 18° pitch. GPU-first shared renderer remains; CPU fallback in this environment due wgpu unavailable. GPU parity not tested.

## Reproduce
From this directory with Python, NumPy, SciPy, Pillow and optional wgpu:
```sh
gcc -shared -fPIC -O3 reference/raymarch.c -o reference/raymarch.so -lm
python animation.py --workers 7
python motion_boards.py
```
70 full-body PNG frames and NPZ ray buffers, 9 verified animated GIFs, exact frame timings and event indices in manifest. Validated silhouette connectivity, finite depth/unit normals, 51 identical socket names, fixed planted anchors, fixed per-side segment lengths, preserved tail length, exact attack start/end and idle start pixels in both views, and GIF decoded frames exactly match the authored preview images. No full physical collision/animation integration validation.
