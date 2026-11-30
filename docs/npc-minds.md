# NPC Minds: "That's SO Xu Li"

*Design doc section. It expands §23 of the Systems Map. Goal: NPCs who can do almost anything a kid would imagine in "a game where you can do everything", and who each do it in a way so recognisably their own that the player predicts them, laughs at them, and says "that's SO Xu Li."*

---

## 0. The two promises

1. **Breadth: they can do everything.** NPCs aren't limited to job, eat and sleep. They sneak out at night, start secret clubs, adopt a crane, try to fly off the mountain with a kite, fall in love, fake their own death, and invent a terrible kung fu style.
2. **Depth: they are someone.** Two NPCs facing the same event do different things. Each one's choice fits who they are, everything the player has seen them do before, and what has happened to them this Season.

Breadth without depth gives you random chaos. Depth without breadth gives you a well-written but small cast. We need both, so the system is built in layers: a **huge, data-driven action library** (§1) chosen by a **layered mind** (§2–§8) that is **pushed hard toward distinct personalities** (§9–§11).

---

## 1. The "Do Everything" Action Library

Every action is a data entry, not hard-coded logic. Adding a new action means adding a file. Each action lists:

- **Requirements:** where, what items, which skill, who else, what time of day.
- **Effects:** on needs, emotions, relationships, the world, and other people's knowledge.
- **Tags:** for example `mischief`, `romantic`, `pious`, `violent`, `secret`, `showy` and `forbidden`. Personality decides how attractive each tag is (§3).
- **Risk:** the chance of being seen, of a precept being broken, of getting hurt.
- **Animation and lines:** how it looks and what gets said in the HD-2D scene.

### Categories, with examples to show the range

**Daily life:** sweep, dust, carry water, chop wood, cook, wash robes, bathe, nap in a sunny spot, sit by the pond, play with temple cats, mend a sandal, write home, read for fun.

**Social:** chat, gossip, confide a secret, flatter, mock, tell a ghost story at night, share food, give a gift, teach a younger disciple, apologise, hold a grudge silently, play go or dice, tell a joke (badly), sing, play the flute, write a poem about someone, swear sworn brotherhood under a peach tree, form a secret society, start a rivalry, make up after a fight.

**Romance and family:** have a crush, leave anonymous gifts, write a love letter (and lose it), arrange a secret meeting at the moon gate, confess, get rejected, plan to elope, get a letter that a parent is ill, have a sibling show up at the gate.

**Mischief:** pranks (sandals nailed to the floor, salt in the tea, a "ghost" in the latrine), sneak out to the village at night, smuggle meat or wine, gamble, hide from chores, fake an illness, climb the bell tower, ring the bell at 3 a.m., draw a moustache on a sleeping elder.

**Martial:** spar, challenge someone to a duel, train secretly at night, train under the waterfall, copy someone's technique by watching, **invent a new technique** (usually terrible), show off in the courtyard, defend a weaker disciple, hold a tournament, fight off bandits, try to break a stone with your head.

**Spiritual:** pray, meditate, fast, take a vow of silence, go on a short pilgrimage, keep a dream diary, claim to have had a vision, try to talk to a ghost, try to become immortal by eating weird pills, have a real breakthrough, have a qi deviation.

**Creative and craft:** carve a figure, paint a scroll, compose music, brew tea, cross-breed herbs, build a kite, build a tiny shrine, invent a machine (usually broken), write a novel about the temple and leave it lying around.

**Adventure:** explore a cave, follow a rumour of buried treasure, hunt a legendary animal, tame and raise an animal (crane, monkey, fox kit, a very large frog), map secret passages, look for the source of the stream, try to see over the mountain.

**Ambition and scheming:** campaign for promotion, curry favour with an Elder, build a faction, plot to become Abbot, sabotage a rival's exam, blackmail someone, forge a letter, frame someone for a theft, steal a manual, **leave to found a sect of their own**.

**Crime and darkness:** steal, poison, assault, arson, betray the temple, cover up an accident, hide a body, practise a forbidden art.

**Big life events:** run away, get expelled, be adopted by a master, inherit something, fall seriously ill, get married (leaving the temple), become a hermit on the back cliff, die, come back as a ghost.

