# Disciple Sprites: Procedural Layered Pixel Art for HD-2D

*Design doc section. Jumping-off point: "Making procedural beasts for Dwarf Fortress" by Jacob Bowman, an artist on Dwarf Fortress Steam Edition (transcript supplied by Grongy). We use the techniques from that talk; the art itself is our own.*

---

## 1. What the talk teaches (summary)

Dwarf Fortress has a **multiplicative art problem**: every creature can be giant, baby, zombie, made of fire, missing an arm, and so on. Drawing every combination is impossible. The talk solves it with layers:

1. **A small set of base bodies.** Every creature maps to one of 13 base body types ("a shrimp is close enough to a scorpion"). Animal-people use about 6 body shapes, so **armour is drawn once per shape and fits everything**.
2. **Part layers.** Tails, horns, extra eyes, wings, spines, shells and antennae are drawn separately and attached. Counts are made by stacking (three horns = one horn layer plus two).
3. **Palette swaps from a grey default.** All sprites are drawn in a neutral grey "index" palette, then recoloured with palette tables. The same sword works in iron, copper or steel.
4. **Rule-breaking palettes for magic.** A normal palette runs dark (outline) to bright. The fire palette breaks that order, so shadow pixels turn bright, which **makes anything look like it glows, for free**.
5. **An "organics" layer.** A one-material creature looks like a statue. A thin layer that puts the white back on teeth and red in the mouth (plus eyes) makes it look alive again.
6. **A decorations layer.** Stripes, spots and pale bellies are separate, palette-swappable and **stackable**, so you get a "natural" variety of looks.
7. **Separate glow layers** (glowing eyes) that can be shown alone in darkness.
8. **Missing parts.** Missing limbs are removable, with props like crutches added.
9. **Portraits** built from the same parts at a larger size, wearing equipment.
10. **Small-scale versions** (statues) are generated from the same rules in one colour.

**Our takeaway:** draw a modest number of parts very well, make them line up perfectly, and let layering plus palettes produce hundreds of distinct disciples.

---

## 2. What's different for us: HD-2D lighting

Dwarf Fortress is flat-lit. We want pixel sprites standing in a 3D world with real lights (lanterns, fire, moonlight, the glow of the alchemy furnace). That adds three requirements:

1. **Every layer needs a normal map.** A normal map tells the lighting which way each pixel faces, so a lantern on the left lights the left side of the robe. Normal maps don't depend on colour, so **palette swaps still work**: one normal map serves every colour of a part. Normal maps can be generated with tools (Laigter, SpriteIlluminator) and touched up by hand.
2. **Palette swaps happen in a shader at runtime.** The sprite stores grey index values. A small palette texture maps them to colours. Lighting is applied after recolouring.
3. **Glow becomes emission.** The talk's "fire palette" trick translates into an **emission mask**: pixels that glow ignore darkness and can even cast a little light. Qi auras, ghost fire, burning robes and glowing eyes all come from this.

**Size (decided):** sprites are **24–32 px wide and 32–48 px tall**. A standing adult is about 44–48 px tall, and children and stooped elders are nearer 32–38 px. All layers share one 32×48 canvas.

**What that size means.** A face on the sprite is only about 6–8 px across, so the in-world sprite can show eyes, brows, a mouth shape and a beard, and not much more. **Fine detail and readable emotion move to the portrait** (§8). On the sprite itself, identity comes from silhouette, hair, colour and posture, and emotion comes from emote bubbles and body language.

---

## 3. The disciple layer stack

Drawn back to front. Every layer shares the **same canvas size, pivot point and frame layout**, so any part fits any body on any frame.

