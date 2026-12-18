# Great Tortoise — finalized art checkpoint (Review 31)

Current source: branch `claude/great-tortoise`, this directory. Matthew approved all ten natural eye variants (including Black Bead and Recessed Dark) and all ten supernatural variants on 2026-12-17. Neck layer also considered complete. Read EYE_REVIEW_22.md and EYE_REVIEW_23.md for the exact approved eye source, tests, and reproduction commands; older diagnostic notes are historical.

Eyes remain independently interchangeable; model-local iris and pupil patterns, physical eyelid geometry and head-specific seat. No diffusion. Native SDF render at 1.4 px/unit, 24-degree pitch, battle yaw -25, side -90, Ancient wrinkles by default. Show actual renders directly in chat, including enlarged battle/side views and native scale. No ZIPs for every individual review; save source checkpoints in Git when approved. Full style/head and material compatibility, eye animation and dynamic emission remain open engineering checks; not art approval blockers.

## Tail layer complete
All nine natural tails approved by Matthew on 2026-12-17; see TAIL_REVIEW_24.md. Matthew also approved all ten compact supernatural tails and their independent material slot, see TAIL_REVIEW_26.md. Original long versions are historical only and not selectable. Preserve the five-unit rear socket margin, tail region ownership, and existing natural tail silhouettes. Tail-combat animations remain unimplemented. Both eye classes remain interchangeable; preserve the articulated jaw, head/neck socket and decapitation region ownership.

## Head layer complete
Nine natural heads and eight supernatural heads approved. Matthew rejected Crystal Crown and Basilisk; neither remains selectable. See HEAD_REVIEW_27.md. Head layer remains complete.

## Animation Review 21
Read ATTACK_REVIEW_21_HANDOFF.md for the experimental bite, mirrored foreleg swipes, ground scratch and five presets. Keep prototype source, but do not treat attack animation as approved. Improve reachable trajectories, mouth cavity, balance and transitions; decapitation is planned, not implemented. Combat animations not integrated into gameplay.

Deferred: additional skin relief, plastron, neck/rim/limb/tail adornments and combat polish, subject to future art direction. Review_16 notes preserve previous anatomy/material decisions; no gameplay changes.

## Shell accessories approved
Matthew approved all seven integrated shell accessories on 2026-12-18 (Review 29). Five rejected accessories remain removed. See ACCESSORY_REVIEW_29.md for implementation and compatibility checks. Independent head-local facial accessories and minor-shell decorations added in Reviews 30–31. Game integration and accessory probabilities remain open.


## Facial and minor-shell layers finalized
Matthew closed the current Great Tortoise art work and authorized pushing it on 2026-12-18. Eight facial accessories (head/jaw frame) and seven minor-shell accessories (shell surface/rigid body frame) are now part of the checkpoint. Main and minor shell slots are independent and optional. See FACE_ACCESSORY_REVIEW_30.md and MINOR_SHELL_REVIEW_31.md. Facial accessory material slot supports registered skin finishes or inheritance; broader supernatural finishes and minor-shell color/density options remain future improvements. Neck accessories were discussed but deliberately deferred by the user when concluding tortoise art. No Godot gameplay integration or combat-animation approval is implied.

## Next active project: Serpent
Matthew requested converting the Serpent from layered 2D sheet composition to the same resolved 3D SDF pipeline as the Mantis and Great Tortoise. Begin with docs/art/serpent/START_HERE.md. Preserve the existing serpent source and generated sheets while prototyping a separate modular SDF engine. Do not overwrite approved tortoise work.
