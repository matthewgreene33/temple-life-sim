# Outstanding issues

Not every design is pixel identical. The complete numbers are in MATRIX.md.

**Not exact**

- **Presets.** Ruby Duelist differs by 102 to 181 pixels per view of about 2,600 to 3,070. Regent by 96 to 281, Viper by 57 to 178. The differences are in antennae, blades, hilts, eyes and a few head pixels.
- **Feather antennae** are the weakest part in the Regent, above all from the rear. The antenna board only showed front and right.
- **Thorn, Cleaver, Sword and Scimitar** have correct outlines within a few pixels, but interior tones still differ: 21 to 118 px per view. Antler jaws differ by up to 68.
- **Jade** differs by 51 and 64 px. The placement of its white glints was approximated.
- **Fire and Frost studies** survive only as resampled chat images, so exactness cannot be proven. Hot seams and ice veins match well. The Chitin + Frost dusting field was not recovered and is an approximation (318 and 535 px). One flame behind Living Flame's head could not be reconciled with the side view and is left out.
- **Eyes.** Swirl now follows its recovered curve on every head. The other 23 styles match their boards, but were only drawn on the Classic head there. On other heads Slit, Ruby Slit and Star Pupil can show a stray pixel.
- **Gold, Silver, Bronze** differ by 6 and 9 px.

**Your decisions**

- Hammerhead eyes were rounded at your request and so differ from the original board on purpose.
- The restored renders were accepted as a whole on 15 December 2026. See APPROVAL.md.
- Spiral antenna: `spiral` follows the original board. `spiral_tilt` keeps the last rebuild you approved. Both have the open oval profile. See `galleries/comparisons/spiral_two_versions.png`.
- Amber Mosaic stays pending and out of the random pool. The viper head stays experimental.
- Living Bone + Fire remains unresolved, as you left it. It is never rolled.

**Limits**

- Left and rear views of most heads, jaws, antennae and scythes have no original to compare with. They are true renders of the same 3D shape.
- Combinations beyond the archived boards are new renders with no original. Compatibility rules in `mantis/rules.py` are my conservative proposal, not your roll tables.
- With the Broad body, Scimitar and Feather antennae, frame 3 of the praying strike reaches the side edge of the 240 px canvas.
- The 0281 Refined Materials board was not rebuilt. Your later decisions replaced those designs.
- Not integrated or tested in Godot. Nothing was committed, pushed or merged.
