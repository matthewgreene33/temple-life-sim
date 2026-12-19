# Great Cat — approved foundation checkpoint | 2026-12-19

**Matthew approved this as a successful starting basis**, then requested that it be saved to Git so he and the team can improve it. This supersedes the older unapproved anatomy studies as the continuation reference, not as a replacement for the game's live cat assets.

![Five approved foundation body types, same side-view native density at 2×](review_12_jaguar_cougar/Great_Cat_Five_Body_Lineup_2x.png)

## Decisions locked in as direction

- One Great Cat beast family, five distinct body forms: Lion (front-heavy, mane), Tiger (long muscular striped body), Jaguar (shorter broad head and heavy paws, spacious rosettes), Cougar (athletic plain tawny silhouette and very long thick tail), Cheetah (long lean legs, tucked waist, small head, spots and tear marks).
- A different **battle idle** from regular walk: low, threatening stalking stance with raised haunches, planted paws, breathing, slight articulated jaw opening and tail swish; ~7 FPS review loop. Primary claw swipe and secondary bite (tiger motion prototype). The actual disciple marker is for scale context; do not treat 3× cat vs 2× disciple as a finalized world scale.
- Species-specific shape and identifiers are independent selections: body, head/jaw, pattern, pattern material, fur, eye, mane, tail and other accessories. All manually mixable in Creature Builder. Soft species-affinity tags guide random generation only. No hard species gating. Fit and collision checks remain required.
- Body/layer/material separation: keep tiger stripes, jaguar rosettes and cheetah spots/tear lines legible; avoid overly busy material texture. Use the real shared canonical Mantis Ruby shader (the exact source is archived in review 11); Mantis Silver is an experimental other test. Darker secondary finish and separate mane finish are prototypes, not approved final materials.
- Leg widening study in Review 11: tiger +16% transverse limb width/depth, lion +14%, cheetah +13%; paw/toe width/depth increased by 70% of that delta. These are the latest still samples shown in the lineup. Preserve the thinner cheetah relative to the other cats. The animated reviews 08–10 still use their own pre-widening geometries, so apply and validate the widening in animation before production.

## Exact source and art

| Checkpoint | What to use | Visual |
|---|---|---|
| [08 — tiger combat](review_08_tiger_combat/) | Original articulated jaw, IK, stalking idle, primary swipe, secondary bite and timing reference | [Idle](review_08_tiger_combat/Idle_Battle_3x.gif) · [Swipe](review_08_tiger_combat/Swipe_Battle_3x.gif) · [Bite](review_08_tiger_combat/Bite_Battle_3x.gif) |
| [09 — lion idle](review_09_lion_idle/) | Larger lion head, broad chest, separate SDF mane and tuft | [Battle idle](review_09_lion_idle/Lion_Stalking_Battle_3x.gif) · [Mane toggle](review_09_lion_idle/Lion_Mane_Comparison_3x.png) |
| [10 — cheetah idle](review_10_cheetah_idle/) | Lean body, small head, spots, tear marks and tail bands | [Battle idle](review_10_cheetah_idle/Cheetah_Stalking_Battle_3x.gif) |
| [11 — material identity](review_11_material_identity/) | Latest lion/tiger/cheetah leg-width still prototypes and actual shared Ruby/Silver material tests | [Same-scale comparison](review_11_material_identity/Great_Cat_Materials_Side_Comparison_2x.png) |
| [12 — jaguar/cougar](review_12_jaguar_cougar/) | Latest two body types and their idle, plus all five body comparison | [Jaguar](review_12_jaguar_cougar/Jaguar_Stalking_Battle_3x.gif) · [Cougar](review_12_jaguar_cougar/Cougar_Stalking_Battle_3x.gif) |

Each review is kept in its own folder because its modules are exact, independent checkpoints and must not be flattened or imported indiscriminately into one global namespace. The original review READMEs describe their historical pre-approval status. All raw rendered native PNG frames are archived losslessly in small native_frames_*.zip files. Exact original large manifests are compressed in manifest_exact.zip; small manifests remain as JSON files. Direct GIFs, selected comparison PNGs, source, validation summaries, renderer C/GLSL code and configs are present. Raw ray hit/depth/normal/primitive NPZ caches and compiled .so files are intentionally **not** checked into Git; regenerate with source. Full untouched checkpoint archives with raw caches also exist in Matthew's ChatGPT Library (Reviews 08–12).

### Validation already completed

- 08: 70 frames, nine GIFs, fixed planted IK anchors, exact attack/idle raster endpoints, tail segment lengths preserved.
- 09: 26 frames, 51 sockets unchanged by toggling mane, three GIFs verified.
- 10: 24 frames, 51 sockets, three GIFs verified.
- 11: six geometry rerenders, 14 materials with same silhouettes, all 51 sockets unchanged by limb-width multiplier.
- 12: 48 frames, six GIFs, 51 sockets, planted IK anchors, connected silhouettes and finite depth/unit normals.

These are art-review validations, not full accessory-fit, random-generation, GPU-parity or gameplay tests.

## Reproduce and continue

1. Install Python 3 with NumPy, SciPy, Pillow; optional wgpu and a supported GPU driver. Compiler is needed only for the CPU reference fallback.
2. From this folder, run e.g. `python prepare_review.py review_12_jaguar_cougar --extract-frames --compile-cpu` (Linux; omit --compile-cpu when using working GPU backend). This restores exact raw pixel PNGs and manifests from archives, and creates the renders directory. If regenerating, invoke the scripts in the archived review README **from its own folder** to avoid module-name collisions. CPU fallback example: `gcc -O3 -shared -fPIC reference/raymarch.c -o reference/raymarch.so -lm`.
3. Review camera: game yaw −25° = local +25°, pitch 18°; side game −90° = local +90°. 1.4 pixels/world unit, fixed pivot. Nearest-neighbor crops/enlargement only. Keep the actual disciple scale marker available.
4. **Mandatory: show every new SDF art review directly inside chat**, enlarged battle and side views plus native 1×. Use actual SDF-rendered PNG/GIF, GPU-first; no diffusion/image-generation substitutes. If Android chat doesn't display image embeds, use inline native visualization containing exact image bytes, as demonstrated previously; do not make the user rely only on ZIP links. 
5. Next: consolidate the approved bodies into a single parametric model and shared sockets while preserving exact approved output; propagate the approved leg-width direction to animation, improve jaw/head detail and facial lines, study walk/roar and adapt claw/bite to each body, refine unique eyes and modular accessories. Validate fit/materials including lower-noise patterned Ruby and other universal materials. Only then integrate with Creature Builder and live Godot runtime under a separately reviewed change.

**No live gameplay, Godot asset, existing Mantis/Tortoise/Serpent, or production builder change is part of this checkpoint.** The GPU-first preview code was preserved; local tests used CPU fallback due to missing wgpu.
