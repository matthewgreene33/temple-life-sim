# Battle system — design draft

Recorded 2026-12-18 from Grongy's spoken description (voice dictation, so some
words may have been misheard). This is a design draft, not an implementation
spec. Nothing here has been built yet. How battles *look* is covered in
`battle-presentation-notes.md`; this document covers how they *play*.

Scope for now: fights against Great Beasts and against other disciples.

## Try it

**In the game:** press **F6** (or open the F1 debug menu and pick "Open the battle simulator").
Build two teams from the temple's own disciples and Great Beasts (Monster Builder beasts first),
set their stats, realm and weapon, and fight in front of wherever you are standing: the lit
temple view stays as the backdrop, your side lower left facing right, the enemy upper right
facing left. Time stands still while it is open and nobody is really hurt. Code:
`scripts/battle/atb_rules.gd` (stats, parts, odds, tuning), `atb_battle.gd` (the fight),
`battle_sim_screen.gd` (the screen), `battle_puppet.gd` (draws a disciple on the stage).
Tuning is saved to `user://battle_tuning.json`.

**In a browser:** `tools/battle_sim/index.html` runs the same rules on a phone (see its README).
Keep `tools/battle_sim/engine.js` and `scripts/battle/atb_*.gd` in step when the rules change.

Every open number below is a value on the Tuning panel, set to the doc's pitch where there is one.

## 1. Layout

- The player's side is in the bottom left corner, the enemy in the top right,
  angled to face each other, like the old handheld monster-battling RPGs.
- This matches the detailed battle view in `battle-presentation-notes.md`.

## 2. Active Time Battle (ATB)

- Every combatant has an **ATB bar** that starts at 0 and fills over time.
- **An attack costs 100 ATB** (agreed 2026-12-18).
- Fill speed: **Breathing** is the main driver (see §7).
- **Starting ATB** at the beginning of a fight comes from a stat other than
  Footwork (Footwork became the evasion stat). Pitch: **Stance**, since a
  fighter already set in a ready stance acts sooner. Not confirmed.

### Bar size grows with cultivation

Agreed 2026-12-18. The bar's maximum rises as you cultivate:

| Cultivation | Max ATB |
|---|---|
| Uncultivated | 100 |
| After the first breakthrough | 150 |
| Next stage | 300 |
| Inner core formed | 500 |

Our reading, to confirm: 150 at Qi Condensation, 300 at Foundation
Establishment, 500 at Core Formation. For an uncultivated fighter the bar is
full at 100, so their turn simply starts at 100.

### Acting with a bigger bar (pitch, NOT settled)

Grongy likes the idea of banking ATB but not the extra pause at 100, which
breaks the simple rule "the game pauses when your bar is full". Current pitch:

- The game **auto-pauses only when your bar is full at your cap** (100 for an
  uncultivated fighter, up to 500 at Core Formation). For an uncultivated
  fighter this is exactly the old rule: pause at 100.
- Once your bar is **above 100**, an **Act button** lets you attack early at
  any moment, spending 100.
- Whatever is left after acting stays banked as a **reserve** for defensive
  reactions (30 each), so a master can attack and still block or dodge without
  delaying their next attack.
- Why it fits: a Core Formation master can sit on a deep bar, strike whenever
  they like, and still answer everything a novice throws at them. That is the
  "back foot" feeling against a far stronger opponent.

## 3. Taking a turn

On a turn the combatant picks:

1. **An action type**
   - **Sword attack** (weapon strike)
   - **Kung fu move** (unarmed or technique strike, including learned techniques)
   - **Magic / qi** — a placeholder to work in later
2. **A target body part** on the enemy.

### Swords vs kung fu

Agreed 2026-12-18:

