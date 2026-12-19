# HD-2D rendering pipeline

Runtime side of [disciple-sprites.md](disciple-sprites.md) §2 and §11. The art itself comes from
`assets/generated/` (see `assets/README.md`); this code draws it in a lit 3D world.

**In the game:** the diorama view is the default; press **O** during a Season to switch to the flat map and back (`scripts/render/diorama_view.gd`):
the live temple built by `temple_diorama.gd` from this Season's generated layout, every person as a
layered sprite with the same look as on the flat map, the day/night cycle on the temple clock.
The flat map keeps running underneath, so the camera, clicks, follow and the UI all still work.
Buildings get curved tiled roofs (`temple_halls.gd`) in their generated wall and roof styles,
which fade while someone is inside or the mouse points in, like the flat map's roofs. Plants
(`temple_foliage.gd`) are crossed pixel-art cards: grass, wildflowers, bushes, bamboo groves and
pines on the hillside, weeds between the courtyard stones (more on a grass-themed temple), and
leafy crowns on the trees. Both are built from the map alone and load separately, so a mistake in
one only loses that layer. Walls have a stone plinth, lacquered posts, tiled copings and lattice windows. Furniture and
props come from `temple_props.gd` (beds with quilts, tables, cabinets, a bronze ding, stone
lanterns, guardian lions, a lotus-throne statue and about fifty more). `temple_surroundings.gd`
adds the mountain past the map's edge: slopes with pines and bamboo, a drop in front of the
ledge, and distant ridges in the haze. `diorama_fire.gd` reads the fire sim and shows burning
tiles as pixel flames lit by one flickering light per 4x4 block, smoke as grey puffs, and burnt
ground and rubble; it only reads `environment_sim.gd`, so changes to the fire rules show up on
their own. Not yet in 3D: animals, items on the ground, emotes and barks.

**Free camera.** The flat map's camera still says where you look and how close (the wheel zooms
right down to street level in the diorama); `diorama_view.gd` adds from which side and how
steeply: middle-drag orbits and tilts, **[** / **]** turn 45°, Shift+wheel tilts, Home resets.
WASD, drags and the player's walking keys turn with the camera (`main.view_dir()`), so W is
always "away from the camera". What makes every angle work:
- Walls are built full height on every side, and `shaders/hd2d/wall_cutaway.gdshader` fades
  whichever side of each building faces the camera to a see-through ghost (a dithered fade;
  the foot of the wall stays solid), plus any wall in the line of sight to
  the spot the camera looks at, and hides walls right next to a low camera. Each wall vertex carries its outward direction and
  its tile in CUSTOM0/CUSTOM1 (`temple_diorama.gd`).
- Sprites remember the way they face on the ground (`LayeredSprite3D.world_dir`) and pick
  their drawn facing from it and the camera each frame; beasts go through
  `diorama_view.view_facing()`.
- Roofs between a low camera and what it looks at fade, the camera never drops below head
  height or into the hillside, plants dissolve right in front of it, and the mountains are
  three rings all round the temple (`temple_surroundings.gd`).

**Try it:** open `scenes/hd2d_demo.tscn` and press **F6**. Without `assets/generated/` it uses
code-drawn placeholder parts, so it always runs.

| Piece | File |
|---|---|
| Palette-swap sprite shader (grey index → palette row, normal-mapped light, glow, Y-billboard, wrap lighting, rim light) | `shaders/hd2d/palette_sprite.gdshaderinc`, `palette_sprite.gdshader`, `palette_sprite_translucent.gdshader` (ghosts) |
| Palette bank: default skin/hair/rank/hall/material palettes, the rule-breaking fx palettes (fire, ghost, jade statue, restless dead, qi deviation, ink wash), loader for `palettes.png` + `palettes.json` | `scripts/render/palette_bank.gd` |
| Sheet layouts and part loading (`sheet.json`, `_n.png` normals, `_e.png` emission; normals generated when missing) | `scripts/render/sprite_sheet.gd`, `normal_map_gen.gd` |
| Layered sprite node: stacks parts, animates, faces 4 ways (mirrors when a facing is missing), per-layer palettes, whole-body fx palette override, CPU **bake** to one atlas with live overlays kept separate, contact shadow | `scripts/render/layered_sprite_3d.gd` |
| Disciple looks from a seed or rank, same rules as `assets/tools/generator.py` | `scripts/render/disciple_look.gd` |
| Lanterns, braziers, hearths, candles, ghost fire: flickering light, pixel flame, glow halo, embers; light themselves at dusk | `scripts/render/flame_light.gd`, `shaders/hd2d/flame.gdshader`, `glow_halo.gdshader` |
| Day/night cycle: sun and moon, sky, ambient, fog, exposure; follows the sim clock if given one | `scripts/render/day_night_cycle.gd` |
| World look: ACES tonemap, HDR bloom, SSAO, fog, volumetric haze, colour grade, tilt-shift depth of field | `scripts/render/hd2d_environment.gd`, `shaders/hd2d/vignette.gdshader` |
| Camera rig: tilted narrow-FOV perspective, pan/zoom/turn, DOF kept on the target | `scripts/render/hd2d_camera.gd` |
| The temple map as a 3D diorama with cutaway south walls, props and lights | `scripts/render/temple_diorama.gd` |

## Data format (agreed with the art generator)

- Cells 32×48, pivot (16, 46) at the feet. 1 world unit = 1 map tile = 32 px.
- Grey index: slot `k` stored as `k*16+8`; decode `value >> 4`. Alpha 0 = empty.
  Slots: 1 outline, 2–6 shade ramp, 7 sheen, 8–15 family colours (eyes, lips, trim, ties...).
- Palettes: 16 opaque colours per row. Glow = `(255 - alpha) / 255`, or the row's `glow` list in
  `palettes.json`. Glowing pixels go into HDR emission, so bloom picks them up and they show in
  darkness ("fire palette" trick).
- Normal maps: OpenGL (+Y up). Mirrored frames flip the normal's X in the shader.

## Notes

- Depth of field, SSAO and volumetric fog need Forward+ (the project's renderer). On the
  Compatibility renderer you still get tonemapping, bloom and fog.
- Bake a disciple once it's generated (`sprite.bake()`), and again when their look changes. Layers
  added with `{"live": true}` (dirt, emotes, glowing eyes) stay as separate overlays.
- Hook the sim's clock in with `cycle.clock_node = main` (reads `total_minutes`).
- Headless tests (`tests/test_hd2d.gd`) cover the data side only: Godot 4.3's headless renderer
  logs an error for every mesh in the tree, so the demo scene is checked by eye.
