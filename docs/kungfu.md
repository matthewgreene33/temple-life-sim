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
| `scripts/kungfu/learning.gd` | lessons, who can teach whom, and techniques people make themselves |
| `scripts/ui/kungfu_panel.gd` | Your kung fu (U): what you know, what you bring, and the bench for making one |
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
into whatever is really there: a pond, a wall, a table. Tall things between the fight and the camera step
aside for both the view and the rules (`Arena.steps_aside`). Everything else stays.

## The scene is real

A line of text about a thing needs the thing. `Arena.LOOSE` lists what can be kicked, thrown or smashed (tables, benches,
crates, barrels, jars, paper screens, training dummies); anything else solid is `HEAVY` and behaves like a wall.

- `Arena.send` moves a thing for this fight: it lands somewhere and stands there, or it breaks and leaves rubble. The battle view flies the object itself across the yard (`_fly_thing`).
- In a real fight `Arena.settle` then changes the temple through `structures.gd`: `wreck`, `shift_object`, `damage_tile`. The Hall of Works mends what broke. Practice fights (F6) never change the temple.
- Walls take real damage from bodies and beasts, and a hard enough blow goes through a paper screen.
- Somebody knocked into a pond stands in it until their next turn, and their robe is wet in the Season.
- Dirt, stones, water, a scabbard or a bucket must be there to be thrown, and are used up.
- `prop_placer.gd` sets out a few tea tables in the yard, and the battle view prefers a spot with something in it.

## Lost limbs

A severed arm or leg is gone for good (`disciple.gd lose_limb`): it never heals, and the next fight starts without it.
`flow.gd unable` says which techniques a body can no longer throw: kicks and leaps need both legs, some strikes need
both arms. Losing a leg also slows the bar. Disciples only maim each other in a fight to the death or out of a grudge.

A clever fighter comes in from the side that leaves a hazard behind you, and walks to where one of their secrets comes true.

## Facts

`flow.gd facts(me, foe)` turns the situation into a flat set such as `me:near_water`, `foe:slick`, `ally`, `rain`.
A trick or an answer lists the facts it needs in `when`. To add one, add a row to the JSON. New code is
only needed for a new fact or a new effect.

## Answers

Dodge, block, deflect and taking the hit are always there. Beside them come the answers this blow and this moment
allow, and **Build a response**, which joins one choice each for feet, hands, what is around you (`scene`) and voice.

Every ready-made answer is only a shortcut: its `pieces` are the feet, hands and scene it is made of, and building those
pieces gives you the same answer. A new answer needs pieces no other answer has, and `test_kungfu.gd` checks it.

No answer should always work. Three things see to that:

- **Habits:** leaning on the same feet or hands again costs odds each time (`HABIT`).
- **Feints (虛招):** a technique can be a lie. A clever answer given to a feint usually fails, and calling it (**Read**)
  catches the liar wide open. Calling a real blow a feint makes you late. A defender may notice something wrong, more
  often against somebody who has lied before, and the feeling is sometimes mistaken. Block and deflect don't care.
  A feint takes exactly `FEINT_COST` on top of the technique, and is refused if the two together would go past `DEBT`.
  The battle screen shows the total before you choose it.
- **Knowing a technique:** when you have seen through it, its feints don't fool you and being weaker than its owner
  doesn't count against your answer (`edge`). Openings also hurt by a share of full health (`OPEN_BITE`), so a throat
  left open is the same on a master. Studying somebody is how a junior beats a senior.

## Beasts and groups

Beasts have no duel manners and no five-piece techniques. They give a tell before a big blow and leave an opening after
it. Allies can bait, ride, stand in front of each other and throw each other. A charge you bait into
a wall or a pond stops there, and leaves the beast wide open. A beast moves oftener the more people it faces
(`beastPack`), and smashes the furniture it walks through. Five strong disciples usually win. Five novices usually do not.

## Giving way (讓招)

In a duel or a spar, a senior two realms above their opponent lets them strike first, and a proud one gives three
moves. A senior who hates you, or is already badly hurt, does not (`flow.gd gives_way`).

## Stories

`story.gd` runs once when a real fight ends. The heaviest moments go to the event feed, the memories and gossip of
those who saw them, and a line of the Chronicle, and a humiliation can become a grudge. Practice fights change nobody.
The battle says a real person has fallen, never that they are dead: `live_battle.gd` decides that, and `disciple.gd die` announces it.

## Not built yet

Learning techniques from manuals, hearing about a flaw through gossip, techniques made as counters, and
banning techniques.

## What a technique does (`tech_stats.gd`)

Plain fights (`flow.plain`, what the game plays) use these. Every technique has numbers a player can plan with. They are read from its pieces, so one made at the bench or
saved long ago follows the same rules.

- **Type** comes from the strike, and decides which reaction works. Swift is hard to dodge and easy to block. Heavy goes
  through a block and is easy to dodge. Twisting (blades only) slips round a deflect. Steady has no bad answer.
- **Effect** is one condition: off balance, slowed, bleeding or guard broken. It comes from the qi, or from the strike
  when the qi has none. A dodge avoids it. A block stops damage but not the effect. A deflect stops both, unless the
  blow is Twisting. Earth and Heaven effects are stronger.
- **Best against** comes from the step: half as much damage again in the right moment. One technique makes the moment
  and another uses it, and `Tech.known_by` picks sets that go together.
- **The stance** is what is left afterwards: a better chance to dodge, or less damage taken, until the next turn. The flaw
  says what is left open.

`Stats.card(t)` puts all of it in words, `short` for a button and `text` for a panel. `Stats.choose` is how disciples
think ahead. A piece may only promise something a fight applies.

## Learning and making

- **Who knows what.** `Tech.all_known` is a person's school techniques plus whatever they made, were taught
  or copied. `Tech.known_by` is the part they bring to a fight, as many as Scripture allows for the hands and again
  for the blade. Until somebody chooses, it is their best. Once they equip or unequip anything (`Learning.equip`,
  `unequip`), it is exactly what they chose (`kungfu_carry` with a `Tech.PICKED` marker), and empty places stay empty.
  A new technique only ever fills an empty place. It never pushes another out.
- **Lessons.** Teaching is an ordinary act in Talk To (`{"a": "form", "id": ...}`), so it can be requested,
  offered, bargained for with coins, promised, or traded for another technique. `Learning.price` is how much it
  goes against the grain: quality, loyalty to the school, pride in one's own invention. A yes sends both to
  practise for half an hour. One lesson a day for each technique, and training alone finishes a half-learned one.
  The student is told the flaw. `Learning.why_not` says why a technique can't be taught, and Talk To shows it.
- **Heaven** techniques go to one living heir at a time (`kungfu_heir`).
- **Onlookers** learn from a lesson too, which leads to copying. A school's own people resent its techniques
  going to an outsider, and the proud envy whoever is shown an Earth or Heaven one.
- **Making one** takes an hour and uses stance, step, strike and qi from techniques the maker knows. The maker
  chooses the flaw from those the pieces lean to, so always knows it. Quality comes from Scripture,
  imagination, realm and luck. If it has a secret, the moment comes from where it was made: in the rain,
  beside water, at night. One a day. Disciples do the same through the mind system's `invent_technique`.
- Someone who meets their own invention, copied, in another's hands takes it personally (`story.gd`).

`tests/test_kungfu.gd` covers the rules. `tools/kungfu_shots.gd` plays fights in the live temple and saves screenshots.
`tools/kungfu_panel_shot.gd` photographs the Your kung fu window.