| # | Layer | Options (first pass) | Palette | Driven by |
|---|---|---|---|---|
| 1 | **Back items** | Sword on back, bundle of firewood, scroll case, back banner | Material palettes | Role, inventory |
| 2 | **Body base** | 6 shapes (child, slim, average, broad, heavy, stooped elder), each in a men's and a women's build, so 12 bases. Robes are cut to fit both builds of a shape. | Skin ramps | Age, gender, generation |
| 3 | **Inner clothes** | Trousers, leggings, wrapped shins, sandals or straw shoes, barefoot | Cloth palettes | Rank, season, wealth |
| 4 | **Outer robe** | Work tunic, standard robe, long formal robe, Elder's robe, Abbot's robe, kasaya sash | **Rank colour** | Rank, hall (§3 of Systems Map) |
| 5 | **Belt and sash** | Plain cord, sash, sash with knot | **Hall colour** | Hall |
| 6 | **Wear and tear** (our "decorations") | Patches, mud hem, soot, food stains, sweat, blood, burn holes, torn sleeve | Stackable, own palettes | **Live state**: cleanliness, fire, fights |
| 7 | **Head base** | 6–8 face shapes per body family | Skin ramps | Generation |
| 8 | **Face** | Eyes (with emotion frames), brows, mouth, nose; age lines, moles, scars, freckles | Skin, eye palettes | Generation, emotion, injuries |
| 9 | **Hair** | Shaved, shaved with ordination dots, stubble, topknot, high ponytail, twin buns, single braid, hair loops with pins, loose long hair; beards and moustaches for older men | Hair ramps (black, brown, grey, white) | Rank (ordained or lay), age, vanity |
| 10 | **Headwear** | Straw hat, cloth cap, headband, flower behind ear | Material palettes | Weather, role, quirks |
| 11 | **Held items** | Broom, bucket, staff, sword, prayer beads, book, teacup, wine gourd | Material palettes | Current action |
| 12 | **Signature accessory** | Charm, bracelet, carved pendant, pet on shoulder (crane chick, monkey, cat) | Own palette | **Personality** (§6) |
| 13 | **Injury and aid** | Bandages, sling, eyepatch, crutch, missing hand or arm | — | Damage system |
| 14 | **Emission / effects** | Qi aura, glowing eyes, ghost glow, burning | Emission palettes | Cultivation, spirits, fire |
| 15 | **Emote bubble** | `!` `?` `…` heart, anger vein, sweat drop, lightbulb | Fixed | Emotion system |

**Combinatorics.** Six bodies × eight faces × twelve hairstyles × six robes × eight skin ramps × hall and rank colours × accessories gives **hundreds of thousands** of distinct base looks before wear, injuries and emotions. It is enough that every disciple in every Season looks like a new person.

---

## 4. The uniform problem

A temple is the hardest place to make people look different: everyone wears the same robes and many shave their heads. Dwarf Fortress solves variety with colour and parts. We have to solve it inside a uniform, as real temples do:

- **Silhouette first.** Body shape, height, posture (§6) and the one or two items they always carry should identify a disciple from across a courtyard.
- **Hair separates ranks** (decided). New disciples are lay students and keep their own hair. Ordination (shaving) becomes a **visible life event** within the Season.
- **Faces carry identity in close-ups and portraits** (§8).
- **The signature accessory** is small but always there, and always the same colour.
- **How someone wears the uniform** is personality: neat or crooked, clean or stained, sleeves rolled up or hanging, belt tight or sloppy (§6).

---

## 5. Palettes

All palettes are small lookup tables applied by a shader.

**Normal palettes** (dark outline to bright highlight):
- **Skin:** about 8 ramps.
- **Hair:** black, dark brown, brown, salt-and-pepper, grey, white.
- **Cloth:** rank colours (outer grey, inner ochre, core saffron, elder deep red, Abbot gold and red; final colours to be decided), hall colours for sashes, and dyed lay clothes for visitors.
- **Materials:** wood, bamboo, iron, bronze, jade, gold, paper.

