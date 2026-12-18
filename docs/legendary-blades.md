# Legendary Blades: Procedural Swords Built Like the Great Beasts

*Design doc section, companion to great-beasts.md (in the project's design folder) and
systems-map.md §26. Built with the Dwarf Fortress forgotten-beasts technique
([reference/df-procedural-beasts-talk.md](reference/df-procedural-beasts-talk.md)): stack layers, and let
every layer change both the look and what the thing can do. Every blade is generated; none are copied.*

Code: `scripts/items/sword_data.gd` (tables), `scripts/items/blade.gd` (the blade, its body and mind),
`scripts/items/blade_forge.gd` (the generator), `scripts/items/sword_smith.gd` + `sword_art.gd` (the look).

---

## 1. The idea

A Great Beast is a base body + stacked parts + one element + one to three aspects, at a size. That gives
the "Horned Darkness Vampire Serpent": every word is a layer, and every layer is a look, a move, an
ability and a weakness. Legendary blades now work the same way:

| Beast | Blade |
|---|---|
| Base body (serpent, ox, mantis...) | **Form** (sword, saber, twin swords, great-sword, needle, fan, cane, whip-sword, hook sword, willow-leaf saber) |
| Stacked parts (horns, extra heads, wings) | **Extras**, one per slot (nine rings, saw back, hooked or forked tip, eye in the guard, beast-mouth guard, seven stars, a sutra, a chain...) |
| Element (fire, frost, ink...) | **Material** (star iron, black iron, jade, bronze, crystal, beast bone and horn, meteoric silver, lightning-struck peach wood, sea-quenched iron, cinnabar steel) |
| Aspects (Darkness, Vampire, Ghost...) | **Aspects** (Frost, Thunder, Burning, Thirsting, Singing, Weeping, Shadow, Mirror, Gentle, Ghost, Bone, Venom, Qi-Eating, Golden, Myriad) |
| Size (Large, Huge, Colossal) | **Rank** (Lesser, Great, Heaven-Shaking) |
| Parts with hit points; sever the horn and it can't charge | **Parts that wear**; snap the tip and it can't thrust, lose the rings and it can't ring |
| Hidden weaknesses, found by research or by watching | **Hidden banes**, found by seeing them happen |
| Name from its layers + a legend title | **Kind name** from its layers + its legendary name |
| Legend, sometimes wrong | Origin and lineage, with a false lore line sometimes |
| Mind: temperament, wants, intelligence | Will: temperament, wants, bonds, a spirit (unchanged) |

So a jian with nine rings, made of black iron, with Shadow and Thirsting is a
**Nine-Ringed Shadow Thirsting Sword**, and its legendary name might be *Little Midnight Who Bite*.

## 2. Generation (blade_forge.gd `generate`)

1. **Rank** is rolled (Lesser 62, Great 30, Heaven-Shaking 8). Rank sets how many aspects (1-2, 2-3, 3)
   and extras (0-1, 1-2, 2-3), the chance of a will and a spirit, the lineage length, toughness, power,
   value and starting resonance.
2. **Form** gives the base parts (tip, edge, spine, guard, grip, pommel, hook, fan ribs...), two or three
   techniques that need those parts, and a "feel" line.
3. **Extras** are stacked, one per slot (spine, tip, guard, inlay, pommel, tassel, grip, scabbard, edge),
   never on a form that can't take them. Each adds parts and usually a technique, an ability or a counter.
   The **Broken** extra is rare: its point snapped long ago and it cuts better for it.
4. **Material** gives the five-phase element of every technique, a technique of its own, an ability, its
   banes, an origin story and an omen.
5. **Aspects** each give a technique, an ability, banes, counters, a look and a name word.
6. Lineage, legendary name, legend (true and told), sometimes a false lore line, a curse, a spirit.

## 3. What each layer does in the game

- **Techniques.** A wielder fights with the blade's own techniques (`blade.pick_move`): a Hook Sword
  hooks legs, a Nine-Ringed saber rings and stuns, a Myriad blade becomes ten thousand flying swords.
  Each technique uses combat's existing effects (stun, sweep, combo, guard, drain, sever, shatter,
  disrupt) and carries the material's five-phase element.
- **Rank, steel and damage** scale every strike (`strike_mult`).
- **Skill and evasion** from extras (an eye in the guard, a dragon-coiled grip, nine tassels, a shadow)
  are added to the wielder.