| | Sword | Kung fu |
|---|---|---|
| **Damage to overall HP** | Higher | Lower |
| **Damage to the struck limb** | Normal | **+30%** limb damage (e.g. a 50-damage blow counts as 65 against the limb's own HP), so it cripples faster |
| **Severing** | Yes. Severing a crippled limb is the sword's job | No. Generic kung fu cripples but can't cut limbs off; a special technique such as "bladed hands" could be the exception (agreed 2026-12-18) |
| **Against defensive reactions** | Blocks and **deflects work better** against blades | Reactions work normally |
| **Risk** | When you're hit, there's a chance your **sword is knocked out of your hand** | None |

- **Disarmed:** getting your sword back costs **100 ATB** (a full action), or
  you can simply carry on fighting with kung fu.
- **Beasts can disarm you too** when their hits land (agreed 2026-12-18).
- **Targeting the sword** (agreed 2026-12-18): in any sword-on-sword fight,
  you can aim at the opponent's **blade** instead of a body part. It does **no
  damage** to the person, but the higher the roll, the better the chance of
  knocking the weapon out of their hand.
- **Flying blade perk** (idea, agreed in spirit): some blades, especially
  legendary ones, **fly back to the wielder on their own** after a turn, so
  being disarmed costs nothing. Flying swords are very wuxia, and the legendary
  blade code already has a flying sword you can send or ride
  (`scripts/items/blade.gd`).
- **The trade-off:** against someone who doesn't use defensive reactions, the
  sword is far better. Against a disciplined defender who blocks and deflects,
  kung fu can be just as good.
- A natural combo: cripple a limb with kung fu, then draw or recover the
  sword to sever it.

## 4. Body parts and damage

- Every body part has its own **HP bar**.
- Damage to a part **also counts against the whole combatant's HP**. Example:
  29 damage to an arm takes 29 off the arm *and* 29 off overall HP.
- When a part's HP runs out, the part is **crippled**. A crippled part makes
  every action that uses it worse (a crippled arm weakens attacks with that
  arm, a crippled leg hurts movement and dodging, and so on).
- **Dismemberment:** once a limb is crippled, the attacker can spend a whole
  turn to **cut it off** (the dictation said "decapitate"; for a limb this
  reads as severing it).
- **Severed limbs are permanent** (agreed 2026-12-18). They don't heal and a
  doctor can't reattach them. Only something magical, such as a rare
  regrowth pill, can bring a limb back. Losing a limb should be a real risk.
- This fits the beast code, which already tracks parts with their own HP and
  severs horns, wings, tails and eyes (`scripts/beast.gd`). Disciples today use
  a single weighted-wound health value with location injuries, so they would
  need part HP bars added.

### Aiming and misses

Agreed 2026-12-18. When you aim at a part, the roll has three outcomes:

1. **Hit** the part you aimed at.
2. **Stray hit:** "missed, but hit the leg" or "missed, but hit the arm". The
   blow lands on a different part, usually a neighbouring one.
3. **Clean miss:** nothing is hit.

**Striking** is the precision stat that decides how often you hit the part you
meant. **Fighting** decides how much damage the blow does.

#### How a stray blow is rolled (agreed 2026-12-18)

- The part you aim at always has the **highest** chance to be hit.
- If that roll fails, the game rolls the **closest parts** in turn, each at a
  lower chance than the main roll. If none of them comes up, it's a full miss.
- **The neck is special:** an accidental neck hit is always a flat **2%**.

Grongy's example, aiming at the **head** with 75% accuracy:

1. Head: 75%
2. If not, neck: 2%
3. If not, body: 50%
4. If not, arms: 30%
5. If not, legs: 20%
6. Otherwise: full miss

Which parts count as "closest", and their stray chances, change with the part
you aim at (aiming at a leg would roll the other leg and the body first, for
example).

#### Pitch: show it as one table of final odds

The chain above works out to one set of final chances, so the game can roll
once and show the player exact odds when they pick a target. The head example
becomes:

| Result | Chance |
|---|---|
| Head (aimed) | 75% |
| Body | 12.2% |
| Full miss | 6.9% |
| Arms | 3.7% |
| Legs | 1.7% |
| Neck | 0.5% |

Same rules, but the player sees exactly what they're risking (for example,
"6.9% full miss") instead of a chain of rolls.