### Multi-person activities
Some actions need several NPCs and form **gatherings** that others can join or watch: a duel with spectators, a dice circle behind the woodshed, a secret meeting, a funeral, a festival performance, a midnight ghost-story session, a search party, a mob going to confront a thief. A gathering is where personalities show most clearly, because you see different people side by side reacting to the same thing.

---

## 2. Architecture: the layers of a mind

```
 Event / perception ─► Knowledge & beliefs (§6)
                          │
                          ▼
                     Appraisal (§4) ◄── Personality (§3), Memory (§5), Relationships
                          │
                          ▼
                    Emotion & mood (§4)
                          │
                          ▼
   Needs ──►  Goal selection (§7) ◄── Long-term ambitions & obsessions (§3, §7)
                          │
                          ▼
              Planning: actions & schemes (§7)
                          │
                          ▼
              Expression: style, lines, animation (§8)
```

Each layer is simple on its own. The variety comes from stacking them.

---

## 3. Personality: who they are

A personality is several kinds of data. Each one gives a different kind of distinctiveness.

**a) Traits.** Numbers on core scales: courage, diligence, pride, greed, piety, sociability, honesty, temper, curiosity, kindness, ambition, humour, vanity and others. These weight every action tag. A high-mischief, low-diligence NPC finds pranks attractive and chores unattractive.

**b) Values.** A ranked list of what matters most to them, such as honour, family, knowledge, the Buddha's way, strength, comfort, beauty, wealth, friendship, freedom or tradition. **Values decide how they judge events and people.** Two equally brave NPCs who value different things will be brave about different things.

**c) Likes, fears and obsessions (tag affinities).** Each NPC has strong feelings about specific **topics**. Topics are tags on objects, people, places and events: `dragon`, `ghost`, `gold`, `fire`, `water`, `cats`, `heights`, `the capital`, `the Abbot`, `alchemy`, `poetry`, `blood`, `foreigners`, `prophecy`, `the colour red`, and so on.
- **Loves:** seeks it out, talks about it, is happy near it.
- **Fears:** avoids it, panics, has nightmares.
- **Covets:** wants to own it.
- **Disdains:** mocks it, ignores it.
- **Obsession:** one topic per NPC (sometimes none) with an extreme weight. It colours how they react to anything carrying that tag.

**This layer is what makes reactions to new things specific.** The game doesn't need a scripted reaction from Xu Li to a dragon artifact. It needs Xu Li to be obsessed with `dragon`, and the artifact to have the `dragon` tag.

**d) Backstory hooks.** Two or three generated facts that explain the tags and get mentioned in dialogue. "Grandmother told her dragon stories every night." "His village burned down." "She was sent here after an embarrassing incident with a magistrate's son."

**e) Quirks and habits.** Small, highly visible, repeated behaviours. Examples: always counts the koi; hums while sweeping; sleeps with a knife; bows too deeply; collects pebbles; talks to objects; eats rice one grain at a time; never sits with their back to a door. Each NPC gets two or three, and the player sees them early and often.

**f) Coping style.** What they do under stress, picked from a list: lash out, hide, joke, pray, work harder, eat, gossip, go quiet, seek a friend, run to the waterfall. It is a fixed "pressure valve" and one of the most recognisable things about a person.

**g) Voice.** A speech profile for their lines: formal or casual, wordy or terse, boastful or humble, a catchphrase or two, and verbal tics. All of it goes through the house broken-translation style, which gives each NPC their own flavour of broken ("This is very fate!" from one person, "Hm. No." from another).

---

## 4. Appraisal and emotion: how events feel

When an NPC notices an event, they appraise it with a few questions, each answered from their personality, memories and relationships:

| Question | Answered by |
|---|---|
| Is this good or bad for my goals and needs? | Needs, current goals |
| Does it match or violate my values? | Values |
| Does it touch something I love, fear, covet or am obsessed with? | Tag affinities |
| Who caused it, and how do I feel about them? | Relationships |
| Is it about me? Does it make me look good or bad? | Pride, vanity, current face |
| Have I seen something like this before? How did it go? | Memory |

Together these produce **emotions** with strengths: joy, fear, anger, shame, pride, envy, awe, disgust, love, grief, curiosity, suspicion. Emotions decay over time, and the leftovers build up into a **mood** that lasts for hours or days.

