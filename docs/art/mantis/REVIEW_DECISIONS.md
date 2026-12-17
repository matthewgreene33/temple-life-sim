# Mantis continuation decisions — 2026-12-15
- Natural body forms A Classic, B Broad, C Tapered, D Bruiser, E Leaf, F Arched: all user-approved. Art-only commit reported as fa95d8123322eac021dff379e4b8c4770aa3a580; runtime integration not verified.
- Living Bone primary-only remains locked. B/C/E skeletal silhouettes refined in local previews; keep the other forms. Final per-form animation and integration checks remain outstanding.
- Do not assume solid-hide patterns are compatible with Living Bone. Bone-specific markings may be considered separately; independently attached effects can work on skeleton geometry.
- Bone + Fire: current small candle-like joint flames explicitly rejected. Revisit later, not in the current layer-completion pass. Fire should look significantly better, with substantial flowing flames rooted in the actual bones; larger flames along spine/scythes and from rib cage are proposed, not approved.
- Bone + Darkness: local preview shown; no final explicit approval. Longer flowing tendrils proposed, not approved.
- Thousand-Eyed: next approval pass, using preserved genuine model-space compound-eye study. Dense primary, sparse secondary; no final approval yet.
- Thousand-Eyed primary and secondary explicitly approved; all body variations approved. Accessories next, no gameplay changes.

- Accessories A Folded wings, B Carapace, C Dorsal spines, D Raised crest: explicitly approved. E–H pending.
- Accessories E Spread wings, F Shoulder guards, G Forked tail, H Petal frills explicitly approved, bringing approved accessories to eight. Forked tail fit study across all six body forms rendered in all four idle facings; terminal abdomen local orientation used (including arched form). Other accessories require per-form visual review; no runtime integration yet.
- Scythe accessories I Wrist crown, J Serrated spine, K Blade fin, L Recurved hooks: all explicitly approved. Separate per-arm ownership required; preview function now accepts side_sign. Alternate blade geometry fit and runtime removal remain untested.

## Reconstruction approvals — latest checkpoint
- Ten fitted head shapes approved; GitHub head approval a2e61aa35e81b423ff43e888b45d176f9102a3d2.
- All 24 eye styles approved including Bloodshot, Spiral, Star Pupil and Ringed refinements; GitHub approval 3a440eeef6bfe38ef6ff61235ccabac27d42e133.
- All ten fitted mandibles approved. Preserve mantis_catalogue_fit.py jaw geometry.
- Sawtooth, Long Sickle, Heavy Cleaver explicitly approved after cleanup and original color recovery. Preserve the scythe_color_rules.json and generated volume/shade data, as well as source. Classic original is retained; latest remaining Hook, Fork, Thorn, Sword and Scimitar candidates await approval. Crescent excluded.
- Keep original neutral golden eyes for scythe comparison. No art changes or runtime integration in this preservation checkpoint.
- Antennae still need final refinement and approval. Ruby Duelist is benchmark, not a special-case replacement for catalogue.
