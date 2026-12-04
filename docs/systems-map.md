# Systems Map: From Station Shift to Temple Season

*Design doc section. Inspiration: the interlocking systems of Space Station 14 (SS14) and the simulation depth of Dwarf Fortress (DF). Only mechanics are borrowed; every name, role, place and piece of content below is original to this game. The one-line pitch: Dwarf Fortress meets Space Station 14, as HD-2D Chinese temple life.*

---

## 0. How to read this section

Each system below has three parts:

- **What SS14 does** — the mechanic in plain terms, so we know what we are translating.
- **Temple version** — what it becomes in our wuxia temple.
- **Hooks** — which other systems it feeds or depends on. The hooks are the point: SS14 feels alive because a broken pipe becomes a fire becomes a medical rush becomes a security investigation. We want the same chain reactions, with brooms and incense instead of wrenches and plasma.

**Working assumption:** this is a single-player life sim. Every role the player doesn't take is filled by an NPC with a schedule, needs, opinions and grudges. NPCs follow the same rules as the player (they get hungry, they steal, they gossip, they can die). Both the temple and its people are procedurally generated each Season (see §22 and §23). Multiplayer is out of scope unless we decide otherwise.

---

## 1. The Round: one **Season** at the temple

**What SS14 does.** A shift is a self-contained session (roughly an hour or two). Crew arrive, work, things go wrong, and eventually an evacuation is called. The shift ends when the escape shuttle leaves or the station is destroyed. A summary screen then shows who survived, who escaped and which secret objectives succeeded.

**Temple version.** A play session is one **Season**: you arrive at the mountain gate as someone new, live there for a span of in-game days, and the Season always ends. There are two kinds of ending:

| Ending | Trigger | What it feels like |
|---|---|---|
| **Descent** (escape) | The Elders ring the Great Bell for the Season's close (the yearly rite, a summons from the capital, or the Abbot's death). Everyone who reaches the mountain gate before the final bell "descends the mountain". | A good-ish ending. Your rank, relationships and deeds are written in the Chronicle. |
| **Ruin** (destruction) | The temple burns, the guardian seal breaks, a rival sect overruns the gate, plague empties the halls, or the sect splits in a civil war. | A dramatic ending. The Chronicle records the cause and who was to blame. |

- **Calling the end.** As in SS14, the end can be called early. The Abbot can order an evacuation. If the Abbot is dead or disgraced, the Elders vote. Once the bell starts ringing, a countdown begins (for example, until the incense stick in the Great Hall burns out). People scramble to settle scores, grab belongings, or flee.
- **Late arrival.** If the player dies, they can choose **Arrive at the Gate** and start again mid-Season as a new outer disciple. This is SS14's late-join.
- **The Chronicle** (end summary). It is a scroll listing every life lived that Season: who descended, who died and how, which secret goals succeeded, who stole what. It is written in our deliberately broken translation tone.

**Hooks:** Every system below can push the Season toward Ruin. The game is about living normally while those pressures build in the background.

---

## 2. Roles and Departments → **Halls and Ranks**

**What SS14 does.** Crew pick a job at the start. Jobs sit in departments (command, security, engineering, medical, science, cargo, service, plus unassigned passengers). Each job has gear, access and expected duties, but nobody is forced to do their job.

**Temple version.** You choose a **station in life** when the Season begins. Halls are departments; rank works like seniority and access.

| Temple Hall | Roles (low → high) | Daily work | Like SS14's... |
|---|---|---|---|
| **Abbot's Pavilion** | Abbot, Prior (steward of affairs) | Rule the temple, judge major cases, call the Season's end | Command |
| **Hall of Discipline** | Gate watchers, staff wardens, the Investigator, Discipline Elder | Patrol, arrest, gather evidence, guard the Reflection Cave (jail) | Security |
| **Hall of Works** | Carpenter, roof tiler, lamp tender, well keeper, Master of Works | Repair, build, keep lamps and water and firewood running, maintain the guardian seal | Engineering and Atmos |
| **Hall of Healing** | Herb grinder, physician, bone setter, Pill Master (alchemy furnace), Head Physician | Treat wounds, refine pills and poisons | Medical and Chemistry |
| **Scripture Pavilion** | Copyist, archivist, relic keeper, Pavilion Elder | Study manuals, unlock techniques, guard the Forbidden Shelf, study relics | Science and Research |
| **Mountain Gate Office** | Porter, forager, gatekeeper, Quartermaster | Bring supplies up the mountain, trade with merchants, receive pilgrims, go on expeditions | Cargo and Salvage |
| **Refectory and Gardens** | Cook, tea server, gardener, incense keeper, drum and bell ringer | Feed everyone, grow herbs and vegetables, tend the Buddha hall, keep time | Service |
| **No hall** | **Outer disciple** | Sweep, dust, carry water, whatever an elder tells you | The unassigned passenger |

- **The default start is Outer Disciple**, as the person described: dusting first, then training, then inner cultivation. This is our SS14 assistant: no access and no duties, which also means total freedom.
- **Rank** (Outer → Inner → Core → Elder) is earned within or across Seasons (see §17). Rank gates access and techniques.
- **Unusual roles** keep the flavour SS14 gets from its oddball jobs: the **Wandering Drunk Master** (lives in the woodshed, teaches strange things if you bring wine), the **Vow-of-Silence Monk** (communicates only through gestures and chalk), and the **Debt Collector's Son** (sent here as punishment, hates everyone).

**Hooks:** Halls need supplies from the Gate Office (§11), power their work with lamp oil, water and firewood (§5), and get hurt by fights (§7) and fires (§4). Each Hall Elder is a relationship target (§13) and a possible antagonist target (§15).

---

## 3. Access and ID → **Waist Tokens and Robe Colours**

**What SS14 does.** ID cards carry access levels. Doors check them. Cards can be stolen, copied, or have access added by the head of personnel. Doors can also be hacked by cutting wires.

