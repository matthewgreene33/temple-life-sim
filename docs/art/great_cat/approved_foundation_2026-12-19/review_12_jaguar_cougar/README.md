# Great Cat — jaguar and cougar stalking idle review 12

Original analytic SDF geometry on the shared Great Cat articulated stalking combat pose. Art-review candidate only; no game or repository modifications.

- Jaguar: short, stocky trunk, broad shoulders and skull, heavy limbs and paws, short thick tail. Warm golden coat with larger, spacious rosettes and center spots, small face/limb spots and dark tail bands. Restrained directional fur variation.
- Cougar: smaller rounded skull and higher round ears, lean long torso, muscular hindquarter, medium-thickness legs and long thick tail. Unpatterned muted tawny coat, pale muzzle/underbody, dark muzzle corners and tail tip. Deliberate contrast with the cheetah's longer thin limbs, smaller head and spotted coat.
- 12 looping frames per view, nominal 7 FPS (GIF quantizes to 140 ms). Feet planted by IK, shoulder breathing, articulated jaw and continuous tail movement. Both use the 51 existing named sockets.
- Game battle yaw −25° corresponds to local camera +25°, pitch 18°; side +90°; 1.4 px/world unit. Battle composite includes real existing disciple sprite at 2× vs cat at 3×, illustrative scale only.
- Five-body lineup references natural stills from Material Identity Review 11 (lion, tiger, cheetah), plus new jaguar and cougar. Identical camera/scale; no normalization or silhouette alteration.
- 48 actual SDF render frames validated for contiguous alpha silhouettes, ray-hit agreement, finite depth/unit normals, 51 consistent named sockets, stable paws and chain lengths; six GIFs decoded exactly against their source frames.
- GPU-first attempted, CPU fallback used because local wgpu missing. Patterned fantasy materials and arbitrary cross-body accessory fitting not yet tested on these two. Fur and species affinities remain independent art-direction goals. No production integration or art approval claimed.

## Reproduce
Requires Python with NumPy, SciPy, Pillow; optional wgpu GPU backend. Linux CPU fallback: compile `gcc -O3 -shared -fPIC reference/raymarch.c -o reference/raymarch.so -lm`.
Run `python pair_idle.py --workers 7` and `python pair_boards.py`. All source, raw SDF hit/depth/normal/ownership buffers, manifests and actual PNG/GIF previews included.
