# NPC mind data

Everything an NPC can want, fear, do or say lives here, so content grows without code changes
(npc-minds.md §13). The code is in `scripts/mind/`.

- `personality.json`: traits and their hook phrases, values, topics, backstory hooks, how traits
  make action tags attractive (`tag_traits`), emotions (decay, emote, adverb, which tags they pull
  toward), needs, coping styles, growth rules, voices, archetype coverage targets, contradictions.
- `quirks.json`: habits with the barks they produce and the actions they make more likely.
- `ambitions.json`: Season ambitions. Each step lists methods; the person picks the one that fits.
- `actions/*.json`: the action library. Any `.json` file here holding an array is loaded.

## Adding an action

```json
{"id": "feed_koi", "name": "Feed the koi", "cat": "daily",
 "tags": ["kind", "comfort"], "topics": ["animals", "water"],
 "where": "well", "when": "free", "mins": 10,
 "needs": {"comfort": 0.2}, "emo": {"joy": 0.1},
 "text": "Feeding the koi", "lines": ["Eat, fat fish, eat."],
 "log": "{who} feeds the koi."}
```

Fields (all optional except `id`): `where` (courtyard, well, nap, board, gate, woodshed, kitchen,
hall, refectory, bed, dorm, training, quiet, here, partner, near_partner, partner_bed, crush_bed,
near_crush, obsession, room:<id>, room:duty), `when` (free, day, evening, night, chores, any),
`partner` (friend, rival, crush, anyone, younger, elder, sleeper, strongest, strongest_peer,
bullied, rival_or_anyone, anyone_not_rival, friend_not_member, secret_target), `partner_emo`,
`rel` / `self_rel` (affection, respect, grudge), `secret`, `forbidden`, `risk`, `cover` (what
onlookers think), `partner_lines`, `skill`, `partner_skill`, `fame`, `values`, `rumour` (`text`,
`grander` versions for each retelling, `juicy`, `valence`), `memory` (`text`, `partner_text`,
`salience`, `tags`, `partner_tags`), `gathering` (`max`, `watch_text`, `join_emo`, `join_needs`,
`members_only`), `req` (`min`/`max` traits, `crush`, `obsession`, `rival_grudge`, `has_pet`...),
`outcome` (a special handler in `mind_system.gd` → `_outcome`), `once_per_day`, `once_per_partner`.
Text can use `{who}`, `{partner}`, `{partner_name}`, `{topic}`, `{pet}`, `{rival}`, `{crush}`,
`{room}`, `{focus}`, `{society}`.

`tests/test_minds.gd` checks every tag, emotion, need and referenced action exists.
Run `godot --headless --path . -s res://tests/dump_season.gd -- --seed=77 --days=3` to read a
simulated feed and check that the cast can be told apart from the log alone.