**Rule-breaking palettes** (the talk's fire trick, plus emission):
- **Ghost:** pale blue-white, translucent, shadows glow. Used for wandering spirits and dead disciples who stay to watch.
- **Jade statue / bronze guardian:** a disciple's own layers in one material. Used for guardian automata built in someone's likeness, memorial statues and petrification curses.
- **Restless dead:** the organics layer removed and skin swapped to a grey-green ramp, with sunken eyes.
- **Qi deviation:** glowing red veins (an emission decoration) and burning-ember eyes.
- **Ink wash:** greyscale brush tones for **Chronicle scroll illustrations** at Season end, generated from the same parts.

**Our "organics" layer.** As in the talk, when a disciple is recoloured as a statue or ghost, we choose whether to keep the eyes, lips and mouth colour. Keeping them makes a statue look "possessed". Removing them makes a ghost look hollow.

---

## 6. Appearance driven by personality and state

This is where the sprite system meets the NPC mind design ([npc-minds.md](npc-minds.md)). The generator picks parts based on who the NPC is, and the sprite updates as their life changes.

**Generated from personality:**

| Personality | Visible cue |
|---|---|
| Vain | Neat robe, careful hair, a flower or charm, clean even after chores |
| Lazy | Robe askew, belt loose, sleeves rolled, often holding food |
| Proud | Upright idle posture, chin up |
| Timid | Hunched idle posture, holds things close to the chest |
| Pious | Prayer beads always in hand, shaved early |
| Mischievous | Sleeves bulging (hidden things), grin as the default mouth |
| Obsession | The signature accessory matches it: Xu Li wears a **small carved dragon charm** and her idle animation sometimes shows her looking at it |

**Posture and idle sets.** We can't afford separate animations for every personality, so we use a few **idle and walk variants** (upright, slouched, bouncy, sneaky, heavy) and assign them by traits. A walk cycle is one of the cheapest ways to give a character life.

### 6b. Yaoguai in disguise

There's a small chance each Season that one or more disciples is a **yaoguai**: a fox, snake, tiger or other spirit creature living in human form. (See Systems Map §15 for the gameplay.) Visually:

- **The human sprite is normal**, generated like everyone else's.
- **Tells** are small extra layers and palette effects that appear only sometimes: a tail-shaped shadow on the floor for one frame, eyes that catch the lantern light (a tiny emission flicker), fur on a sleeve, a reflection in the pond that shows the true form.
- Tells get **stronger** when the yaoguai is emotional, hungry, injured, drunk or near the Guardian Array, so watching for them is part of the detective game.
- **The true form** is built with the creature-part method from the talk (base beast, parts, palette, decorations), and blends from the human sprite in a reveal animation.

**Changes during the Season:**
- **Dirt and wear** build up from chores, fights and fire, and go away after bathing and washing robes. This makes the cleanliness need and the fire system visible.
- **Injuries** show as bandages, slings and crutches, and stay until healed. Permanent losses (a hand cut off in a duel) stay for the Season.
- **Rank changes** swap robe and sash colours, and ordination shaves the hair. Promotion is a visible event at the ceremony.
- **Emotion** changes eyebrows, mouth and emote bubbles live.
- **Weight and health** (optional later): long hunger slims the body by one step, and illness pales the skin ramp.

---

## 7. Animation

Every part has to be drawn for every frame of every animation in every direction, so **the animation list is the biggest cost**. Keep it tight.

**Directions (decided):** 4-way facing (down, up, left, right with left mirrored), so 3 drawn directions. Asymmetric parts such as a sword on one hip or an eyepatch need a mirrored-safe version or their own right-facing frames.

**First-pass animation set:**

| Group | Animations |
|---|---|
| Core | Idle (×5 posture variants, §6), walk (×5), run |
| Chores | Sweep, dust, carry (bucket, firewood, bundle), chop, stir pot |
| Body | Sit and eat, kneel and pray, meditate, sleep, bathe, crouch and crawl (for smoke) |
| Social | Talk gesture, bow, laugh, cry, point, hand over item |
| Martial | Stance, strike, kick, block, hit, fall, Down, get up |
| Sneaking | Sneak walk, pick lock, reach into chest |

**Cost savers taken from the talk:**
- **Shared body shapes** mean robes and held items are drawn 6 times (once per body), not per disciple.
- Many chore animations reuse a "two hands forward" upper body and only change the held item.
- Faces are **separate from the head** and only have a few frames (blink, talk, emotion), so they don't need redrawing for every body animation.

---

## 8. Portraits (procedural)

Because the sprites are small, the **portrait is where faces live**. It appears in dialogue and in the **click-to-inspect panel** (Systems Map §24).

- **Size:** about 96×96 px (to be confirmed), head and shoulders.
- **Built from its own part set**, mirroring the sprite's choices so they always match. Each sprite option links to a portrait option: the same hair, accessory, robe colour, scars and injuries. Portrait parts include face shape, eyes, brows, nose, mouth, ears, age lines, moles, scars, freckles, facial hair, hair front and back, headwear, collar, signature accessory, bandages, dirt and soot.
- **Same grey-index palettes** as the sprite, so one generation pass colours both.
- **Emotion sets:** neutral, happy, angry, sad, scared, smug, shocked, sleepy and sick. Eyes, brows and mouth are swapped live from the emotion system.
- **Live state shows:** a black eye after a fight, soot after the fire, a fresh shave after ordination, and grey hair creeping in on an Elder over many Seasons.
- **Yaoguai tells** (§6b) are drawn into the portrait at low strength: an ear point, a slit pupil in one emotion frame. A sharp-eyed player can spot them.

The **Disciple Register** (npc-minds.md §10) uses these portraits, and the Chronicle uses them in the ink-wash palette.

---

## 9. Small-scale versions

Following the talk's small statue sprites, scaled down since our people are already small (about 12×16 px):
- **Carved figurines** made by NPCs (from the "carve a figure" action) show a tiny, single-material version of the subject. A disciple carving their crush is a visible clue.
- **Memorial tablets and shrine statues** for the dead, generated in stone or wood palettes.
- **Map and register icons**.

---

## 10. Other things to build the same way

The same method of base shapes, part layers, palettes and decorations covers:
- **Buildings:** procedural temples (Systems Map §22) built from roof, wall, pillar, door and decoration kits, with palette and wear variation (soot, moss, snow, damage).
- **Relics and spirit beasts:** the dragon treasure, anomalies and mountain beasts are the closest match to the talk's forgotten beasts, using base creature, parts, palette, organics and decorations.
- **Items:** material palettes for every bowl, sword and token. **Ownership marks** on belongings (Systems Map §14) are small decoration layers.

---

## 11. Pipeline

1. **Draw in Aseprite**, one layer per part, all in the grey index palette, all on a shared canvas with a fixed pivot.
2. **Export** each part as a sprite sheet with an index map and a normal map, and an emission mask where needed.
3. **Assemble at runtime.** For performance, **bake each disciple to a single atlas when they're generated**, and re-bake when their appearance changes (rank, injury, haircut). Dirt, emotion, emotes and emission stay as live overlays.
4. **Render** as sprites in a 3D scene with the palette and lighting shader. Godot's Sprite3D with a custom shader, or Unity's 2D sprites with lit materials, can both do this.
5. **Test with a "turkey test"** (the talk's name for it): generate 50 disciples, light them with a single lantern at night, and check they read as distinct people.

---

## 12. Build order

1. **One body, one robe, three hairstyles, two faces**, a walk and an idle in 4 directions, with normal maps, the palette shader and lighting, in a lit test scene. This proves the pipeline.
2. Add all 6 bodies, the robe set, and rank and hall palettes.
3. Add face parts and emotion frames, plus portraits.
4. Add the wear and tear layers and live dirt.
5. Add injuries, signature accessories and posture variants.
6. Add the rule-breaking palettes (ghost, statue, restless dead, qi deviation, ink wash).
7. Expand the animation list as gameplay needs it.

---

## 13. Open questions

- ~~Sprite size and direction count~~ Decided: 24–32 × 32–48 px, 4 directions.
- ~~Gender~~ Decided: mixed, with a small chance of yaoguai.
- ~~Haircuts~~ Decided: new disciples keep their own hair until they are formally ordained as monks or nuns. The head-shaving ceremony is a visible promotion moment.
- **Who draws the parts?** This system needs consistent hand-drawn parts. It's a good fit for one dedicated pixel artist, or for a strict style guide if several people draw.
