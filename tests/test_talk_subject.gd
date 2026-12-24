extends "res://tests/lib/talk_case.gd"
## A question gets a real answer, a clear refusal, or an honest "I do not know" about the thing asked.

const ELDER := {"on": "suppose", "ask": "do", "e": "elder_asks"}


func _asked_about_friend() -> void:
	talk()
	var q := ELDER.duplicate()
	q.who = friend.id
	c.say(n, p, one({"i": "ask", "topic": q}), c.active)


func _saw_theft() -> void:
	s.word._incident(friend, "theft", "steal a hairpin", null, {})["witnesses"].append(n.id)


func _why(ask := "what_happened") -> Dictionary:
	return c.answers.answer(n, p, {"i": "ask", "topic": {"on": "line", "ask": ask}, "re": {"n": 0, "k": 0}}, c.active)


func _about(ask: String) -> Dictionary:
	return {"i": "ask", "topic": {"on": "person", "who": friend.id, "ask": ask}}


func test_what_happened_brings_out_what_is_behind_the_question() -> void:
	_saw_theft()
	n.rel_to(friend.id).affection = 0.0
	_asked_about_friend()
	for ask in ["why", "what_happened"]:
		var a := _why(ask)
		assert_eq([a.claim.who, a.claim.what], [friend.id, "theft"], ask)


func test_a_friend_says_clearly_that_they_will_not_tell() -> void:
	_saw_theft()
	n.rel_to(friend.id).affection = 0.8
	n.rel_to(p.id).affection = 0.0
	n.traits.loyalty = 0.9
	_asked_about_friend()
	var a := _why()
	assert_eq(a.claim.what, "wont_say")
	assert_true(friend.short_name() in c.words.clause(a.claim, n, p))


func test_an_idle_question_is_owned_up_to() -> void:
	_asked_about_friend()
	assert_eq(_why().claim.what, "only_wondered")


func test_not_knowing_names_the_thing_and_somebody_to_ask() -> void:
	n.dorm = "elsewhere"
	talk()
	var said: Dictionary = c.answers.build("dunno", n, p, _about("last_night"), {"n": 0, "k": 0}, c.active)
	var text: String = c.words.clause(said.claim, n, p)
	assert_true(friend.short_name() in text and "last night" in text, text)
	assert_true("Ask " in text, text)
	assert_eq(c.pieces.idea_problem(said, n, p, _about("last_night")), "", "it can be built by hand too")


func test_a_room_mate_knows_if_the_bed_was_empty() -> void:
	n.dorm = friend.dorm
	talk()
	var a: Dictionary = c.answers.answer(n, p, _about("last_night"), c.active)
	assert_true("slept the whole night" in a.claim.text, str(a))
	assert_false(c.facts.is_lie(n, a.claim))


func test_a_hard_voice_opens_a_timid_mouth_and_closes_a_proud_one() -> void:
	n.traits.courage = 0.0
	n.traits.pride = 0.0
	var timid: float = c.answers.press(n, p, {"reason": "duty"}, 2)
	n.traits.courage = 1.0
	n.traits.pride = 1.0
	assert_true(timid > c.answers.press(n, p, {"reason": "duty"}, 2) + 0.4)


func test_i_will_not_say_does_not_turn_into_i_saw_nothing() -> void:
	talk()
	c.say(n, p, one({"i": "inform", "claim": {"p": "stock", "what": "wont_say", "on": {"ask": "seen", "who": friend.id}}}), c.active)
	assert_true(c.answers._clash(n, c.active, {"i": "inform", "claim": {"p": "stock", "what": "no_idea", "on": {"ask": "secrets", "who": friend.id}}}))
