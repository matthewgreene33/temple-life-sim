# Great Tortoise — Art direction approvals

## 2026-12-16: foundation and layer architecture

Matthew, the art director, approved the foundational anatomy as the starting point for further development and explicitly confirmed all 15 layer categories and five accessory attachment regions. This records the design decisions; it does not implement them.

Reference snapshot: `fe863f972e868fbd23f373967bfe8ed63123dfa7` (`claude/great-tortoise`). Preserve the initial, simplified and foundation studies and their exact source and renders.

## Confirmed layer stack

| Layer | Scope |
|---|---|
| Body | Overall body proportions |
| Shell profile | Independent shell silhouette and volume |
| Scutes | Shell plate arrangement and relief |
| Rim | Independent shell edge structure |
| Head | Head anatomy |
| Neck | Independent neck length, thickness and posture |
| Legs | Limb anatomy, including feet and claws |
| Tail | Tail anatomy |
| Eyes | Eye geometry and appearance |
| Beak | Independent beak morphology |
| Skin texture | Skin surface detail |
| Primary material | Fundamental material |
| Secondary material | Compatible secondary material/effect |
| Patterns | Independent markings and pigmentation patterns |
| Accessories | Optional physical additions |

## Confirmed accessory attachment regions

- Shell-top
- Shell-rim
- Head
- Limbs
- Tail

## Structural decisions

- Preserve the long-necked anatomy demonstrated by B (Saddleback Sage). Long necks must not be exclusive to that body preset.
- Head, neck and shell profile are independently selectable categories. Scutes and rim remain independently switchable.
- Existing body candidates and head studies are preserved. Approval of the foundation is not a blanket approval of every individual variant, material, accessory or random-generation rule.
- Individual variants, compatibility, and visual treatment will be developed and reviewed with Matthew. No final choice of a default body or head was explicitly made in this approval.
- Shell profile is the suggested first category for exploration, not an approved catalogue.

## Workflow boundaries

Use genuine procedural 3D SDF geometry; raymarch each facing/frame independently. No diffusion, mirrored sprites or painted substitutes. Battle Angle: -25 degrees yaw, 24 degrees downward pitch. Mantis remains the visual benchmark.

Preserve exact source, configurations and renders for experiments, including rejected alternatives. Keep experimental work separate from approved work and track it on GitHub. No gameplay, combat, trait probabilities, Godot integration or changes to existing beasts without explicit authorization. Xuanwu remains a future goal.

This is a documentation-only approval checkpoint. No generator changes, new renders or test runs are part of this commit.


## 2026-12-16: shell, scute and material architecture

Matthew approved shell profiles A–J and scutes 1, 3, 4, 6–10; bare shell 0 remains optional. Scutes 2 and 5 are rejected and retained only for historical replay. Skin and shell materials must be independently selectable across every Great Tortoise, with scute/rim inheritance and optional overrides. This approves the slot architecture, not every natural pigment preset or a default body. Preserve skin texture as an independent geometry layer. The future universal battle-damage design is recorded in [BATTLE_DAMAGE_DESIGN.md](layered_generator/BATTLE_DAMAGE_DESIGN.md); not implemented. The tested Python/C implementation and catalog are in [layered_generator](layered_generator/README.md). No Godot integration, random weights or other beast changes.