Emotions raise or lower goals and colour how actions are performed (§8). An angry NPC sweeps angrily, and you can see it.

---

## 5. Memory: what happened to them

- **Episodic memories** are stored with salience: who, what, where, how they felt. Strong emotions make memories stick. Weak ones fade.
- **Opinions** grow from memories. About people: "Brother Pang cheats at dice." About topics: "fire is terrible", from the night of the kitchen fire. About places: "the back cliff is where I saw a ghost".
- **Memories change personality slowly.** Repeated experiences shift traits and tag affinities a little. A timid NPC who survives three crises may become brave. Someone humiliated over and over may become cruel. This is how NPCs **grow** during a Season.
- **Memories become stories.** Strong memories get told at meals and at night, retold with exaggeration by gossips, and become temple legend ("That's the time Little Bao fought the bear." It was a badger.).

---

## 6. Knowledge, secrets and beliefs

NPCs don't know everything. Each one has a **belief store**: what they think is true about the world and about other people.

- **Perception:** sight lines, hearing (through paper walls!), smell tags, light and darkness.
- **Communication:** gossip passes beliefs along, with distortion based on the teller's honesty, imagination and grudges.
- **False beliefs** are normal. They can be wrong about who stole the bowl, believe a rumour, or be fooled by a disguise.
- **Secrets** are beliefs an NPC protects: their own crime, a crush, a hidden-heart objective, someone else's secret they're keeping (or using as leverage).
- **A simple model of other minds:** NPCs track "what I think X knows" so they can lie, hide things, keep secrets, set someone up, or worry about being found out. This is what makes schemes and betrayal possible.

---

## 7. Goals, ambitions and schemes: what they want and how they get it

**Three time scales.**

| Scale | Examples | Source |
|---|---|---|
| **Moment** | Eat, flee the fire, answer an insult, pet the cat | Needs, emotions, stimuli |
| **Day** | Finish chores, practise the new form, apologise to Sister Mei, sneak to the village tonight | Schedule, mood, relationships |
| **Season** (ambitions) | Become an Inner Disciple, win the tournament, find out what's in the Forbidden Shelf, get Brother Jun expelled, raise a crane, write the great temple novel, prove ghosts are real | Personality, backstory, obsession |

**Ambitions are generated** from personality and backstory at the start of a Season, and new ones appear from events (being humiliated by someone can create "beat them in a duel before the Season ends"). Each NPC has one or two ambitions at a time. Ambitions are where the "child's imagination" actions live: no adult designer would give an NPC "teach the temple goat kung fu", but a generator mixing `curious + humorous + loves animals + ambitious` might.

**Action selection: utility plus planning.**
1. Each candidate goal gets a **score** from urgency (needs, emotions), personality fit (trait and tag weights), opportunity (is it possible right now?) and risk tolerance.
2. The winning goal is turned into a **plan**: a sequence of actions from the library that reaches it (go to the kitchen, wait until the cook leaves, take the wine jar, hide it in the woodshed).
3. **Schemes** are long plans with several steps, other people involved, and secrecy. Examples: recruiting accomplices, collecting blackmail, setting up an alibi. They can be discovered halfway through.
4. **Interrupts.** Big events (fire, a scream, the ancient dragon artifact arriving) can override everything, but *how* someone responds still runs through personality.

**Personality in planning.** Different personalities reach the same goal by different routes. Goal: "get the wine jar back from the cook". The honest NPC asks. The proud one demands it. The sneaky one steals it at night. The charming one trades for it. The cowardly one gets a friend to do it. The player sees the method as much as the goal.

---

## 8. Expression: making personality visible

All this simulation is wasted unless the player can **see** it. In HD-2D, with small sprites, personality has to come through clearly:

- **Action style.** The same action has several animation variants: sweeping lazily, angrily, joyfully or meticulously. Walking with a swagger, a shuffle, a skip or a sneak.
- **Emote bubbles** over heads, in the style of classic 2D RPGs: `!`, `?`, `…`, a heart, an angry vein, a sweat drop, a lightbulb.
- **Barks.** Short spoken lines that pop up during actions, in each NPC's voice (§3g).
- **Personal spaces.** Each NPC decorates their bed area by personality: a pebble collection, a forbidden novel under the pillow, a shrine to their mother, a hidden jar of chilli oil.
- **Signature moves.** In a fight each NPC favours certain techniques and fights in their own style (dirty, showy, defensive, reckless).
- **Thought peeks** (optional mechanic): an outer disciple with high empathy, or an item, lets the player see a one-line badly translated thought ("Brother Pang is think: this bowl is more expensive than it look.").

