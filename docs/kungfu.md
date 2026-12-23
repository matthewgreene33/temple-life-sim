# Contextual Kung Fu: techniques, ground, openings and answers

*The fight layer on top of the ATB battle (`docs/battle-system-design.md`). The bar, aiming at parts, wounds
and endings are unchanged. This layer adds what the moment allows: who is standing where, on what,
in what state, who is watching, and what everybody has already seen.*

The rule, the same as Talk To: **everything is built from pieces, and a piece only exists if a fight
can act on it.** Players and disciples go through the same doors.

## Code

| File | What it holds |
|---|---|
| `data/kungfu/pieces.json` | stances, steps, strikes, qi, flaws: the five pieces of a technique |
| `data/kungfu/tricks.json` | things the moment lets you do on your turn, and insults |
| `data/kungfu/answers.json` | things you can do about a blow, and the rows of Build a response |
| `data/kungfu/beasts.json` | how a beast moves: the tell before a blow and the opening after it |
| `scripts/kungfu/technique.gd` | builds and names techniques, decides who knows which |
| `scripts/kungfu/arena.gd` | the real tiles of the temple around the fight (or a practice yard) |
| `scripts/kungfu/flow.gd` | the rules: facts, footing, movement, openings, tricks, answers, AI |
| `scripts/kungfu/story.gd` | what the fight leaves behind in the Season |

The layer is optional: `Battle.new({... "kungfu": arena})` turns it on, and the plain rules run without
it. The browser copy in `tools/battle_sim/engine.js` has only the plain rules.

## Techniques

Stance + step + strike + qi + flaw. The pieces give the name (Chinese and English), the pose, the reach,
the damage, the qi effect and how it is beaten. Each school's pool is generated from the Season seed.
Scripture skill sets how many techniques a disciple brings (2 to 6 for the hands, and as many for the blade) and realm limits which qi they can power.
Watching a technique at least four times gives a chance to steal it; a stolen copy has a wider flaw.
A legendary blade brings techniques of its own from the parts it still has: lose the tip and the
thrust is gone. Its banes and its wear, part by part, count in ATB fights again.

### Tiers

| Tier | In a school of 12 | Who | What it adds |
|---|---|---|---|
| 黃 Yellow | 4 | anyone | the pieces alone |
| 玄 Mystic | 5 | Qi Condensation | a little damage and aim, harder to see through |
| 地 Earth | 2 | Qi Condensation, half of those strong enough | more of both, and one **secret** |
| 天 Heaven | 1 | Foundation, about one in three of those strong enough | the most, two secrets and a price |

A secret is generated from a **moment** and a **twist**: "in the rain, it lands twice". It shows only when the blow
lands unblocked at that moment. A Heaven technique's second twist needs no moment. Disciples favour a technique when its
moment has come. The higher somebody's realm, the likelier they were taught the best ones. A stolen copy drops a tier. Moments, twists and prices are rows in `pieces.json`.

## Openings

A flaw leaves an opening on part of the body until that fighter's next turn. It has a grade:

| Grade | Aim | Damage |
|---|---|---|
| a hint of an opening | +10 | x1.12 |
| a gap | +20 | x1.35 |
| wide open | +35 | x1.7 |

The moment moves the grade: a miss, bad ground, a bad leg or lost footing make it worse. The opening is
**real whether or not anyone has noticed it**, so a lucky guess works. Knowing about it only marks it on
screen and lets disciples aim for it. The chance to see through a technique grows each time it is seen,
and with Scripture. You always know the flaws in your own school's techniques.

## Root, Heart and ground

**Root** is footing. Slick stone, shoves and sweeps wear it down; at nothing, you go down. **Heart** is
nerve. Insults, blood and a master's eyes move it. Everybody stands at a real spot. Walking and crossing
extra ground cost qi by the tile, a step piece carries you part of the way for free, and a hard blow throws people back
into whatever is really there: a pond, a wall, a table. Furniture close to the fight, or between it and the camera, steps
aside for both the view and the rules (`Arena.steps_aside`).

A clever fighter comes in from the side that leaves a hazard behind you, and walks to where one of their secrets comes true.

## Facts

`flow.gd facts(me, foe)` turns the situation into a flat set such as `me:near_water`, `foe:slick`, `ally`, `rain`.
A trick or an answer lists the facts it needs in `when`. To add one, add a row to the JSON. New code is
only needed for a new fact or a new effect.

## Answers

Dodge, block, deflect and taking the hit are always there. Beside them come the answers this blow and this moment
allow, and **Build a response**, which joins one choice each for feet, hands and voice.

## Beasts and groups

Beasts have no duel manners and no five-piece techniques. They give a tell before a big blow and leave an opening after
it. Allies can bait, ride, stand in front of each other and throw each other. A charge you bait into
a wall or a pond stops there, and leaves the beast wide open.

## Giving way (讓招)

In a duel or a spar, a senior two realms above their opponent lets them strike first, and a proud one gives three
moves. A senior who hates you, or is already badly hurt, does not (`flow.gd gives_way`).

## Stories

`story.gd` runs once when a real fight ends. The heaviest moments go to the event feed, the memories and gossip of
those who saw them, and a line of the Chronicle, and a humiliation can become a grudge. Practice fights change nobody.
The battle says a real person has fallen, never that they are dead: `live_battle.gd` decides that, and `disciple.gd die` announces it.

## Not built yet

Putting your own technique together by hand, learning techniques or their flaws from teachers, manuals and Talk To,
and naming or banning techniques.

## Checking it

`tests/test_kungfu.gd` covers the rules. `tools/kungfu_shots.gd` plays fights in the live temple and saves screenshots.
