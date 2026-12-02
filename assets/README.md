# Procedural art assets

All art here is **generated from code** (`tools/`), in the HD-2D style the
design asks for: small pixel sprites with hand-shaded-looking ramps, plus
normal maps so the game can light them with real lanterns, fire and moonlight.
Nothing is hand-drawn and nothing is copied from another game.

The method follows `docs/disciple-sprites.md` (the Dwarf Fortress layered
parts talk): a small set of bodies, many interchangeable part layers, every
part stored in a grey **index** palette and recoloured at runtime, so a few
hundred parts make a practically endless cast.

## How the parts are made

Each part (robe, hairstyle, beard, sash...) is modelled once as a handful of
3D shapes on a shared skeleton (`tools/disciple.py`) and rendered by a tiny
signed-distance-field renderer (`tools/sdf3d.py`):

- **Same skeleton for every part**, so any hairstyle fits any robe on any
  body, on every frame of every animation, in every facing.
- **4 facings for free**: the camera turns around the model.
- **Normal maps for free**: they come straight from the 3D shapes.
- Shading is quantised to a 5-step hue-shifted ramp with outlines and inner
  crease lines, so it reads as pixel art, not a 3D render.
- **Portraits reuse the same 3D parts** at 4x scale, so a disciple's portrait
  always shows the same hairstyle, beard, robe and colours as their sprite.
  Face features are pixel-drawn stamps with 9 emotions.

## What's generated (`generated/`)

| Folder | Contents |
|---|---|
| `disciples/<shape>_<m\|f>/` | 12 bodies (child, slim, average, broad, heavy, elder x men's/women's build). One sheet per part variant: `body`, `legwear_{trousers,wrapped}`, `shoes_{cloth,sandals}`, `robe_{work_tunic,standard,formal}`, `sash_knot`, `face_{plain,bright,narrow,stern,soft}`, `beard_{moustache,goatee,full,long}`, `hair_{topknot,ponytail,long,twin_buns,braid,cropped,shaved}`. Each has `<part>_n.png` (normal map). `sheet.json` gives the layout. |
| `portraits/<body>/<head>.png` | 96x96 portrait part atlas per body and head shape (oval, round, square, long, heart): body, robes, hair, beards, plus eyes (5 shapes x 9 emotions), brows (4 x 9), mouths (9), noses (4), extras (blush, freckles, wrinkles, mole, scar). `<head>.json` maps names to cells. |
| `palettes/` | `palettes.png` (one 16-slot row per palette), `palettes.json` (row names + glow lists), `palettes_swatch.png` for humans. |
| `tiles/` | 32x32 seamless tiles with normal maps: flagstone x3, wood floor x2, grass x2, earth x2, grey roof, red wall x2, stone step, red pillar. `atlas.png` + `atlas.json`. |
| `beasts/serpent/` | Great Beast serpent base, 96x96, idle x 4 facings: `body`, `belly` and `stripes` (decorations), `horns` (part), `organics` (eyes, tongue, fangs), `organics_e.png` emission mask. |
| `parts.json` | Catalogue of every option, draw orders and rank rules for a generator. |

## Formats

- **Sprite cells** are 32x48, pivot (16,46) at the feet. Sheets have 6
  columns and 8 rows: idle down, left, right, up (4 frames), then walk down,
  left, right, up (6 frames).
- **Grey index**: palette slot `k` is stored as grey `k*16+8` with alpha 255;
  alpha 0 is empty. Decode with `slot = value >> 4`.
  Slots: 1 outline, 2-6 shade ramp (dark to light), 7 sheen, 8-15 fixed
  colours of that family (collar trim, eye, lips, hair tie, hairpin...).
- **Palettes**: 16 slots per row, opaque colours; glow is
  `(255 - alpha) / 255` (the "fire trick" palettes glow).
- **Normal maps**: OpenGL convention (+Y up), as Godot expects. If you mirror
  a left-facing frame to get right, flip the normal's X.
- **Draw order** (back to front): body, legwear, shoes, robe, sash, face,
  beard, hair. Portraits: body, robe, nose, extra, mouth, eyes, brows, beard,
  hair.

## Rebuilding

Needs Python 3 with numpy and Pillow.

```
cd assets/tools
python3 build_disciples.py          # all 12 bodies (about 10 min on 4 cores)
python3 build_disciples.py slim_f   # just one
python3 portrait.py                 # all portrait atlases
python3 tiles.py
python3 beast_snake.py
python3 -c "import palettes; palettes.export('../generated/palettes')"
python3 -c "import generator; generator.write_catalog('../generated/parts.json')"
python3 previews.py                 # preview images in assets/previews/
```

`tools/generator.py` is a reference random-disciple generator (rank decides
robe and whether the head is shaved, age decides hair colour and beards) and
`tools/compose.py` a reference compositor, so the in-game shader can be
checked against them.

## Adding parts

Add a function in `tools/disciple.py` that returns a few primitives (`E`
ellipsoid, `S` sphere, `C` round cone, `K` flat cone, `B` box) placed on the
skeleton joints (`J['head']`, `J['wristL']`...), register it in
`build_disciples.VARIANTS`, and rebuild. It will fit every body, frame and
facing automatically.