#### Precision vs Evasiveness (agreed 2026-12-18)

- The numbers above are a **baseline**: they are the odds when the attacker's
  **precision (Striking)** equals the defender's **evasiveness**.
- Higher precision than the defender's evasiveness raises the aimed chance;
  lower precision drops it, and the stray and miss chances grow to match.
- **Footwork is the evasiveness stat** (agreed 2026-12-18). It counters the
  attacker's precision on every aimed blow.
- Both disciples and beasts already have an `evasion` value in code: beasts
  get it from parts and elements (mist, ink, fox tails), but disciples' value
  sits at 0. A disciple's evasion can now come from Footwork, plus techniques.

### The neck

- Hitting the **neck** gives a large damage bonus, possibly severe.
- The neck is **hard to hit**. A neck swing that misses its mark usually lands
  on the **body** instead, or misses entirely. The point is to discourage going
  for the neck early.
- Crippling legs makes the neck easier to hit:
  - one crippled leg: some of the neck penalty goes away;
  - both legs crippled: the neck is hit at **normal accuracy**.

## 5. Defensive reactions

When an attack is chosen and starts, the game **pauses again** and the defender
may spend part of their **own ATB bar** on a defensive reaction:

| Reaction | Effect | Risk |
|---|---|---|
| **Dodge** | A chance to avoid **all** of the damage | Getting hit during a dodge has a **higher crit chance** |
| **Block** | Take reduced damage; **prevents crits** | Costs ATB |
| **Deflect** (blade on blade) | Take reduced damage; **prevents crits** | Only when both sides use blades |
| **Other learned reactions** | Techniques can add their own reactions | — |
| **Take the hit** | Spend nothing, keep your ATB | Full damage and normal crit chance |

**Crits** deal increased damage and **instantly break (cripple) the struck
limb**. A crit does not sever it; severing still takes a dedicated turn.

**Beasts** can spend ATB on defensive reactions too.

### ATB costs

Agreed 2026-12-18:

- The bar runs **0 to 100**. At 100 you act.
- A defensive reaction costs **30 ATB** by default: **30 to block or
  deflect**, **30 to dodge roll**.
- A stat lowers those costs over time, down to about **15** for a master.
- Guarding an ally costs more than 30 (exact amount open).

### Intended feel

Spending ATB on defense delays your next attack. Against a much stronger
opponent you are pushed onto the back foot: you keep defending, they keep
attacking. The alternative is to take hits and risk crits so your bar fills
sooner and you can strike back.

## 6. Great Beasts: slow but apocalyptic

Beasts **target body parts** (limbs, body, neck) the same way disciples do,
and their hits can disarm (agreed 2026-12-18).

Grongy's direction (2026-12-18): beasts feel a little weak today. In the rework
they should feel **apocalyptic**:

- A beast's ATB bar **fills slower** than a disciple's, but each beast attack is
  **far more destructive**.
- A beast should be **impossible to beat 1v1** for anyone who has not
  thoroughly cultivated their qi ("ascended" was the working word). Ordinary
  disciples have to fight it as a group, flee, or seal it.
- **The line is Core Formation** (agreed 2026-12-18). Only a Core Formation
  cultivator can hope to beat a Great Beast alone.

Ideas for making that work (pitches, not decided):

- **Every hit threatens a crit.** A beast hit on a limb that wasn't blocked
  cripples it outright. Blocking and deflecting become the main way ordinary
  disciples survive, which costs ATB and keeps them on the back foot.
- **Area attacks.** A tail sweep or breath hits every combatant on the
  player's side, so large groups are not a free win.
- **Huge HP spread across many parts.** The beast's overall HP is very large,
  so the practical way to win is to cripple and sever parts (horns, wings,
  legs) and strip its moves. That already fits how beast parts work in code.
- **Realm gap.** Damage from a disciple below a set cultivation realm is
  heavily reduced ("can't pierce its hide"), so only cultivated disciples can
  hurt the torso or neck. Low-realm disciples can still go after weak parts
  such as eyes.