---

## 8b. Yaoguai minds

A yaoguai disciple (rare, see Systems Map §15) runs the same mind as everyone else with one extra layer: a **hidden nature**.
- **Instincts:** a creature need (hunger for qi, for meat, for moonlight, for shiny things) that grows over time and pushes for actions that risk exposure.
- **Fears and weaknesses:** the Great Bell, talismans, certain incense, dogs, mirrors.
- **A secret identity to protect:** the theory-of-mind layer (§6) tracks who might suspect them, so they act on it (avoiding the relic keeper, making friends with the Discipline Elder).
- **An attitude** generated like a personality spike: predatory, frightened, mischievous or sincerely trying to become human. A kind yaoguai who keeps saving people is one of the best stories the system can tell.



Random numbers on trait scales give you a crowd of average people. To get "that's SO Xu Li" we deliberately push the generator toward strong, readable characters:

1. **Spikes, not averages.** Each NPC gets **two or three extreme traits or affinities** and middling values elsewhere. People are remembered by their extremes.
2. **A one-line hook.** Every generated NPC has to be describable in one sentence, built from their spikes: "the dragon-obsessed liar who would die for her friends". If the generator can't write a coherent hook, it rerolls.
3. **Cast balancing.** When generating the cast, score each new NPC against everyone else and reject ones too similar. Make sure the temple has a spread: a bully, a coward, a saint, a schemer, a dreamer, a clown, a grump, a romantic, a zealot. These aren't fixed archetypes. They're coverage targets, and the generator fills them with unique combinations.
4. **Contradictions on purpose.** One planned contradiction per NPC makes them feel human: a brave fighter afraid of cats, a pious monk who gambles, a bully who secretly feeds the stray dog. Contradictions produce the most memorable moments.
5. **Consistency over randomness.** Lower the randomness in choices for spiked traits. Xu Li should almost always respond to dragons the same way. Surprise comes from **new situations** and **growth** (§5), not from dice.
6. **Out-of-character moments need a reason.** When an NPC acts against type (the coward runs into the fire), the game makes the reason visible: a bark, a memory flashback ("Little Bao remember his sister.") or a gossip line later. These become the best stories of the Season.

---

## 10. Teaching the player who people are

The player has to *learn* a character before "that's so them" can happen.

- **Introductions by behaviour.** In the first days of a Season, a **spotlight director** looks for moments that show off each NPC's spikes and habits near the player. Xu Li is seen talking to a stone dragon roof ornament on day one.
- **Repetition.** Quirks and habits repeat often and look the same each time.
- **Other people's opinions.** NPCs gossip about each other's personalities ("Xu Li? She is all the time dragon, dragon, dragon. Very strange girl.").
- **The Disciple Register.** An in-game journal that fills in as the player watches people: their known likes, fears, habits, quotes and memorable moments, written in the broken-translation tone. Entries stay blank until the player sees them.
- **Prediction rewards** (optional). The player can guess what someone will do, and if they're right they get a small bonus or a satisfying "I knew it!" moment.

---

## 11. Worked example: the Ancient Dragon Treasure

A foraging party brings back a coiled bronze dragon with jade eyes, found in a collapsed shrine. Its tags: `dragon`, `ancient`, `treasure`, `jade`, `relic`, `possibly cursed`, `foreign style`.

The relic keeper puts it in the Relic Room. Here is how the generated cast reacts. None of this is scripted. It all comes from the layers above.

