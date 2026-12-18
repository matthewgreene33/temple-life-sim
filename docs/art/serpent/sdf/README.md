# Great Serpent — 3D SDF prototype (Colossus)

A separate, reversible prototype. The game still uses the legacy layered Serpent in
`assets/generated/beasts/serpent/`; nothing here replaces it yet.

**Approved so far:** foundation **E, Ancient Colossus**, as the body; its "reduced sway" slither.
**In review:** step 2 of `START_HERE.md` §5, the head port.

| File | What it is |
| --- | --- |
| `foundations.py` | The five anatomy candidates (A–E) from Foundation Review 01. Uses the approved Mantis raymarcher/camera (`docs/art/mantis/restored/mantis/core/`) and the game palettes unchanged. |
| `colossus.py` | The Colossus with the legacy head ids, each **adapted from a real snake** rather than ported: `blunt` python (broad snout, lip heat pits), `viper` pit viper (wide triangular head, brow horns, face pit, long fangs, narrow neck), `cobra` (hood = the neck behind the head flattened and spread sideways), `whip` vine snake (long upturned snout, big forward eyes, keyhole pupils, sighting grooves). Slit, round or keyhole pupils per species. Hinged jaw, red mouth, upper and lower fangs, forked tongue. One pair of eyes per head; the legacy 1/3/6-eye layouts are not carried over. Heads are **modular pieces**: all sit on the one approved body and pose, none brings its own stance. |
| | **Original heads (current set):** `lantern` (tall dome, big low eyes), `blade` (flat arrowhead with swept cheek blades and a brow ridge), `crown` (ring of swept spikes round the back of the skull), `maw` (short deep face, heavy brow and jowls), `spade` (wide flat shovel head, eyes on turrets). Designed for this beast, not from any real snake or the legacy set; plus the adapted `blunt`, `viper` and `whip`. **Cobra** (rebuilt) is a head + upper-neck piece: it re-bends the last 64 units of whatever spine it gets into an upright column under a level head (lifting the head 12 units), and stands a tall, rounded, cupped hood built straight on along that column, two to three head-lengths long (pale front with throat bands, spectacle on the back). With the head carried low (slither) the neck is left alone and the hood folds to a slight flare. |
| `slither.py` | Move/slither: E's full arc length, taper and head laid flat; a narrow wave runs from behind the neck to the tail while the head stays steady. 8 frames, 10 fps, tongue flick once a loop. The cobra's hood folds while it slithers and spreads when it rears. |
| `win/` | MSVC build of the raymarcher for Windows (`win\build.bat` → `build\raymarch.dll`). Linux/macOS builds it with gcc on first run. |

Run (Python 3.12, NumPy, SciPy, Pillow):

    python colossus.py                       # renders/heads/straight.png, rest.png, heads.png
    python slither.py out --views battle --w 288 --h 216 --py 124 --head cobra
    python slither.py out --views side   --w 464 --h 176 --py 130 --head cobra
    python foundations.py                    # the A–E foundation sheets

Camera: orthographic 1.4 px/unit, 24° pitch, battle yaw −25°, side −90°, 2×2 samples with 3/4
coverage. Rest frames are 240×192 (pivot 120,138). The slither needs wider frames for the
Colossus's full length: battle 288×216 (pivot 144,124), side 464×176 (pivot 232,130). Every
render asserts its bounds stay inside the frame.

Porting rules (Matthew): adapt each legacy idea to how it really works, don't copy its old
shapes; build modular pieces on the approved body rather than new poses; and build each
piece straight on (head-on, on a straight neck: `straight_spine()`, `renders/heads/straight.png`),
then let it bend onto the pose. Neck pieces use the head's frame carried down the neck
without twist, so they lie the same way on every pose.

Next (`START_HERE.md` §5): horns and spines on the head anchors, then belly/stripe/spot
patterns, surfaces and materials, then idle/bite/crush.