Rejected: telegraphing beast attacks a turn ahead. Defensive reactions already
cover answering a big hit (Grongy, 2026-12-18).

## 7. Stats rework

The current disciple stats (see `disciple-stat-review.md`) mostly feed a single
Fighting number, and Stance, Striking and Footwork are not separate combat
multipliers. This system needs stats with distinct jobs.

Grongy's starting ideas (2026-12-18):
- **Breathing** sets how fast the **ATB bar fills**.
- Some other stats decide **damage dealt**.
- **Body hardening** raises **limb HP** and the **overall HP pool**.

### Proposed mapping (pitch)

| Stat | Battle job | Why it fits |
|---|---|---|
| **Breathing** | ATB fill speed | Grongy's idea. Steady qi flow means faster action. |
| **Strength** (renamed or shown as **Body Hardening**) | Part HP and overall HP | Hauling water and chopping wood already count as body hardening in code. |
| **Fighting** | **Damage** (agreed) | General combat power |
| **Striking** | **Precision**: chance to hit the part you aimed at, plus a small damage bonus (agreed) | Clean, well-placed blows |
| **Footwork** | **Evasiveness**: counters the attacker's precision on every aimed blow (agreed); dodge chance | Hard to pin down, always moving |
| **Stance** | Block and deflect strength, resisting knockdown; **starting ATB** (pitch) | A rooted, ready stance absorbs hits and acts first |
| **Scripture** | Number of learned reactions and techniques you can bring into a fight | Knowledge of forms, not raw power |
| **Cultivation realm** | Big multiplier on all of the above, and the "realm gap" against beasts | This is what makes an ascended disciple the only one who can solo a beast |

**ATB cost of reactions** shrinks from 30 toward 15 with skill (agreed). Pitch
for which stat: Footwork lowers the dodge roll cost, Stance lowers the block and
deflect cost. A skilled defender then isn't buried by defense the way a novice
is.

**Weapons** can shift these too: a heavy blade hits harder but fills ATB
slower, a light blade the reverse.

## 8. How fights end

Agreed 2026-12-18:

- **Duels and sparring stay non-lethal.** They already end before anyone goes
  Down: today a fighter yields below 70% health in a spar and below 35% in a
  grudge duel (`scripts/combat.gd`). The new system keeps those yield points,
  checked against overall HP.
- **Beast fights can be to the death.** Disciples who fall in a beast fight
  can actually die.

### When a beast retreats

Agreed 2026-12-18:

- Most beasts **would rather retreat than die**. When the fight turns against
  them, they try to flee (escape rules are in the presentation notes).
- **Losing something important makes them cut their losses at once.** Losing
  an eye, for example, can make a beast break off immediately, even if it
  still has plenty of HP.
- **Temperament decides how readily it runs.** Some beasts are non-sentient
  and simply fight to the death.

Beasts already have a temperament (territorial, hungry, cunning, curious,
vengeful, sorrowful) and an intelligence (dumb, clever, speaking) in
`scripts/beast_data.gd`. A pitch for using them:

| Beast | Retreats when |
|---|---|
| Dumb / non-sentient | Never. Fights to the death |
| Hungry | Fairly late; it wants the meal |
| Territorial | Late on its own ground, early away from it |
| Cunning, curious, sorrowful | Early, and at once on losing an eye or a key part |
| Vengeful | Rarely, but it comes back later for whoever hurt it |

### Duels

Agreed 2026-12-18:

- When you challenge someone to a duel in the temple, the challenger
  **chooses the terms: kung fu only, swords only, or anything goes**.
- **Breaking the terms is very dishonourable and is punished as a crime**
  through the existing crime system (`scripts/crime.gd`). Drawing a blade in a
  kung fu duel, for example, costs heavy face and fame, witnesses will talk,
  and the temple punishes it.
- Duels stay non-lethal and end at the yield points above.

Pitches: the rule-breaker could automatically lose the duel in the eyes of the
temple even if they win the fight, and the wronged fighter gains a grudge (and maybe sympathy from
onlookers). This fits the existing face, grudge and witness systems.

