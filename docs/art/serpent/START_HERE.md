# Next art project: Serpent — migrate layered sheets to a unified 3D SDF scene
2026-12-18. Matthew concluded the Great Tortoise art checkpoint and selected the Serpent as the next species. This is a handoff, not an implemented conversion.

## Verified existing source locations
Repository: matthewgreene33/temple-life-sim. Current default branch has the legacy serpent layer system described by `docs/beast-layers.md`. Original development reference branch: `claude/beast-layers` (check it before assuming differences). Read these files at the current relevant commit before building:
- `assets/tools/beast_snake.py`: current generator (body spine and pose, heads, head-part anchors, pattern categories, materials, surface and overlay rules).
- `assets/tools/sdf3d.py`: legacy SDF/camera/raymarch toolkit. The existing art already uses SDF techniques to generate separate layered sprites; the desired change is to build and shade a unified, depth-resolved 3D model per pose.
- `assets/tools/beast_materials.py`, `assets/tools/palettes.py`: shared surface, crack, overlay, palette rules.
- `assets/generated/beasts/serpent/`: existing body, belly, stripes, horns, organics and emission layers plus sheet.json; preserve for comparison and fallback.
- `tools/monster_builder/animals.py`: current Serpent adapter stacks the layered sheets.
- `scripts/render/beast_look.gd`, `scripts/beast_data.gd`, `scripts/beast.gd`: game representation, part ownership, rendering and combat dependencies.
- `docs/art/mantis/restored/`: approved unified modular Mantis renderer and presets; `docs/art/tortoise/rim_finished/`: completed Great Tortoise renderer and handoff (Review 31).

## First review: foundational Serpent anatomy
1. Inventory legacy options and render existing default baseline. Capture exact appearance and native scale before changing anything.
2. Create a separate, non-destructive Serpent 3D prototype, e.g. `docs/art/serpent/sdf/`. Start with one neutral head and one continuous smooth tapered spine/body shape, with a coherent belly and actual rounded head and jaw hinge. Use one shared 3D frame chain for all future layers.
3. Use the approved beast renderer conventions: orthographic native 1.4 px/unit, 24-degree pitch, -25-degree battle view, -90-degree side and additional front/rear checks. Keep pixel-art hard edges, palette lighting, relief/detail, and stable registration; do not use diffusion or screen-space pasted artwork. Confirm the gameplay scale against legacy serpent and the beast camera contract, not merely a scaled study.
4. Show enlarged battle and side actual renders plus native scale in chat for Matthew's approval before adding variations.
5. Only after neutral anatomy is approved: modular heads, eye layer, jaw/fangs, horns/spines, body and belly patterns, tail variants, skin surfaces, separate materials/overlays, and other parts as appropriate. Preserve existing approved layer identities or map them explicitly. All geometry and shading should use model-local part coordinates with actual depth occlusion and owner tags, including effects and future severing.
6. Move idle/slither/bite/crush from the legacy 4-direction six-frame format into coherent whole-body posed renders. Verify head orientation, fixed arc length, smooth taper, grounded motion, jaw articulation, depth ordering and frame-to-frame registration. Keep current gameplay assets until actual integration is validated.

## Guardrails
The legacy serpent is a working layered system with an original material hierarchy (hide, overlays, crack fillers, patterns); preserve semantic choices, not necessarily flat composition. Do not redesign or delete existing layers before inventorying and mapping them. Do not alter Mantis or Tortoise approved art to facilitate serpent conversion. Build a reversible prototype, review comparative actual SDF outputs first; do not push unapproved visual variants. New Serpent game integration and Monster Builder adapter changes are subsequent stages, not part of this handoff.