- **Counters.** A blade carries some of the beasts' own weaknesses into the fight: peach wood, mirrors,
  the bell (nine rings, Singing, bronze), red (cinnabar), fire, water, wind (singing holes), a rooster's
  crow (a cockscomb guard), the true names in a carved sutra. When it strikes a beast with that weakness,
  the blow lands harder, the beast flinches, and the temple **learns the weakness by watching**
  (beast_encounter.gd `learn`).
- **Banes** are hidden flaws: full sunlight (Shadow, black iron), the dark (Mirror, crystal), rain
  (Burning, peach wood), a fire- or water-phase foe (Frost, Burning, sea iron, cinnabar), its own kind
  (beast bone and horn, Venom: it will not bite the kind of beast it came from), a full belly (Thirsting,
  Qi-Eating after a kill), a liar's hand (Golden, Myriad), a cruel hand (Gentle). Each weakens the blow;
  the first time it happens, the log says so and the blade's sheet remembers.
- **Wear.** Hard hides and parried claws wear the blade part by part. A broken part loses its techniques
  and abilities (`loss_text` says which); a notched edge cuts worse; break every edge and the blade is
  broken until a smith reforges it. The damage shows on the drawing.

## 4. The look

Every layer has a `look`: decorations for `sword_art.gd` (rings on the spine, saw teeth, a barbed or
forked tip, an eye that blinks in the guard, a cockscomb crest, seven gold stars, a carved sutra, a blood
groove, singing holes, a chain, a pommel blade, nine tassels; and for aspects frost rime, sparks, rising
embers, pulsing red veins, a hum, tears, clinging shadow, a moving mirror sheen, falling petals, a
half-transparent ghost blade, bone ribs, green venom drips, qi mist, gold glints, echo blades) and spec
keys it forces (guard, grip, scabbard, tassel, silk, style). Wear draws too: a jagged snapped tip, bites
out of a notched edge, a blade broken in half, scattered rings, a shut eye. The look is seeded by the
blade itself, so the same blade always looks the same.

## 4b. A hundred bodies and a hundred tips (blade_shapes.gd)

Every blade's outline is built from two parts, the same way a beast is built from a body and stacked extras.

- **Body = silhouette × spine (100).** Silhouettes: straight, tapering, leaf, waisted, broadening, oxtail, curved, recurved, wavy, stepped. Spines: plain, clipped, notched, saw, ridged, false edge, scalloped, spurred, twice-waisted, stepped back. A silhouette sets speed and how much of the blade cuts; a spine adds edge, evasion or a toothed back.
- **Tip = point × tip extra (100).** Points: spear, clipped, chisel, round, square, angled, needle, leaf, crescent, upswept. Extras: plain, forked, barbed, hooked, notched, double barb, trident, serrated, flame, hollow. The point scales thrust and edge moves; the extra adds a small fight effect (sever, guard catch, combo and so on) and power.
- Each body and tip has a name word used in descriptions ("Its blade is a wavy, saw-backed body ending in a needle point with barbs").
- Everyday swords pick shapes that suit their style (sword_smith.gd `STYLE_SHAPES`); legendary blades roll freely, with oddities forcing a fit (a Forked oddity gives a forked tip, Saw Back a saw spine).
- The outline is a real polygon (Geometry2D merge/clip), so shading, the ridge, breaks and snapped tips all follow it. Saved as `body` and `tip` strings.
- `tools/shape_sheet.gd` renders all 100 bodies and all 100 tips for review.

## 5. Forged from a beast (blade_forge.gd `forge_from_beast`)

Give it the slain beast itself and the blade inherits it: its body picks the form (serpent: whip-sword,
mantis: twin swords, ox: great-sword), a horn makes a horn blade, its aspects and element become aspects
(Vampire: Thirsting, Plague: Venom, Mother: Myriad, Fire: Burning), its parts become extras (tusks: a
beast-mouth guard, spines: a saw back, fox tails: nine tassels, extra eyes: an eye in the guard, wings: a
chain), a Colossal beast or a dragon makes a Heaven-Shaking blade, and the beast becomes its spirit. Its
bane is its own kind.

## 6. Saves

Only layer ids, part wear and the story are saved; everything else is rebuilt from the tables on load.
Blades saved before this change come back with the parts and techniques their layers give them.

## 7. Next

- Wire `forge_from_beast` into the Season: after a beast is slain, a smith forges its horn or bone.
- Let researchers in the Scripture Pavilion find a blade's banes, the way they find a beast's weaknesses.
- Give the Hall of Works a reforging job for broken blades.