**Xu Li** (outer disciple, 16). *Hook: "the dragon-obsessed liar who would die for her friends."*
- Spikes: obsession `dragon`; curiosity very high; honesty low; loyalty very high. Quirk: talks to objects. Coping style: makes up stories.
- Backstory: her grandmother told dragon stories every night.
- **Reaction:** joy and awe at full strength, plus a huge spike in curiosity. Her ambition changes to "Understand the dragon."
  - She hovers outside the Relic Room all day and is scolded for skipping chores.
  - At night she sneaks in (picking the lock, since honesty is low and curiosity overrides fear), sits with it and **talks to it**, as her quirk says.
  - She gives it a name, "Old Grandfather Lung", and leaves it a bowl of congee.
  - Next morning she tells everyone at breakfast that **the dragon talked to her** (a made-up story, her coping style). The gossip spreads.
  - If someone tries to sell it, she plans to steal it "to protect it", and recruits her closest friend.
- *The player: "That's SO Xu Li."*

**Brother Pang** (inner disciple). *Hook: "the smiling merchant's son who measures everything in silver."* Spikes: greed, charm.
- **Reaction:** he works out its value immediately ("Is maybe worth one whole village."), suggests to the Quartermaster that the temple "keep it safe by selling", and quietly contacts a merchant at the gate.

**Elder Mu** (Discipline Elder). *Hook: "the iron-backed traditionalist who fears what he cannot understand."* Spikes: values tradition, fears `curse`, piety high.
- **Reaction:** fear and disgust. He demands it be **sealed with talismans or buried**. He bans disciples from the Relic Room, which only makes Xu Li more determined.

**Little Bao** (outer disciple, 12). *Hook: "the scaredy-cat who is secretly braver than anyone."* Spikes: courage very low, kindness high. Contradiction: brave when friends are in danger.
- **Reaction:** he won't walk past the Relic Room and has a nightmare. But if Xu Li is caught in a cursed incident, he is the one who runs in to pull her out.

**Sister Wen** (copyist). *Hook: "the quiet scholar who trusts books over people."* Spikes: values knowledge, sociability low.
- **Reaction:** she spends three nights in the Scripture Pavilion researching the style and finds a reference to the shrine. Now she *knows* what the artifact does, and she tells no one, or only the person she trusts.

**Brother Hao** (the clown). Spikes: humour, vanity.
- **Reaction:** he puts on a "dragon dance" in the courtyard wearing a bedsheet. It's funny until Elder Mu sees it.

One object, six recognisable people, and the beginnings of four storylines (a theft, a ban, a mystery and a friendship moment), with no hand-written script.

---

## 12. Optional: using a language model for dialogue

A language model could write NPC barks and conversations on the fly from their personality data, which would greatly increase variety. If we try it:
- The **simulation decides everything** (actions, outcomes, what people know). The language model only writes the *words*, from a structured summary of the situation.
- Keep it **optional and replaceable** with hand-written templates. There are real costs: response time, running costs or local hardware needs, and less control over consistency and tone.
- The broken-translation style would need careful prompting and testing.

Recommendation: build with templates first, and test a language model for barks later as an experiment.

---

## 13. Technical notes

- **Data-driven.** Actions, traits, tags, quirks, ambitions and voice lines all live in data files (JSON or Godot/Unity resources), so content can grow without code changes.
- **Utility AI plus a planner.** Utility scoring picks goals. A lightweight planner (goal-oriented action planning, or hand-built task networks for the common cases) builds action sequences. This is a proven approach in simulation games.
- **Level of detail.** NPCs on screen get full simulation. Off-screen NPCs run a cheaper version: needs and goals update every few game minutes, and outcomes are resolved abstractly ("Brother Pang spent the afternoon at dice: lost 20 coin, grudge against Brother Jun +1").
- **Debug view.** A developer overlay showing each NPC's top goals, emotions and current plan. It's essential for tuning and also great for making devlog videos.

---

## 14. Build order

1. **Needs, schedule, basic action library, utility scoring.** NPCs live a day.
2. **Traits and tag affinities, appraisal and emotion, expression** (barks, emotes, animation variants). NPCs feel different.
3. **Memory and relationships.** NPCs remember and hold grudges.
4. **Knowledge and gossip.** NPCs can be wrong, keep secrets and spread rumours.
5. **Ambitions, schemes, multi-person gatherings.** NPCs pursue big wants and plot.
6. **Distinctiveness generator, spotlight director, Disciple Register.** The player learns who people are.
7. **Growth and out-of-character moments.** NPCs change across the Season.

Test at each step by generating a cast, running a simulated week, and reading the event log: *could you tell the NPCs apart from the log alone?* If not, push the spikes harder.
