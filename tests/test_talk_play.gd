extends "res://tests/lib/talk_case.gd"
## Riddles, stories and embellishments people make up, and what the speaker is told about their own line.
const Play = preload("res://scripts/talk/play.gd")

const FROG := {"made": true, "answer": "frog", "one": "wet", "two": "legs", "three": "bows"}


func _tale() -> Dictionary:
	return c.play.new_story(p, n, _dice(7))


func _dice(number: int) -> RandomNumberGenerator:
	var d := RandomNumberGenerator.new()
	d.seed = number
	return d


func test_your_feelings_are_yours_to_say() -> void:
	talk()
	p.mind.emo.clear()   # the numbers inside say nothing
	for r in Data.rows("feelings"):
		var l := one({"i": "share", "feeling": r.id})
		if c.problem(l) == "":
			assert_eq(c.marks(l, p, n), [], r.id)
	assert_eq(c.marks(one({"i": "share", "feeling": "happy", "mean": false}), p, n), ["NOT MEANT"])


func test_only_the_untrue_part_is_marked() -> void:
	talk()
	var l := {"ideas": [{"i": "share", "feeling": "happy"},
		{"i": "inform", "join": "and", "claim": {"p": "did", "who": friend.id, "what": "theft", "src": "saw", "made": true}}], "tone": 0, "volume": 1, "all": false}
	assert_eq(c.problem(l), "")
	var rows: Array = c.idea_marks(l, p, n)
	assert_eq(rows[0], [])
	assert_eq(rows[1][0][0], "LIE")
	assert_true("own eyes" in rows[1][0][1], rows[1][0][1])
	var whole: String = c.words.line(l, p, n)
	assert_eq("".join(PackedStringArray(c.words.segs)), whole)


func test_every_thing_has_clues_and_every_clue_a_thing() -> void:
	var used := {}
	var ids := Play.rows("clues").map(func(r): return r.id)
	for r in Play.rows("things"):
		assert_true(r.tags.size() >= 3, r.id)
		for tag in r.tags:
			assert_true(tag in ids, "%s: %s" % [r.id, tag])
			used[tag] = true
	for id in ids:
		assert_true(used.has(id), "no thing fits " + id)


func test_a_riddle_of_your_own_is_guessed_and_judged() -> void:
	talk()
	assert_eq(c.problem(one({"i": "riddle", "riddle": {"made": true}})) != "", true, "it needs an answer and clues")
	n.traits.imagination = 1.0
	n.traits.curiosity = 1.0
	assert_eq(c.play.guess(n, p, FROG), "frog", "a sharp head works it out from the clues")
	assert_true(c.play.fit(FROG) >= Play.FAIR)
	var nonsense := {"made": true, "answer": "frog", "one": "bows", "two": "proud", "three": null}
	assert_true(c.play.fit(nonsense) < Play.FAIR)
	assert_eq(c.problem(one({"i": "riddle", "riddle": nonsense})), "", "nonsense is allowed")
	say(one({"i": "riddle", "riddle": FROG}))
	var mine: Array = c.active.log.filter(func(r): return r.speaker == p.id)
	assert_true("What am I?" in mine.back().text, mine.back().text)


func test_a_story_of_your_own_with_three_embellishments() -> void:
	talk()
	var d := {"i": "story", "memory": _tale()}
	for k in Play.EXTRA:
		d[k] = c.play._embellishment(p, n, _dice(k.length()))
	assert_eq(c.problem(one(d)), "")
	assert_eq(c.marks(one(d), p, n), ["TALL TALE"], "a tall tale is not a lie")
	n.traits.humour = 1.0
	n.traits.imagination = 1.0
	n.traits.pride = 0.2
	say(one(d))
	assert_eq(c.play.tales[n.id].size(), 1, "somebody who liked it remembers it")
	var again: Dictionary = c.play.retell(n, friend, _dice(1))
	assert_eq(again.memory, d.memory)
	assert_eq(int(again.heard), p.id)
	assert_true(c.play.retell(n, p, _dice(1)).is_empty(), "nobody tells you your own story back")


func test_surprise_me_always_gives_something_you_can_say() -> void:
	talk()
	var dice := _dice(3)
	for i in 40:
		for id in ["riddle", "story"]:
			var l := one(c.play.surprise({"i": id}, p, n, dice))
			assert_eq(c.problem(l), "")
			assert_false("{" in c.words.line(l, p, n), c.words.line(l, p, n))


func test_a_grudge_alone_does_not_invent_a_theft() -> void:
	n.rel_to(friend.id).grudge = 0.6
	assert_eq(c.openers._wrong("blame", n, friend), {"f": "nothing"})
	assert_true(c.pieces._wrongs("blame", p, n).any(func(r): return r[1].get("claim", {}).get("what", "") == "theft"), "the player may still invent one")


func test_you_can_only_offer_the_coins_you_have() -> void:
	talk()
	p.coins = 1
	var offer := func(count): return one({"i": "offer", "give": {"a": "coin", "n": count}})
	assert_eq(c.problem(offer.call(1)), "")
	assert_ne(c.problem(offer.call(2)), "")
