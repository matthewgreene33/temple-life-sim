# Reference: "Making procedural beasts for Dwarf Fortress" (Jacob Bowman)

Transcript supplied by Grongy on 2026-11-30. YouTube: https://youtu.be/Hnwz8hCF77Y
The full timestamped transcript is in the project thread. Key points, by timestamp:

- 0:00–1:47 Forgotten beasts are procedural creatures: a base animal plus odd adaptations (external ribs, scales, fire breath, extra legs/eyes, feathers).
- 1:47–3:10 Thirteen base creature sprites; every creature type maps to the closest one ("a shrimp is close enough to a scorpion"). This solves the multiplicative art problem.
- 3:10–5:14 Part layers: tails, extra/fewer legs, eyes, shells, trunks, antennae, beaks, quills, spines, plates, external ribs, horns (stacked for counts), wings (bug, feather, bat), proboscis.
- 5:14–6:52 Palette swaps from a grey default palette; also used for all materials and metals on items.
- 6:52–8:29 Single-material creatures look like statues; an "organics" layer (white teeth, red mouth, eyes) makes them look alive again.
- 8:29–10:01 The fire palette breaks the dark-to-bright ordering, so shadow pixels turn bright and things glow, for free. Works on items too.
- 10:01–12:35 Decorations layer: stripes, spots, bellies, wing patterns. Stackable and palettized. Glowing-eye layer usable alone in darkness.
- 12:35–13:00 The "turkey test": a creature in browns and greys should look natural.
- 13:00–15:25 Same system for people: necromancer experiments with extra parts and missing limbs (crutches). Animal-people use about 6 body shapes so armour is drawn once per shape.
- 15:25–16:07 Portraits built from the same parts, including equipment (a six-armed character can hold five shields and a sword).
- 16:07–17:05 32×32 small versions for statues carved by dwarves, in a single stone colour.
- 17:05–end Upcoming: wizard workshops built from layered parts.
