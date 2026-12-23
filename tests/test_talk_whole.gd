extends "res://tests/lib/talk_case.gd"
## Answers that fit what was said, the right hour for things, and what a whole talk leaves behind.


func _hear(from, idea: Dictionary) -> Dictionary:
	c.active.pending = []
	var rec: Dictionary = c.say(from, n if from == p else p, one(idea), c.active)
	c.active.pending = []
	return rec


func _options(who, sp, rec: Dictionary) -> Array:
	return c.answers.options(who, sp, rec.line.ideas[0], c.active)


func test_thanks_for_a_kind_word_is_not_thanks_for_work() -> void:
	talk()
	_hear(p, {"i": "praise", "for": {"f": "quality", "what": "kind"}})
	var thanks := _hear(n, {"i": "thank", "for": {"f": "kind_words"}, "re": {"n": 0, "k": 0}})
	assert_eq(_options(p, n, thanks), ["meant_it", "nod"])
	var asked := _hear(n, {"i": "ask", "topic": {"on": "line", "ask": "catch"}, "re": {"n": 0, "k": 0}})
	assert_eq(c.answers.answer(p, n, asked.line.ideas[0], c.active).claim.what, "no_catch")


func test_keeping_something_private_says_so_once() -> void:
	talk()
	var text: String = c.words.line(one({"i": "refuse", "reason": "private"}), n, p)
	assert_true(text in c.Data.file("words").lines.refuse.private, text)
	assert_false("decline" in c.Data.intent("ask").replies)


func test_people_can_be_asked_what_keeps_them_awake() -> void:
	talk()
	var q := {"i": "ask", "topic": {"on": "person", "who": n.id, "ask": "awake"}}
	assert_eq(c.pieces.idea_problem(q, p, n, {}), "")
	n.hunger = 0.9
	n.mind.emo.grief = 0.0
	n.mind.emo.fear = 0.0
	assert_eq(c.words.clause(c.answers.answer(n, p, q, c.active).claim, n, p), "an empty stomach keeps me awake")


func test_nobody_opens_their_heart_in_the_middle_of_the_night() -> void:
	n.mind.crush_id = friend.id
	n.rel_to(friend.id).affection = 0.9
	s.total_minutes = floorf(s.total_minutes / 1440.0) * 1440.0 + 180.0
	assert_true(c.openers._night())
	for i in 20:
		var l: Dictionary = c.openers.line_for(n, friend, {"log": []})
		assert_true(l.ideas.back().i in ["greet", "ask", "share", "comfort", "encourage", "advice"], str(l))


func test_a_good_talk_counts_as_a_whole() -> void:
	talk()
	for d in [p, n]:
		d.traits.humour = 1.0
		d.traits.imagination = 1.0
	for i in 2:
		_hear(p, {"i": "praise", "for": {"f": "quality", "what": ["kind", "brave"][i]}})
		_hear(n, {"i": "thank", "for": {"f": "kind_words"}})
	assert_eq(c.opinions.how_it_went(c.active), 1)
	var before: float = p.rel_to(n.id).affection
	c.finish()
	assert_gte(float(p.rel_to(n.id).affection), before + 0.04)
	assert_true(s.feed.filter(func(e): return e.has("talk")).back().text.contains("good talk") or n.mind.memories.any(func(m): return str(m.text).contains("good talk")))


func test_a_nod_in_passing_is_not_a_conversation() -> void:
	talk()
	_hear(p, {"i": "praise", "for": {"f": "quality", "what": "kind"}})
	_hear(n, {"i": "thank", "for": {"f": "kind_words"}})
	assert_eq(c.opinions.how_it_went(c.active), 0)


func test_the_second_training_together_needs_no_speech() -> void:
	c.history.remember(n, p, "practice", "our training")
	assert_false(c.history.recent(n, p).is_empty())
	c.history.entries.clear()
	c.history.remember(n, p, "practice", "our training")
	c.history.entries[n.id][0].spoken = true
	c.history.remember(n, p, "practice", "our training")
	assert_true(c.history.recent(n, p).is_empty())