## 9. Group fights

Fights are not only 1v1 (Grongy, 2026-12-18). Any number of allies can face any
number of enemies, for example five disciples against one beast, or a group
duel between two cliques.

- **Every combatant has their own ATB bar.** Whoever reaches 100 first acts,
  regardless of side, so group fights need no extra turn rules.
- The player's side gathers in the lower left, enemies in the upper right.
- Attacks target **one combatant and one body part**. Beast area attacks are
  the exception (see §6).
- **Any defender can react** to an attack aimed at them by spending their own
  ATB.
- **Guarding an ally** (agreed 2026-12-18): when an attack is aimed at a
  friend, another ally can spend their own ATB to step in and block or deflect
  it. This costs **more ATB** than defending yourself, since you have to get in
  the way of a blow that wasn't coming at you.

### Team attacks

Agreed 2026-12-18:

1. When the player's bar hits 100, they can **offer a team attack** to an ally
   instead of acting.
2. Only allies who **really like you** can be asked, and the ally can accept or
   refuse. This ties battles into the relationship system.
3. If the ally accepts, the player **waits**. The next time that ally's bar
   reaches 100, the two of them perform a **devastating combined attack**.
4. While waiting, the player can still be **hit**. They may choose to react
   (dodge, block, deflect), but **reacting cancels the team attack**
   (agreed 2026-12-18). So the player either takes the hit and keeps the combo,
   or defends and loses it.
5. If the partner is **downed before their bar fills**, the team attack falls
   through and the player simply **takes their turn right away**, choosing any
   normal action (agreed 2026-12-18).

Ideas (pitches, not decided): the offer could be refused based on the ally's
mood, pride or grudges rather than only affection; a successful team attack
could raise the bond between the two; and NPC pairs who like each other could
use team attacks on their own, so a sworn-sibling pair is visibly dangerous.
- People can **join or leave mid-fight**: reinforcements arrive from the
  overworld, and the fleeing rules apply to anyone who escapes.

## 10. Carried over from the presentation notes

- 100 ATB ticks advance the temple clock by one minute in a Season.
- The fight stays inside the temple sim, so hazards such as fire keep hurting.
- The same rules run whether the player watches or not; unwatched fights are
  shown in a shortened overworld form.
- A fleeing beast actually runs away in the overworld before a new fight can
  start.

### Current Godot timing and weapon recovery

All Season fights share the same clock. Each fighter fills ATB independently,
so several actions can occur in a single minute. In the background, each
temple minute advances every active NPC battle to its next minute boundary.
The number of simultaneous fights does not change the speed of the clock.

In a player battle the normal frame clock stops. Every 100 completed ticks
the battle advances the temple by one ordinary minute, including other
battles, movement, schedules, healing and fire. The viewed fight is skipped
by background combat. A pending player turn or reaction pauses both clocks.
Practice battles never advance the Season.

Reinforcements must reach the beast and start fighting. A goal or estimated
travel time alone cannot place a disciple on the field. The battle checks
arrivals each minute. See `tests/test_season_clock.gd`.

Late arrivals in a beast hunt use the same starting ATB calculation in both
views. Start at 15, add up to 30 for stance and 15 for sight of the beast.
A drawn sword adds 20. Occupied hands without a ready sword cost 10.
Each tile beyond the first per minute costs 8, capped at 32. Pace uses the
larger crossing count from the current and previous simulation steps.
Health, energy and leg condition scale the result. Entry cannot exceed the
fighter's cap or one attack's cost.

Surprise adds 25 before condition scaling. It requires a one-tile pace,
sight, free hands or a drawn sword, and arrival opposite the beast's recent
single target within 100 ticks. Its current quarry or the person it is angry
with cannot surprise it. This is an initiative advantage. Regular defenses
still apply. Returning to the same hunt starts at zero. Switching to the
player view preserves existing bars and limb damage. See
`tests/test_reinforcements.gd`.

