# Great Serpent — 3D SDF prototype (Colossus)

A separate, reversible prototype. The game still uses the legacy layered Serpent in
`assets/generated/beasts/serpent/`; nothing here replaces it yet.

**Approved so far:** foundation **E, Ancient Colossus**, as the body; its "reduced sway" slither.
**In review:** step 2 of `START_HERE.md` §5, the head port.

| File | What it is |
| --- | --- |
| `foundations.py` | The five anatomy candidates (A–E) from Foundation Review 01. Uses the approved Mantis raymarcher/camera (`docs/art/mantis/restored/mantis/core/`) and the game palettes unchanged. |
| `colossus.py` | The Colossus with the legacy heads (`blunt`, `viper`, `cobra`, `whip`), a hinged jaw, the red mouth, upper and lower fangs and the forked tongue. One pair of eyes per head; the legacy 1/3/6-eye layouts are not carried over (Matthew's call). Every head part sits in the head's own frame, so it rides any pose. |
| `slither.py` | Move/slither: E's full arc length, taper and head laid flat; a narrow wave runs from behind the neck to the tail while the head stays steady. 8 frames, 10 fps, tongue flick once a loop. The cobra's hood folds while it slithers and spreads when it rears. |
| `win/` | MSVC build of the raymarcher for Windows (`win\build.bat` → `build\raymarch.dll`). Linux/macOS builds it with gcc on first run. |

Run (Python 3.12, NumPy, SciPy, Pillow):

    python colossus.py                       # renders/heads/heads.png
    python slither.py out --views battle --w 288 --h 216 --py 124 --head cobra
    python slither.py out --views side   --w 464 --h 176 --py 130 --head cobra
    python foundations.py                    # the A–E foundation sheets

Camera: orthographic 1.4 px/unit, 24° pitch, battle yaw −25°, side −90°, 2×2 samples with 3/4
coverage. Rest frames are 240×192 (pivot 120,138). The slither needs wider frames for the
Colossus's full length: battle 288×216 (pivot 144,124), side 464×176 (pivot 232,130). Every
render asserts its bounds stay inside the frame.

Next (`START_HERE.md` §5): horns and spines on the head anchors, then belly/stripe/spot
patterns, surfaces and materials, then idle/bite/crush.