**Temple version.**
- Each disciple wears a **jade or wood waist token** that names their hall and rank. Locked doors (the Forbidden Shelf, the treasury, the Abbot's quarters, the herb store) check the token.
- **Robe colour** is a visible access signal. NPCs react when someone in grey outer robes walks into the Inner Court ("Outer brother is lost? Is very far from broom.").
- **Lock picking** replaces wire hacking. Locks are physical. You can pick them with a hairpin minigame, force them (noisy, leaves damage, see §9), or bribe the key holder.
- **Stolen tokens** work until the owner reports them, and then the Discipline Hall voids them.

**Hooks:** Theft (§14), the Discipline Hall (§12), and antagonist objectives (§15).

---

## 4. Atmospherics → **Smoke, Fire and Temperature**

**What SS14 does.** Every tile simulates gas: pressure, temperature and mix. Breaches vent rooms to space. Fires spread through flammable gas. Engineers manage pipes, scrubbers and vents. It is the backbone of most disasters.

**Temple version.** We skip a full air simulation. The only thing simulated per tile is **smoke**, and it has to be realistic, dangerous and something the temple has to manage.

**Smoke behaviour.**
- **Sources:** fires, kitchen stoves, the alchemy furnace, winter braziers, incense, firecrackers, and burning lamp oil (which makes thick black smoke).
- **It rises and pools.** Smoke collects under roofs and fills a room from the ceiling down. Crouching or crawling keeps you under it for a while, as in a real fire.
- **It spreads through openings.** Open doors, torn paper screens, broken walls and gaps under roof tiles let it into the next room. Closed doors slow it.
- **It only leaves through vents.** Smoke goes away through **chimneys, smoke holes, roof vents, windows and open doors to the outside**, and only slowly through cracks. A sealed room fills up and stays full.
- **Wind** outdoors clears courtyards quickly, and in a strong wind can push smoke back down a chimney.

**Why it's dangerous.**

| Smoke density | Effect |
|---|---|
| Light haze | Lower visibility, coughing, slight mood drop. Thieves love it. |
| Thick | Hard to see past a few tiles, stamina drains, breath damage starts (§6) |
| Choking | Fast breath damage, people go Down in under a minute, rescuers need a wet cloth over their face |

Smoke kills before fire reaches you, as in real fires. Most deaths in a hall fire should come from smoke, not flames.

**Chimneys and venting are a maintenance system.**
- Every stove, furnace and brazier needs a working **flue**. Without one, a room gradually fills with smoke during ordinary use, so cooking in the kitchen becomes dangerous.
- **Flues get blocked by soot** over time, and by bird nests, snow or a fallen tile. The lamp tender or the Hall of Works has to **sweep chimneys** (another rising-from-the-bottom chore).
- **A blocked flue in winter** is a quiet killer. Someone lights a brazier in a closed dormitory, and by morning everyone is sick or Down. This is a good accident, and a good murder method for antagonists (§15).
- **Soot buildup can catch fire** in the chimney itself and spread to the roof.
- In an emergency you **vent** a room by opening windows and doors, smashing a paper screen, or pulling tiles off the roof. This clears smoke but feeds a fire more air, so it is a real decision.

**Fire.** The temple is wood, paper, cloth and lamp oil. Fire spreads tile to tile through flammable objects and walls, faster with wind. Firefighting means bucket lines from the well, cutting firebreaks and closing doors. A lamp knocked over in a night-time fight can burn down a hall.

**What we're not simulating per tile.** There is no gas mix or pressure. **Temperature** is simulated per *room*, not per tile (see §4b). **Scent** is a tag on people and objects, not a gas (§14 uses it for clues). **Qi density** is a fixed property of each room set by its layout and the Array (§5), not something that flows.

### 4b. Temperature (RimWorld-style, room-based)

*Replaces the earlier "cold is an on/off room flag". Like RimWorld, temperature belongs to rooms, not tiles, which keeps it cheap and readable.*

**Outdoor temperature** comes from the Season's climate (mountain sites are cold), the time of day (cold nights, warm afternoons) and the weather (snowstorm, heat wave, rain). It is shown next to the clock (§25a).

**Each enclosed room has one temperature** that drifts toward a target, based on:
- **Heat sources:** braziers, kitchen stoves, the alchemy furnace, **heated brick beds** in the dormitories (fed from a firebox outside the room), fires (§4), and **body heat** when a room is crowded (a packed hall during a ceremony warms up).
- **Cool sources:** an ice cellar, a cold spring room, open windows in winter, shade and stone in summer.
- **Leaks to outside:** open doors, open windows, torn paper screens, broken walls and holes in the roof (§9) all pull the room toward the outdoor temperature. Better construction (thick earth walls, paper screens backed with padding, tight doors) leaks less. A room with a broken wall is effectively outdoors.
- **Room size:** big halls take longer to heat and cool than small cells.

**Heat and smoke trade off.** Every heat source except the heated beds makes smoke (§4). A brazier in a closed winter dormitory keeps people warm and slowly poisons them unless the room is vented, and venting lets the heat out. That trade-off is the core of winter.

**Bodies.** Every person has a **comfortable range**, shifted by:
- **Clothing:** summer robe, standard robe, padded winter robe, straw rain cape, fur-lined vest (contraband for a vegetarian temple?), straw hat, foot wrappings. Clothes are visible on the sprite (disciple-sprites.md §3), and NPCs change for the weather.
- **Traits and origin:** northerners handle cold better, southerners handle heat better. Some NPCs are just always cold.
- **Cultivation:** inner-fire and cold-body techniques (§10) widen the range, which is a visible perk of training.
- **Yaoguai nature:** a snake spirit hates cold, a fox spirit doesn't mind it (a possible tell).
- **Food and drink:** ginger soup and hot tea warm you for a while; wine warms you, misleadingly.

**Effects of being out of range** come in stages, as in RimWorld:

| Stage | Cold | Heat |
|---|---|---|
| Uncomfortable | Mood drop, shivering animation, slower work | Mood drop, sweating, thirst rises faster |
| Bad | Stamina drain, clumsy hands (dropped items, failed crafts), sick risk | Stamina drain, dizziness |
| Dangerous | **Hypothermia**: frostbite risk to fingers and toes (could become permanent losses, §6), collapse | **Heatstroke**: collapse |
| Deadly | Death if left outside or in an unheated room | Death |

**Temperature touches other systems.**
- **Food storage:** food spoils faster when warm. The ice cellar keeps it fresh, and a fire near the granary ruins it.
- **Gardens:** plants have growing ranges. Frost kills crops; a greenhouse or warm courtyard extends the season.
- **Alchemy:** some recipes need a cold room or a specific furnace heat (§7).
- **Social behaviour:** in winter, NPCs crowd into the few warm rooms. Who gets the spot by the stove is a status question, and crowding means more gossip, more friendships and more fights.
- **Theft and crime:** a thief might steal firewood or someone's padded robe. Leaving someone locked outside on a winter night is a serious crime (§12).
- **Events:** a snowstorm during a ceremony (§25) means a short ceremony and a crowd of cold, grumpy disciples.

**What the player sees:** a temperature readout for the room you're in next to the clock, a frost or heat-shimmer overlay at the screen edges when it's extreme, character shivering and sweating animations, and a "cold" or "hot" status in the inspect panel (§24c).

**Hooks:** Smoke and fire damage bodies (§6, §7), buildings (§9) and belongings (§14), can start Ruin (§1) and cause panic (§23). Chimneys need firewood users to cooperate with the Hall of Works (§5). Smoke helps thieves and assassins (§14, §15). Qi density feeds cultivation (§10).

---

## 5. Power Grid → **Lamp Oil, Water, Firewood and the Guardian Array**

**What SS14 does.** A power network of generators, high and low voltage lines and substations. An engine has to be started and kept stable. Some engines are dangerous containment setups that destroy the station if they escape. Power cuts disable doors, lights and machines.

**Temple version.** Three everyday utilities and one dangerous one:

1. **Lamp oil.** Lanterns burn down and someone has to refill them. Unlit corridors at night are where theft and ambushes happen.
2. **Water.** Carried from the well or spring to the kitchen, the bathhouse, the herb garden and fire barrels. If the well is fouled or frozen, everything downstream suffers.
3. **Firewood.** The kitchen, the alchemy furnace and the winter braziers all burn it. Chopping wood is a classic disciple chore and also trains you.
4. **The Guardian Array** (our version of the dangerous engine). Under the temple, a **sealing formation powered by spirit stones** holds something old: a sleeping beast, a buried demon, a flooded dragon vein. Its nodes are scattered around the grounds (the bell tower, the well, the Buddha statue, the back cliff). Each node slowly loses charge and needs offerings, stone replacement and correct inscriptions.
   - If it is well kept, high qi flows through the whole temple.
   - If it is neglected, tremors, nightmares, strange animals and qi deviation become more common.
   - If it is broken by neglect or sabotage, the thing escapes. That is a Ruin ending.
   - **How it works in the build** (scripts/guardian_array.gd). Each Season the temple seals one buried threat, picked at random: a sleeping Calamity Beast, a buried demon general, a flooded dragon vein, or the First Abbot's restless shadow. **Four stone nodes** hold the seal: the Hall Node in front of the Hall's steps, plus three more spread over the courtyard. Every node loses about 11% of its charge a day. It drains faster with a scratched inscription, and twice as fast if the stone is cracked. The Hall of Works tends the nodes with offerings, fresh spirit stones and re-inked inscriptions. The seal's strength is half the average node and half the weakest node, because a seal is only as good as its weakest point.
   - **Failure stages.** *Steady* above 0.5. *Uneasy* below 0.5: tremors shake the mountain. *Failing* below 0.25: an URGENT notice goes on the board. The seal **breaks** when any node has sat dark for 6 hours or the whole seal falls below 0.08. Then the sealed thing rises, and the Season ends in **Ruin**.
   - **Who attacks it.** A Planted Disciple chips a stone at night. Black Banner raiders sometimes make a node their target instead of the altar and chip at the strongest one while they hold it. **Raiders only chip when left alone:** a raider with a defender in reach is busy fighting and leaves the stone alone, and a raider who is beaten (under a quarter of their strength) breaks off and runs.
   - **Where the nodes may stand (placement rules).** The nodes are solid, so a placement checker scans the finished temple (after trees, props and kitchen jars) and only accepts a spot that passes these questions. Otherwise it moves the node to the nearest spot that does:
     1. Does it block an entrance? It must be more than 2 tiles from any door and clear of the gates.
     2. Does it block a path? It must be off the worn paths, and every door, bed, seat and key spot must still be reachable once the stone stands there.
     3. Is it spaced from the other nodes? At least 8 tiles apart, or 4 when the temple is cramped.
     4. Can it be seen from the top-down view? It must be open courtyard ground. It can't be inside a building, in the two rows a raised roof hides behind it, under a gate, or on the plot kept for the Medicine Hall.

     The checker lives in temple_map.gd (`placement_problem` and `find_placement`), so other solid things placed later can use it too.
   - **Open question (the user's stance).** It's not settled that every temple should have a dark secret under the stones. For now it stays, because the Array is the temple's main fail condition. Other fail conditions may be designed later, and the Array could become one choice among them rather than a fixture of every temple.

**Hooks:** The Hall of Works owns all of this. Saboteurs (§15) target the Array. Lamp oil links to fire (§4). Water links to gardening (§8) and firefighting. Firewood links to cooking (§8) and alchemy (§7).

---

## 6. Damage and Health → **Body, Meridians and Qi**

**What SS14 does.** Typed damage (blunt, slash, pierce, heat, cold, poison, suffocation and others), a critical state where you are down but alive, and death. Each damage type needs a different treatment.

**Temple version.**

| Damage | Sources | Treated by |
|---|---|---|
| **Bruise** | Fists, staves, falls | Rest, liniment, bone setting |
| **Cut** | Blades, broken pottery | Bandage, stitching, wound powder |
| **Burn** | Fire, palm techniques, the furnace | Burn salve, cool water |
| **Chill** | Winter, cold techniques | Warmth, ginger soup |
| **Poison** | Food, darts, incense, snakes | Antidote pills (you have to know which poison) |
| **Internal injury** | Qi strikes, failed breakthroughs | Acupuncture, a senior pushing qi into you, rare pills |
| **Breath** | Smoke, drowning, choking | Fresh air, someone dragging you out |

- **Down** (critical state). You collapse but are alive, and you bleed out slowly unless someone helps. Others can carry you, rob you or finish you.
- **Death** is permanent for that life. You can watch as a **wandering spirit** (ghost view) or **Arrive at the Gate** as someone new (§1).
- **Meridians** are a second health bar that only matters for cultivation. They are damaged by internal injury and by **qi deviation** (§10).

**Hooks:** Fights (§12, §15), fire (§4), food poisoning (§8), cultivation risk (§10) and medicine (§7).

---

## 7. Medical and Chemistry → **Hall of Healing and the Pill Furnace**

**What SS14 does.** Doctors diagnose with scanners and treat with chemicals, kits and surgery. Chemists mix reagents with precise ratios and temperatures to make medicines, poisons and explosives. The recipe space is large, and it is also where a lot of antagonist mischief comes from.

**Temple version.**
- **Diagnosis by pulse reading.** Our health scanner is a short minigame: feel the pulse and read which damage types are present. Higher medical skill shows more detail. Low skill gives poorly translated guesses ("Pulse is say: maybe tired, maybe dying.").
- **Treatment:** bandaging, bone setting, acupuncture (a needle placement minigame that heals internal injury), and decoctions brewed from herbs.
- **The Pill Furnace** replaces chemistry. Ingredients from the herb garden, the forage and the market go in, then you control **fire level** and **timing**. The result is a pill with a grade (cracked, plain, good, flawless) and an effect.
  - **Recipes are hidden.** They are found in manuals (§10), learned from elders, or discovered by experiment.
  - **Dual use, as in SS14.** The same furnace makes healing pills, cultivation pills, **poisons**, sleeping powder (for thieves), and with sulphur and saltpetre, **firecrackers and black powder**. A careless or malicious alchemist can blow up the Hall of Healing.
- **The morgue** becomes the **Hall of Rest.** Bodies are laid out and prayed over. An unburied body starts to smell (a scent tag nearby NPCs notice) and, if the Array is weak, may not stay down (§15, the restless dead).

**Hooks:** Gardens (§8), the Gate Office for rare ingredients (§11), the Scripture Pavilion for recipes (§10), antagonists for poison and explosives (§15) and the Discipline Hall (an investigation can test residue to identify a poison).

---

## 8. Service: Food, Garden and Incense → **Refectory, Gardens and Buddha Hall**

**What SS14 does.** Hunger and thirst, cooks making food from ingredients, botanists growing and mutating plants, bartenders, and a chaplain. These are low-stakes jobs that keep everyone running, and they are full of sabotage opportunities.

**Temple version.**

**Needs.** Hunger, thirst, **fatigue** (sleep is a real need, so night is when you're vulnerable) and **cleanliness** (bathhouse; being dirty lowers how others see you).

**The Refectory.**
- Meals are served at fixed times (morning gong, noon, evening). **Where you sit matters**, as the person described. Sitting next to someone and finishing the meal together raises your relationship a little. Sitting with an Elder raises respect but is nerve-racking (you may spill). Sitting alone is restful but isolating.
- The cook's quality decides the buffs ("Very nourish congee: +stamina until noon").
- The kitchen is the easiest place to **poison** someone (§15).
- **Contraband:** meat and wine smuggled into a vegetarian temple. A hidden wine jar in the woodshed is both a social currency and a precept violation (§12).

**The Gardens.**
- Plant, water, weed and protect from pests and birds. Crops include vegetables for the kitchen, herbs for the furnace and tea for the tea room.
- **Cross-pollination** (our version of SS14's plant mutation): growing spirit herbs near each other has a small chance of producing new strains. A rare strain is worth stealing.

**The Buddha Hall and morning prayer** (the person's idea, built in here).
- Praying at dawn before the statue grants **Fortune** for the day. Fortune works quietly: whenever the game rolls a random number for you, the favourable range is wider. The incense keeper's work (fresh incense, clean altar) makes prayer stronger for everyone.
- Fortune stacks with good deeds and drops when you break precepts. It is never shown as a number, only through hints ("Today the Buddha's eyes are look at you specially.").
- The **incense keeper** role maintains this. Incense burning in the Buddha hall gives a calm buff to anyone inside, but it is also a smoke source (§4), so the hall's roof vents have to stay clear.

**Hooks:** The Gate Office brings supplies (§11), water and firewood (§5), relationships (§13), poisoning and contraband (§12, §15) and the Fortune modifier on every roll in the game.

---

## 9. Destructible Environment and Construction → **Breakable Temple**

**What SS14 does.** Every wall, floor, window and object can be damaged, dismantled, rebuilt or blown apart. The station visibly falls apart over a bad shift, and engineers rebuild it.

**Temple version.**
- Everything is tile-based and breakable: paper screens tear, wooden pillars crack, roof tiles fall, stone lanterns topple, and walls can be broken by heavy techniques or explosions.
- **Wuxia fights wreck rooms.** A duel in the refectory leaves smashed tables, scattered bowls, a hole in a screen, and possibly a knocked-over lamp that starts a fire (§4). The mess persists until someone fixes it. **That is the dusting and sweeping job's reason to exist.**
- **Dust and dirt** build up on floors. They are a cleanliness chore and also an **evidence layer**: footprints show up in dust (§14).
- **The Hall of Works rebuilds**: carpentry, re-tiling and replastering, using materials from the Gate Office.
- **Player construction** stays modest: furniture, shelves, locks on your own chest, a hidden floor compartment, traps (a bell on a string, a bucket over a door).

**Hooks:** Fire (§4), fights (§6, §12), evidence (§14), supplies (§11), Ruin endings (§1).

---

## 10. Research and Science → **Scripture Pavilion and Cultivation**

**What SS14 does.** Scientists produce research points to unlock a tech tree that gives every department better tools. They study unknown artifacts and anomalies that can be useful or catastrophic. Robotics builds cyborgs bound by laws.

**Temple version.**

**Manuals and the technique tree.**
- The Scripture Pavilion holds manuals, organised as a technique tree: movement (light-body steps), striking (palm, fist, staff), internal (breathing, meridian opening), utility (pulse reading, alchemy, calligraphy).
- You **study** a manual (time plus comprehension). How fast you learn depends on qi density (§4), fatigue (§8), Fortune, and whether a master guides you.
- **Copying manuals** is the copyist's job. More copies means the whole temple learns faster (like a shared research pool). A manual stolen or burned is a loss for everyone.
- **The Forbidden Shelf** holds powerful and dangerous techniques. It is locked by rank (§3) and is the most common antagonist objective (§15).

**Inner cultivation** (the person's "advanced inner key type training").
- Progression goes: chores build basic body stats (sweeping trains stance, carrying water trains strength, chopping wood trains striking). Then come forms and sparring. Then **meditation and meridian opening**.
- **Breakthroughs** are risky rolls, influenced by Fortune, pills, the room's qi and your mood. Failure means **qi deviation**: internal injury, wild behaviour, or in extreme cases a rampage that endangers others. This is our version of a dangerous experiment.

**Relics and anomalies.**
- Foragers (§11) bring back **relics** from ruined shrines and caves: a bronze mirror, a cracked bell, a sword that hums. The relic keeper studies them by trying different stimuli (incense, blood, moonlight, sound) to discover their effect, which may be a blessing or a curse.
- **Spirit anomalies** appear on the grounds as random events (§16): a pool that ages anything put in it, a tree that whispers, a patch of floor where gravity forgets itself. Contain them with talismans, study them for qi, or ignore them until they spread.

**Wooden guardians** (instead of robotics).
- The Hall of Works and the Pavilion can build **wooden training automata** for sparring and **bronze guardians** for gates. Each guardian is inscribed with **Precepts** (laws) such as "Protect the Abbot" and "Strike none who wear the robe". Saboteurs can re-carve the inscription.

**Hooks:** Qi density (§4), the Array (§5), the furnace (§7), the Gate Office (§11), access (§3), antagonists (§15) and rank (§17).

---

## 11. Cargo, Economy and Salvage → **Mountain Gate Office**

**What SS14 does.** Cargo spends station money to order supplies, earns money by selling goods and fulfilling bounties, and sends salvage crews out to dangerous wrecks for loot.

**Temple version.**
- **Merit and silver.** The temple's income comes from pilgrim donations, sold pills and crafts, and patron gifts. Individuals have personal **merit** (earned by chores and deeds, spent on privileges, food and lessons) and a small purse of **coin** (gifts from family, gambling and theft).
- **Ordering** works by sending porters down the mountain with a list. Goods arrive days later, if the porter isn't robbed, delayed by weather, or doesn't keep the change.
- **Requests from below** (our bounties): the village wants a healer, a magistrate wants a talisman, a merchant wants a rare herb. Completing them brings silver and reputation.
- **Foraging expeditions** (our salvage): small groups go out to the wild mountain, ruined shrines and bandit camps. There is danger, loot and relics (§10). People sometimes don't come back.
- **Pilgrims and visitors** pass through the gate: donors, spies, sick villagers, a challenger looking for a fight.

**Hooks:** It feeds every hall. The road is a target for bandits and rival sects (§15). Weather and landslides (§16) cut the temple off.

---

## 12. Security and Law → **Precepts and the Hall of Discipline**

**What SS14 does.** A written legal code with tiers of crime and fixed sentences. Security officers patrol, arrest and jail people. A detective investigates with fingerprints, fibres and forensic tools. Criminal records track wanted status. Some cases go to trial. Security can abuse power, and that is part of the drama.

**Temple version.**

**The Temple Precepts** (written, posted on the Discipline Hall wall, badly translated).

| Tier | Examples | Usual punishment |
|---|---|---|
| **Minor fault** | Talking in meditation, being late to morning bell, running in the halls, being dirty | Kneel in the courtyard, an extra chore |
| **Serious fault** | Theft, brawling, drinking, eating meat, entering a forbidden area, lying to an elder | Confinement in the **Reflection Cave** for some hours, losing merit, a public reprimand |
| **Grave fault** | Assault with weapons or techniques, stealing manuals, poisoning, sabotaging the Array | Long confinement, demotion in rank, **expulsion** |
| **Unforgivable** | Murder, forbidden arts, betraying the sect | **Crippling of cultivation** or execution, decided by the Abbot |

**How the process works.**
1. **Report.** Anyone can report a wrongdoing to a staff warden or the Investigator. Reporting without evidence is allowed but risky. If the accused is cleared, *you* lose face (§13), and they now have a grudge.
2. **Investigation.** The Investigator gathers evidence (§14), questions witnesses and searches belongings. A search needs the Discipline Elder's permission unless someone is caught in the act.
3. **The Ledger of Faults** (criminal records) lists each disciple's status: clean, suspected, wanted, confined, expelled.
4. **Judgment.** Minor cases are handled by the wardens. Serious and grave cases go to a hearing in front of an Elder. Unforgivable cases go to the Abbot. NPC judges are biased by their relationships, so it matters who likes whom.
5. **Corruption.** Wardens can be bribed, Elders play favourites, and the Investigator might be the real thief. The law can fail, as in SS14.

**Hooks:** Theft (§14), relationships (§13), antagonists (§15), access (§3) and rank (§17).

---

## 13. Relationships, Face and Mood → **The Social Web**

*SS14 has no formal relationship system. Its social drama comes from players. Since our NPCs need to carry that drama, this is the one system we add rather than translate, and it ties everything else together.*

Each NPC tracks, toward the player and toward every other NPC:

| Axis | Goes up from | Goes down from |
|---|---|---|
| **Affection** | Sharing meals, helping with chores, gifts, sparring respectfully | Insults, ignoring them, beating them badly in public |
| **Respect** | Skill, rank, fair judgment, keeping your word | Losing face, breaking precepts openly, cowardice |
| **Grudge** | Being wronged, outshone, falsely accused, losing face because of you | Apology, a returned favour, getting even, time |

- **Face** is a public reputation score that anyone can raise or lower in front of witnesses. Losing face in front of many people creates grudges quickly.
- **Jealousy** is automatic: if you rise in rank, win a duel or get praised by an Elder, people below you who already dislike you may gain a grudge.
- **Grudges cause actions** (the person's request). As a grudge grows, the NPC goes through steps: cold shoulder, then gossip, then sabotaging your chores, then **stealing from you**, then framing you, and in rare cases attacking you or poisoning you. Which step they choose depends on their personality (petty, proud, cowardly or ruthless).
- **Bonds:** sworn siblings, master and disciple, rivals who respect each other, and secret romance (a precept violation).
- **Gossip** moves between NPCs who eat, sleep or work near each other. What people know about you spreads.
- **Mood** (our stand-in for SS14's mood system): good meals, a clean room, prayer, friends and a good night's sleep raise it. Cold, hunger, insults and theft lower it. Mood affects training speed and breakthrough success.

**Hooks:** Everything. Breakfast seating (§8), justice bias (§12), theft motive (§14), antagonist recruitment (§15).

---

## 14. Theft and Belongings → **"Who Took My Bowl?"**

*The person's most specific request, built as a full loop using SS14's stealth, pickpocketing and forensics.*

**Belongings.** Every item has an **owner**. Good items carry a **mark** (a family seal, a name brushed on the bottom of a bowl, a distinctive tassel). Personal items are kept in your **chest** (lockable), on your **person** (sleeves, waist pouch), or hidden somewhere.

**How thieves operate.**
- An NPC with a grudge, greed or an antagonist objective (§15) picks a target item.
- They watch your **schedule**. If you are at morning prayer, training in the yard or asleep, they make their move.
- **Methods:** sneaking into your room when it's empty, picking your chest lock (§3), lifting from your sleeve in a crowd (pickpocketing), stealing while you sleep (risky, you might wake), or swapping the item with a fake.
- Afterwards they hide it (under their mattress, buried in the garden, in a hollow pillar), sell it to a merchant at the gate (§11), or use it openly if they are bold.

**How you find out.**
- You notice it's gone. The game never tells you directly unless you check ("Your chest is feel lighter than heart.").
- **Clues:**
  - **Footprints in dust** (§9). Size, sandal type, and where they lead. Your dusting chore becomes detective work.
  - **Scent** (§4). The thief smelled of kitchen smoke, incense, wine or horse.
  - **Disturbance.** Scratches on a lock, a moved object, a torn thread caught on the door.
  - **Witnesses.** Someone was awake, someone saw a lantern moving, and gossip (§13) carries it.
  - **The item itself.** If you see it later, your mark proves it's yours.
- **Traps** you set yourself: a thread across the door, a bell, flour on the floor, or pretending to sleep.

**What you do about it.**
1. **Confront them privately.** They may return it, deny it or fight. Pressing an innocent person costs face.
2. **Report to the Discipline Hall** (§12). Evidence makes the case stick. Without it, it's your word against theirs, and the judge's opinion of each of you matters.
3. **Steal it back.** Now *you* are the thief, and they may report you.
4. **Catch them in the act.** Wait in hiding. Catching someone red-handed skips the trial for minor cases.
5. **Let it go.** Losing doesn't end the story: grudges decay, and mercy can raise Respect.

**Hooks:** Relationships (§13), law (§12), access (§3), destruction and dust (§9), environment (§4), economy (§11).

---

## 15. Antagonists → **Hidden Hearts**

**What SS14 does.** Each round, some players are secretly made antagonists with objectives: traitors with hidden tool shops and goals like stealing or killing; raiding teams that try to destroy the station; revolutionaries who convert crew to overthrow command; outbreaks that turn crew into monsters; lone infiltrators; and monsters from outside. Nobody knows who is who.

**Temple version.** At the start of a Season (and sometimes in the middle), some NPCs and optionally the player get a **hidden heart**: a secret allegiance and goals. The player can choose to be one, be randomly assigned one, or opt out.

| Temple antagonist | Like SS14's... | Goals and methods |
|---|---|---|
| **Planted Disciple** (spy from a rival sect) | Traitor | Two or three goals such as: steal a manual from the Forbidden Shelf, poison an Elder, break an Array node, get a specific disciple expelled. Has a **contact in the village** who sells special tools (sleeping incense, lock picks, disguises, a fake waist token) for silver. |
| **Raid of the Black Banner Sect** (invented sect, name to be decided) | Assault team | A late-Season attack: a group storms the gate or climbs the back cliff to seize the treasury or destroy the Array. The whole temple has to defend itself. |
| **The Schism** | Revolution | A charismatic Elder decides the Abbot has strayed and recruits disciples one by one with secret talks and favours. If the faction grows big enough, there is open revolt. It ends in a new Abbot, a crushed rebellion, or Ruin. |
| **The Restless Dead** | Outbreak | Introduced by a corpse, a plague in a pilgrim, or a weakened Array. The dead get up and the infection spreads by bite or bad qi. Cured by talismans, sticky rice and specific pills found by research (§7, §10). |
| **Night Blade** | Lone infiltrator | One assassin with stealth tools hunting a single target. Smoke (§4) and dark corridors (§5) are their friends. |
| **The Gate Kicker** | Lone challenger | A martial artist who arrives and challenges the temple's honour. If they beat enough disciples, the temple loses face across the whole region and donations dry up. |
| **Mountain Beast** | Space monster | A fox spirit, a great tiger, or something that came out of a relic. It hunts at night and makes nests in empty halls. |
| **Yaoguai in Disguise** (rare) | Hidden monster among the crew | A fox, snake, tiger or other spirit creature living as a disciple. **Not always evil**: some want to feed on qi or people, some are hiding from a hunter, and some sincerely want to cultivate and become human. Small physical tells give them away (see disciple-sprites.md §6b). They are weak to the Great Bell, talismans and the Guardian Array, and stronger when it weakens. Exposing one splits the temple between "kill it" and "it saved my life". |
| **Petty Thief** | The small-scale thief | A disciple with a sticky-fingers objective list (a token, a bowl, a love letter). Low danger and high drama. This is the person's theft scenario as an assigned role (§14). |

- **Uncovering them:** the same tools as any investigation (§14). Odd behaviour gets gossiped about (§13), and tools from the village contact can be recognised.
- In the Chronicle, success or failure for each hidden heart is shown at the end, like SS14's objective results.

**Hooks:** Every system is a target or a tool.

---

## 16. Random Events → **Omens and Misfortunes**

**What SS14 does.** A director periodically fires events: meteors, power surges, vermin, gas leaks, anomalies, visitors and so on. It keeps the shift unpredictable.

**Temple version.** A **Heaven's Will** director fires events, weighted by the temple's state (a weak Array means more spiritual events, low Fortune means more misfortune, a well-run temple means more visitors and festivals).

- **Weather:** snowstorm (cold through broken walls), thunderstorm (lightning fire), drought (well runs low), flood (lower halls).
- **Earth:** tremor (breaks things, shakes the Array), landslide (cuts the road, so no supplies).
- **Pests:** rats in the granary, locusts in the garden, a snake in the dormitory.
- **Spirits:** anomalies (§10), a ghost seen in the bell tower, a comet omen (everyone's mood shifts).
- **Visitors:** a rich pilgrim, an imperial inspector (everyone hides contraband), a wounded stranger (secretly a fugitive?), a merchant caravan, a challenger (§15).
- **Celebrations:** a festival day (feast, lantern lighting, games). This is a good event, and also a crowd where pickpockets work.

---

## 17. Communication, Records and Bureaucracy

**What SS14 does.** Radio channels by department, personal communicators, announcements, paperwork and stamps, and security camera monitoring.

**Temple version.**
- **Bells and drums** are announcements. Each pattern means something (meal, assembly, fire, intruder, the Season's end). Learning the patterns is part of fitting in.
- **Messengers and letters.** Notes passed by hand can be intercepted, forged or read by others.
- **Gossip** (§13) is the unofficial radio, fast and unreliable.
- **Seals and paperwork.** Permission slips for entering the Pavilion, requisition forms for the Gate Office, and confessions for the Discipline Hall. A forged seal is a grave fault.
- **Watchers.** There are no cameras. Instead, the gate watchers, the bell ringer (who can see the whole courtyard from the tower) and the elderly monk who never seems to sleep.

---

## 18. Persistence Between Seasons

SS14 keeps almost nothing between shifts, and that is part of the appeal. We follow it but add a small thread so lives feel connected:

- **Karma** (light meta-progression): good and bad deeds from past lives give small starting nudges (a bit of Fortune, a rank head start, or a reputation that precedes you). It is optional and adjustable.
- **The Chronicle archive** keeps every past Season's scroll for re-reading.
- **Temple memory** (stretch goal): a Season that ended in fire starts the next one with a half-rebuilt temple.

*Open question for the person: should anything else carry over, such as learned techniques or rank? Keeping almost nothing makes each life fresh; carrying more makes it a progression game.*

---

## 19. How It Interlocks (example chains)

These are the stories the systems should produce without being scripted:

1. **The lamp.** Two disciples with a grudge (§13) fight in the dormitory at night. A lantern falls (§9) and the paper screens catch (§4). Smoke fills the hall and someone is Down from breath damage (§6). Bucket lines from the well (§5). The Hall of Healing is overwhelmed (§7). The Discipline Hall investigates who started it (§12). If the fire reaches the bell tower, it's Ruin (§1).
2. **The bowl.** You beat a proud senior in sparring in front of everyone. He loses face and gains a grudge (§13). He waits until you're at dawn prayer (§8) and takes your carved bowl from your chest (§14). You find sandal prints in the dust you swept yesterday (§9) and smell kitchen smoke. The cook's helper saw him carrying something. You report him (§12). He is sent to the Reflection Cave, and his sworn brother now resents you.
3. **The seal.** A Planted Disciple (§15) buys sleeping incense from the village contact, puts the lamp tender to sleep (§4), and chips an Array node (§5). Over three days: tremors, strange dreams, the garden wilts, a breakthrough fails into qi deviation (§10). The relic keeper notices the anomaly pattern. A race to find the saboteur and recharge the node before the bell rings.
4. **The quiet life.** You pray at dawn (Fortune up), sit with the cook at breakfast (Affection up), sweep the Pavilion (and read a manual on the side), find a rare herb cross-bred in the garden, and refine your first good pill. Nothing goes wrong this Season, and you descend the mountain an Inner Disciple. *This has to be a valid and satisfying way to play.*

---

## 20. Sample UI Lines (tone preview only)

*The full poor-translation guide belongs in the Style section. These are flavour samples.*

- "You have sweeped the floor. The dust is lonely now."
- "Brother Hao is very angry at your face."
- "Your bowl is robbery while you are sleep. Who could have thinking this?"
- "Buddha is look at you specially today. Fortune is wide."
- "Fire! Fire is happening in Kitchen! Please to bring water with hurry."
- "The Great Bell is ring. Season is close. Please to descend mountain before incense is finish."
- "Senior Sister Lan is eat congee next to you. Friendship is +little."
- "You are confine to Reflection Cave. Please reflect."
- "Breakthrough is failure. Your qi is go to wrong place."
- "CHRONICLE OF THE AUTUMN SEASON: Disciple Wen was very brave and then was very dead."

---

## 21. Suggested Build Order

To keep scope manageable, build the systems in rings:

1. **Core life loop:** a simple generated temple and generated NPCs with traits and schedules (§22, §23), the temple clock and notice board with a couple of event types (§25), needs, chores, refectory seating, prayer and Fortune, relationships, a Season with a Descent ending.
2. **Conflict:** goal-driven NPC reactions and memory (§23), grudges, belongings and theft, dust and footprints, the Discipline Hall and Precepts.
3. **Body and craft:** damage types, healing, the herb garden, the pill furnace, manuals, basic cultivation.
4. **The world fights back:** fire and environment, destructible tiles, the Hall of Works, random events.
5. **Hidden hearts:** antagonists, the Guardian Array, Ruin endings, the Chronicle.
6. **Outside:** Gate Office economy, expeditions, relics, visitors and raids.

---

## 22. Procedural Generation → **A New Temple Every Season**

*Inspiration: Dwarf Fortress generates a world with history before you play. SS14 uses hand-made maps. We generate the temple and its people so every Season is a different life in a different place.*

**The temple.**
- **Site first.** Pick a mountain site: cliffside, valley floor, misty peak, riverside. The site decides weather odds, water source (well, spring or stream), how hard the road is, and where the back cliff is (an entry point for raids).
- **Layout by rules, not random noise.** Traditional temple architecture follows strong conventions, and those make good generator rules:
  - A central **axis** running from the mountain gate up to the main Buddha hall, with courtyards stepping uphill.
  - Halls placed **symmetrically** off the axis (Discipline and Healing facing each other, for example).
  - Utility buildings (kitchen, woodshed, latrines, well) tucked to the sides and back.
  - The Scripture Pavilion and Abbot's quarters placed highest and most private.
  - Generated **variation within the rules**: number of courtyards, which halls exist this Season, building size and age, a ruined wing, a secret passage, a cave behind the waterfall.
- **The Guardian Array** (§5) nodes are placed by the generator across the grounds, so learning where they are is part of each new Season.
- **Generated history.** Each temple gets a short backstory: its founder, a past disaster (visible as scorch marks or a rebuilt wing), a famous relic, an old feud with a neighbouring sect. NPCs know and talk about it. This is our small version of DF's world history.
- **Condition at start.** Some temples start rich and well kept; others start poor, leaky and half staffed. That sets the Season's difficulty.

**The people.**
- **Population** is sized to the temple: a small hermitage of about 12 people up to a large temple of 60 or more. Every role in §2 is filled according to what the temple needs.
- **Rank mix** (pyramid shape): many outer disciples, fewer inner disciples, a handful of core disciples, a few Elders and one Abbot.
- **Each NPC is generated with:** name, age, home region, family background (farmer's child, disgraced noble, orphan, merchant's son), why they came (devotion, punishment, hiding, ambition), **traits** (§23), skills, a starting inventory with a few marked personal items (§14), and **pre-existing relationships** (old friends from the same village, a rivalry from last year's tournament, a secret debt, a master who favours them).
- **Hidden hearts** (§15) are assigned on top, so a spy can be anyone, including the kindly cook.

---

## 23. NPC Minds → **Goals, Traits and Reactions**

*Inspiration: Dwarf Fortress's personality facets, needs, and memories that change behaviour. SS14's players react to whatever is happening; our NPCs have to do the same on their own. The full design is in [npc-minds.md](npc-minds.md); this section is the summary.*

**Traits** (each NPC gets a profile on several scales, generated per person):

| Trait | Low end | High end | Example effect |
|---|---|---|---|
| **Courage** | Flees fires and fights, hides during raids | Runs into the burning hall, confronts intruders | Who joins the bucket line versus who hides in the latrine |
| **Diligence** | Skips chores, naps in the woodshed | Works through the night | Who starts rebuilding without being told |
| **Pride** | Shrugs off insults | Every slight becomes a grudge | How fast grudges form (§13) |
| **Greed** | Indifferent to things | Covets fine items | Theft motive (§14) |
| **Piety** | Skips prayer | Never misses dawn prayer | Fortune, precept-keeping |
| **Sociability** | Eats alone | Always in the middle of the table | Gossip reach, seating (§8) |
| **Honesty** | Lies easily, frames others | Confesses, testifies truthfully | Witness reliability (§12) |
| **Temper** | Patient | Starts fights | Brawls and accidents (§19) |
| **Curiosity** | Leaves strange things alone | Pokes the anomaly | Relic accidents (§10) |

Traits combine with **skills** (carpentry, cooking, healing, fighting, alchemy, calligraphy) and **current state** (mood, hunger, fatigue, injuries, grudges).

**How NPCs decide what to do (goal-oriented AI).**
- Each NPC holds a short list of **goals**, each scored every so often by how urgent it is and how well it fits their traits:
  - **Needs:** eat, sleep, bathe, get warm.
  - **Duty:** their hall's chores, their schedule (morning bell, meals, training).
  - **Personal:** study a technique, win a rival's respect, earn merit, visit a friend, get even.
  - **Hidden:** antagonist objectives (§15).
  - **Reactions:** emergencies that suddenly jump to the top of the list.
- The NPC picks the highest-scoring goal and **plans** the steps to reach it with the actions available (walk, pick up, use, talk, attack, hide). This is the standard "goal-oriented action planning" approach used in games; a utility-scoring system on top of simple plans is a cheaper alternative and may be enough.
- **Schedules are defaults, not rails.** An NPC normally follows the temple routine, but a strong enough need, grudge or emergency overrides it.

**How NPCs react to the world.** Events in the world post **stimuli** that nearby NPCs perceive (sight, sound, smell, gossip):

| Event | Brave and diligent NPCs | Timid or lazy NPCs | Builders specifically |
|---|---|---|---|
| Fire in a hall | Form a bucket line, drag people out | Flee, grab their own valuables first | Cut a firebreak, tear down a burning screen |
| Hall damaged (fight, tremor, fire) | Clear rubble | Avoid the area, complain at dinner | **Start rebuilding on their own initiative**, fetch timber, ask the Gate Office for tiles |
| Intruder or raid | Grab a staff and defend the gate | Hide, bar their door | Barricade doors, repair the breached wall |
| Someone collapsed | Carry them to the Hall of Healing | Call for help from a distance | — |
| Smoke filling a room | Throw open windows, pull people out with a wet cloth over their face | Flee and slam the door behind them | Pull roof tiles to vent it, unblock the flue afterwards |
| Theft rumour | Investigate or report | Hide their own things | Fit a better lock on their chest |
| Food shortage | Ration, forage | Hoard, steal from the kitchen | — |

**Memory.** NPCs remember events that involved them or that they witnessed ("Brother Jun saw me fall in the latrine", "Sister Mei pulled me from the fire"). Memories decay over time but shape their goals and relationships, as in DF. Big memories get talked about at meals, which is how the player learns what happened while they were elsewhere.

**Performance note.** With up to 60+ NPCs on screen in a detailed world, simulate NPCs near the player in full detail and NPCs elsewhere at a coarser level (summarised outcomes per hour). This is a standard level-of-detail trick for simulation games.

**Hooks:** Every system. This is the engine that turns the systems above into stories without scripting them.

---

## 24. Watching the Temple: Pause, Watch Mode and Inspect

*The temple is a simulation worth watching. The player should be able to stop, look around and learn about anyone, at any time.*

### 24a. Look-around pause
- One key **freezes the simulation** but not the camera. Smoke, fire and people hold still mid-action, with a slight desaturated "held breath" filter.
- While paused, you can **pan and zoom the camera** around the whole temple (within what your character could plausibly know about, see 24d), **click anyone** to inspect them (24c), and **read the event feed** (24b).
- Unpausing resumes exactly where things were. The pause is for watching, not cheating: in normal play, while paused, you can't give orders or move your character.

### 24b. Watch mode (no player character)
A separate way to play: **watch an AI temple live a Season** with no character of yours in it.
- **Speed controls:** pause, 1×, 2×, 4× and "skip to next event".
- **Free camera**, or **follow** any NPC with a single click (camera stays on them as they go about their day).
- **Event feed:** a scrolling, badly translated log of what's happening ("Brother Pang is sell the dragon to merchant. Xu Li is not know yet."). Clicking an entry jumps the camera there.
- **Director highlights:** the spotlight director (npc-minds.md §10) flags interesting moments (a fight starting, a theft in progress, a confession under the moon gate). An optional **"auto-director" camera** cuts between them like a nature documentary.
- **Nudges** (optional, God-hand style; may be cut): drop an event into the world (a storm, a pilgrim, the dragon treasure arriving) and watch how everyone reacts. This is the purest way to get "that's SO Xu Li" moments.
- **Dying in normal play** can drop you into watch mode as a wandering spirit until you choose to **Arrive at the Gate** again (§1).

### 24c. Click-to-inspect panel
Clicking anyone, paused or not, opens a panel with their **procedurally generated portrait** (disciple-sprites.md §8) showing their current emotion and visible state (bruises, soot, bandages), plus:

| Section | Contents |
|---|---|
| **Header** | Name, age, rank, hall, home region |
| **Right now** | Current action and target ("Sweeping the Pavilion steps, very lazy"), visible mood, visible injuries and dirt |
| **What you know** | Traits, likes, fears and habits you've seen or heard about (from the Disciple Register, npc-minds.md §10). Unknown entries show as "???" |
| **Between you** | Your relationship as you perceive it (friendly, cold, rival, sworn sibling) and shared memories |
| **Heard about them** | Gossip and rumours you've picked up, marked as rumour ("Some say she talk to the dragon at night.") |
| **Their people** | Known friends, rivals, master or disciples, crush (if rumoured) |
| **Belongings** | Visible items. Anything carrying *your* ownership mark is highlighted, which is a theft clue (§14) |

### 24d. What the player is allowed to see
To keep theft, secrets and hidden hearts (§14, §15) working:
- **In normal play**, the inspect panel and event feed only show what **your character knows**: things they've seen, heard or been told. Feed entries about things you didn't witness arrive later as gossip, if at all. The paused camera can roam, but areas you haven't visited are shrouded, and people in them appear as silhouettes.
- **In watch mode**, there is an **"All-seeing" toggle**. It shows everyone's true traits, goals, current plan, thoughts, secrets and hidden hearts (including whether someone is a yaoguai). The toggle off is the "fair" view, so you can play detective even while watching.


---

## 25. The Temple Clock, the Calendar and the Notice Board

*The temple runs like clockwork. Things are scheduled, posted publicly, and happen on time, so the player can plan their day around them and turn up like anyone else. Disasters can still wreck the plan.*

### 25a. Telling the time
- **A visible clock** in the corner of the screen shows the hour and the day of the Season. It uses the traditional twelve two-hour periods (Hour of the Rat, Ox, Tiger and so on) with the modern time beside it ("Hour of the Monkey · 4:00 p.m."), so it's flavourful but never confusing.
- **The temple keeps time out loud.** The bell and drum tower marks the hours: the morning bell at dawn, meal gongs, the evening drum. NPCs follow these signals, and so can the player without looking at the clock.
- **Time pace:** a game day lasts roughly 20–30 real minutes (to be tuned), so an event posted for 4 p.m. after breakfast is a few real minutes away.

### 25b. The Notice Board
A physical board in the main courtyard (and a smaller one outside the refectory). Notices are pinned paper, written in the house broken-translation style:

> *"NOTICE. Disciple Zhao Wen will be shave his head and become true monk. Hour of the Monkey (4 p.m.), Hall of Great Buddha. All are invite to witness. Please not to be late, the razor is wait for nobody."*

- **What gets posted:** everything public that's scheduled: ceremonies, lectures, tournaments, market days, visitors expected, duties rotas ("Outer disciples: sweeping of the east stairs, this week"), lost-item notices, warnings ("The back cliff path is broken. Do not use.").
- **Who posts:** the Prior posts official events. Halls post their own (the Hall of Healing announces herb gathering). **Disciples can post personal notices** too, such as "Lost: carved bowl with my mark. Reward." (theft tie-in, §14), invitations, and public duel challenges.
- **The player can post too:** invite people to tea, organise a game of go, offer a reward for a stolen item, challenge a rival.
- **It's a physical object in the simulation.** Notices can be torn down, defaced, rained on, or **forged** (a schemer posts a fake meeting time to get someone out of their room). Reading the board is itself a social spot where NPCs gather and chat each morning.
- **The player's journal** keeps a list of events you've read about, with a reminder option that sounds a small chime an hour before.

### 25c. Where events come from
Events are generated by the simulation, not scripted:

| Event | Generated when... |
|---|---|
| **Head-shaving (ordination) ceremony** | A lay disciple reaches the required rank and an Elder approves |
| **Promotion ceremony** | Someone passes a rank exam |
| **Lecture or sermon** | An Elder decides to teach (by personality and schedule) |
| **Rank exam / tournament** | The calendar, or the Abbot orders one |
| **Public duel** | A grudge plus a proud personality plus a formal challenge (§13) |
| **Funeral** | Someone dies |
| **Birthday, name day** | Generated from each NPC's data |
| **Festival** (lantern, mid-autumn, founder's day) | The Season's calendar |
| **Market day at the gate** | Every few days, with merchants (§11) |
| **Visiting master or official** | Random event (§16) |
| **Trial / judgment** | A case reaches the Discipline Hall (§12) |
| **Public punishment** | A verdict is given |
| **Wedding send-off** | A disciple leaves to marry |
| **Sworn-sibling ceremony** | Two NPCs decide to swear brotherhood or sisterhood |
| **Private gathering** (tea, dice, poetry) | An NPC with high sociability invites friends. Not always on the board: some are word of mouth only, and secret ones are never posted |

### 25d. How NPCs decide to attend
Each NPC who knows about an event (from the board, gossip, or being invited directly) scores whether to go, using the same goal system as everything else (npc-minds.md §7):
- **Relationship to the host or subject** (friends and sworn siblings almost always go; rivals might go to watch them fail).
- **Personality** (sociable and pious NPCs love ceremonies; loners skip them; curious NPCs go to anything new).
- **Duty** (Elders must attend ordinations; the cook can't leave the kitchen before dinner).
- **Competing goals** (a schemer might skip it on purpose, because everyone else will be away from the dormitory: perfect for theft).
- **Mood and needs** (too tired, too hungry, too sad).

**Clockwork arrival.** NPCs who decide to go plan their route and **leave in time to arrive about 15 minutes early** (punctual personalities earlier, lazy ones late, some run in at the last second). So at about 3:45 the player sees people drifting toward the Buddha hall from all over the temple, before anything has started. Events have **real stages**: gathering and chatting, the ceremony itself, then milling around afterwards.

### 25e. Why attend: events as social hubs
- **Gatherings are where relationships happen.** Small talk while waiting, standing next to someone, sharing snacks afterwards. They are like the breakfast table (§8), but bigger and with different people.
- **Hosts notice who came.** Attending a friend's ceremony gives a strong boost in Affection and gives them a memory of it ("You came to my shaving! I will not forget."). **Not attending is noticed too**, especially by close friends, and can create a small grudge.
- **Bringing a gift** (a pill, a flower, a carved figure) adds more.
- **Event-specific chances:** catch an Elder's eye at a lecture, meet a visiting master, buy rare herbs on market day, place a bet at the tournament, spot a pickpocket at the festival.
- **The Chronicle** records attendance at big events.

### 25f. When it all goes wrong
The clock is reliable, which makes it satisfying when something breaks it:
- **Interruptions:** a raid at the gate (§15), a fire (§4), a spirit anomaly appearing (§10), a yaoguai being exposed mid-ceremony, a tremor from the Guardian Array (§5), a death. NPCs at the event react according to personality (npc-minds.md §4), with the brave running toward trouble and the timid scattering.
- **Postponement and cancellation:** the Prior updates the board ("Shaving is delay. Because of fire. Sorry."). Some events are rescheduled, and some are cancelled forever (a funeral replaces the ordination).
- **Sabotage:** a rival can ruin someone's ceremony on purpose (stealing the ceremonial robe, starting a rumour, poisoning the tea), which is a new source of grudges and investigations.
- **Gatherings are vulnerable.** A crowd in one hall means empty dormitories (for thieves), and the Night Blade (§15) knows exactly where the target will be at 4 p.m.
