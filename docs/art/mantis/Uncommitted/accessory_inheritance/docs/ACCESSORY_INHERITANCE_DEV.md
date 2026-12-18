# Accessory material inheritance — development preview

This is a new opt-in art feature, not a change to the accepted restored baseline or to gameplay. Do not overwrite the original checkpoint. No new art approval has been recorded.

Apply these files only to a separate copy of the restored package. The original MANIFEST.sha256 and golden.json remain archival records; do not regenerate them for this preview.

```sh
python generate.py --preset ruby_duelist --accessory 'Dorsal spines' --accessory 'Wrist crown' --inherit-accessory-materials --out out
python generate.py --seed 353546464 --anim move --all-frames --inherit-accessory-materials --out out
python tests/test_accessory_inheritance.py
```

- All twelve biological accessories now optionally use the dominant material's original shader, with existing surface overlay and pattern selections. Geometry, depth, ownership, attachment, equipment materials and roll probabilities are unchanged. Explicit accessory_material is honored; CLI accepts --accessory-material. The new flag defaults to False, keeping existing artwork and random rolls reproducible.
- Accessory primitives get their corresponding rest-pose geometry for the indexed shader's rest-space surface fields. Removal keeps its existing owner filtering. The rest topology is checked rather than silently mismatched.
- Existing physical effect geometry and volume effects are unchanged. New drips, blooms, eyes, etc. growing directly from accessories, structural bone accessory adapters and broader animation/fit testing are separate tasks. Bone inheritance here only changes the existing surface shader; not an approved skeletal conversion.
- Targeted tests passed for all 12 legacy accessory hashes, all 12 inherited ruby accessory layers, unchanged depth, alpha, owner and non-accessory layers, a posed silver/ink/bands example, part removal, and eight named preset golden views. The full legacy suite did not finish within the available execution timeout on this turn; no claim of a new full-suite pass.
- The three before/after sheets are genuine SDF renders at 3x nearest-neighbor scale; no diffusion or reference image sampling. They are candidates for user review.
