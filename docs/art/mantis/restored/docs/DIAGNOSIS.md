# Why the rebuilds looked worse than the originals

The renderer was never the problem. The surviving original builders reproduce 19 of the 36 boards today, 18 of them exactly and one within 2 pixels. The loss was in what had been rebuilt around them.

1. **Polished hides were shaded at the wrong stage.** Rebuilds mixed reflections into the lighting and then quantised, which gave mottled plastic. The originals quantised first, then moved whole tones up or down using a 3D field fixed to the body. Restoring that order made Ruby, Sapphire and Amethyst exact (0 px) and the metals 6 to 9 px. Source: `mantis/materials.py`, `slots`.
2. **The cell noise was missing.** It survived in the Serpent library (`beast_snake.py` on `claude/beast-layers`), together with the viper head and its eyes. The same function drives gem facets, stone slabs, ice veins and hot seams. Source: `materials.py`, `cells`.
3. **Anatomy boards used a different sub-pixel origin.** Heads, eyes, jaws and antennae were drawn with the skull centred on an exact pixel. Earlier fits ignored that and bent the geometry to compensate. With the right origin, Classic matches at 0 px and other parts could be solved properly.
4. **Blades lost a material and their true shape.** Sword and scimitar hilts have a dark cord wrap between pommel and guard. The brass ramp was one tone too bright. The blades are flattened, not round. Source: `mantis/core/blade.py`, `anatomy.py`, `materials.py`.
5. **Eye rules were fitted to the wrong registration.** With the origin corrected, all 24 styles were refitted as rules in the eye's own 3D space, so they hold in any facing and pose. Source: `mantis/data/eyes.json`, `generator.eye_tile`.
6. **Patterns slid during motion.** Material fields are now evaluated in the rest pose, so facets and grain stay on the body. Source: `engine.capture`.

## Tested along the way and rejected

Mixing reflection into the lighting, per-view highlight masks, fitting heads without the sub-pixel origin, round blades, closed-loop spiral antennae, flames in front of the elbows, and shadow wisps that stayed after their arm was removed.