In a Season fight a fighter can reach their tile or a cardinal neighbour.
Grabbing costs 100 ATB by default and puts the item in the active hand.
A kick costs 35 and moves the same item up to two walkable tiles.
One eligible opponent can pass, block the attempt for 30 ATB, or try a grab
or kick at its normal price. Footwork changes the odds. Both sides pay for
a contested attempt, even if they lose. A missing item cancels resolution
before charging the responder. The initiator has already spent their ATB.

The ground pile is authoritative. An awake, free-handed NPC outside the
battle can collect a dropped sword within reach. The pickup changes possession
and does not enlist the finder. See `tests/test_ground_weapons.gd`.

## 11. Open questions

**ATB and time**
1. Breathing drives ATB fill. Do weapon weight and injuries slow it too?
   Is Stance the right stat for starting ATB?
2. Resolved. One shared minute takes 100 ticks.
3. Is "auto-pause at your cap, Act button above 100" the right way to use
    bars bigger than 100? Can banked ATB pay for a second attack in a row?
4. If two bars reach 100 together, who goes first?
5. Resolved. The simulation waits for player decisions.

**Defense**
6. Do learned reactions from techniques have their own costs, or use 30 too?
7. Can you react with less ATB than the cost? Can the bar go negative?
8. What happens on a failed dodge besides the higher crit chance: full damage?
9. Is Deflect only for blade-on-blade, and what do beasts get instead (hide,
   shell, a counter-bite)?
10. How does the AI decide whether to defend or take the hit? Personality
    traits like Courage and Temper are an obvious input.

**Body parts**
11. Which parts can be targeted on a disciple: head, neck, torso, each arm, each
    leg, eyes? Do beasts use their generated parts list (horns, wings, tails,
    extra heads)?
12. Base hit chance per part: is the torso easiest, limbs medium, neck hardest?
    What are the stray chances when aiming at each other part?
13. Does a crippled part keep taking damage, and does that still count toward
    overall HP?
14. Is severing a sure thing once the limb is crippled, or does it need a hit
    roll? Does it count as a full attack the defender can react to?
15. Can the neck be crippled or severed, and is that instant death? In a beast
    fight it presumably can be; in a duel, does a neck hit force a yield?
16. What exactly does a crippled arm or leg do: lower accuracy, damage, ATB
    speed, or block some actions completely?

**Crits**
17. What is the base crit chance, and what raises it (stats, weapon, aim at a
    crippled part, fortune from morning prayer)?
18. Does a crit on the torso or neck do anything special, since those aren't
    limbs?

**Actions**
19. What is the exact sword damage bonus, and how much better are blocks and
    deflects against blades?
20. What sets the chance of being disarmed: the hit's damage, a crit, Strength,
    the blade? Does a dropped sword lie on the battlefield where an enemy could
    grab it? How does targeting the sword roll against the defender's grip?
21. Which blades get the flying-return perk: only legendary blades, or also
    a disciple who has learned a flying-sword technique?
22. Do kung fu moves have extra effects (stun, grapple, knock back)?
23. Is there anything besides attacking on your turn: move, use an item,
    flee, call for help, switch target, guard?

**Beasts and stats**
24. How slow is a beast's ATB compared with a disciple's (half speed? a third?)
25. Should Strength be renamed Body Hardening, or stay as Strength and simply feed HP?

**Evasiveness**
26. How is Footwork's passive evasiveness different from the dodge reaction's
    success chance? Does Footwork drive both?

**Group play**
27. How much extra ATB does guarding an ally cost? Is there a range limit?
28. How much does a team attack deal, and can the enemy react to it like a normal
    attack?
29. Can NPCs offer team attacks to the player?

**Duels**
30. Can the challenged person refuse, or counter-offer different terms? Does
  refusing cost face?

**Scope**
31. Group fights: how many combatants fit on screen per side, and how do NPC
    allies choose targets? Does the player control allies or only themselves?
32. Do watched non-player fights pause for decisions, or are all choices made
    by the AI?
33. Which existing combat features carry over: formations, blade powers
    (frost, thunder, etc.), stun, grapple, fortune, morale?
