# Great Cat builder

Everything that makes the Great Cat's art, kept together so it can be worked on by itself.

| File | What it does |
|---|---|
| `beast_cat.py` | The cat itself: skeleton and poses (`rig`, `body_pose`, `paw_target`), the shapes (`model`), the category tables at the top (heads, tails, patterns, horn, spine and wing styles) and the sheet build. Writes `assets/generated/beasts/cat/` |
| `cat_previews.py` | Review pictures from the built sheets: base, every animation, random rolls, a build-up sheet, one GIF per animation |
| `test_cat_motion.py` | Pose checks with no rendering: bone lengths, planted paws, walk steps, and the order of each attack |

It uses the shared tools one folder up (`sdf3d.py`, `beast_materials.py`, `palettes.py`, and the
`MATERIALS` table in `beast_snake.py`). The game side is `scripts/render/beast_look.gd` and
`tests/test_cat_look.gd`. How the layers work is in `docs/beast-layers.md`.

```sh
python3 assets/tools/cat/beast_cat.py                  # rebuild every sheet (about 20 minutes on 4 cores)
python3 -m unittest discover -s assets/tools/cat -p "test_*.py"
python3 assets/tools/cat/cat_previews.py /tmp/cat_previews
```

To try a change quickly, render one frame from `assets/tools/cat` before a full build:

```python
import beast_cat as C
layers = C.render_frame("pounce", "left", 3)   # {layer: (index, normal, depth)}
```

To add a variety (a head, a tail, a pattern), add its name to the table at the top of
`beast_cat.py` and the code that draws it in `model()`. The game picks it up from `sheet.json`
after a rebuild.
