extends "res://tests/lib/talk_case.gd"
## Small talk: anything somebody mentions can be asked about, shared or argued with, and it is remembered.
const FROGS := {"p": "likes", "what": "frogs"}


func _hear_from_n(idea: Dictionary) -> void:
	c.say(n, p, {"ideas": [idea], "tone": 0, "volume": 1, "all": false}, c.active)
	c.active.pending = []


func _ids() -> Array:
	return c.quick_replies().map(func(r): return r.id)


func _quick(id: String) -> Dictionary:
	for r in c.quick_replies():
		if r.id == id:
			return {"ideas": [r.idea], "tone": 0, "volume": 1, "all": false}
	return {}


func test_somebody_likes_frogs() -> void:
	p.mind.affinity.erase("frogs")
	n.mind.affinity["frogs"] = {"kind": "love", "w": 0.8}
	talk()
	_hear_from_n({"i": "inform", "claim": {"p": "likes", "who": n.id, "what": "frogs"}})
	for id in ["me_too", "not_for_me", "ask_taste", "ask_subject", "ask_subject2"]:
		assert_true(id in _ids(), "you can answer with " + id)
	var labels: Array = c.quick_replies().map(func(r): return r.label)
	assert_true("Say you like frogs" in labels, str(labels))
	var before: float = n.rel_to(p.id).affection
	var answer: Dictionary = say(_quick("ask_subject"))
	assert_eq(answer.line.ideas[0].get("subject", ""), "frogs", answer.text)
	assert_true(n.rel_to(p.id).affection > before, "being asked about frogs is nice")
	assert_true("I like frogs too" in c.words.line(_quick("me_too"), p, n) or _quick("me_too").is_empty())
	say(one({"i": "ask", "topic": {"on": "idea", "what": "frogs", "ask": "q1"}}))
	assert_true(c.history.entries.get(n.id, []).any(func(m): return m.kind == "interest" and m.other == p.id), "and they remember who asked")
	assert_true("chat_back" in _ids() or "ask_subject" in _ids(), "the talk can go on: " + str(_ids()))


func test_you_decide_what_you_like() -> void:
	p.mind.affinity.erase("frogs")
	talk()
	var yes := one({"i": "inform", "claim": {"p": "likes", "who": p.id, "what": "frogs", "made": true}})
	assert_eq(c.marks(yes, p, n), [], "your tastes are never a lie")
	say(yes)
	assert_true(p.mind.loves("frogs"), "now your disciple likes frogs")
	assert_true("frogs" in n.mind.interests_known_about(p.id), "and they know it")
	var no: Dictionary = yes.duplicate(true)
	no.ideas[0].claim["not"] = true
	assert_eq(c.marks(no, p, n), [])
	var rec: Dictionary = c.say(p, n, no, c.active)
	assert_true(rec.heard[n.id][0].get("changed_mind", false), "they notice you said the opposite before")
	assert_false(p.mind.loves("frogs"))


func test_enough_good_words_win_somebody_over() -> void:
	n.mind.affinity.erase("frogs")
	n.mind.topic_op.erase("frogs")
	talk()
	for r in c.small.remarks("frogs"):
		if not r[1].begins_with("bad"):
			c.small.hear(p, n, {"i": "chat", "subject": "frogs", "remark": r[1]}, {})
			c.small.hear(p, n, {"i": "chat", "subject": "frogs", "remark": r[1]}, {})
	assert_true(n.mind.loves("frogs"), "they have come to like frogs: %s" % n.mind.topic_op.get("frogs"))


func test_everything_people_say_about_themselves_can_be_picked_up() -> void:
	talk()
	for ask in ["home", "work", "training", "rest", "health", "wants", "likes"]:
		var d: Dictionary = c.answers.answer(n, p, {"i": "ask", "topic": {"on": "person", "who": n.id, "ask": ask}}, c.active)
		if d.is_empty():
			continue
		c.active.log.clear()
		_hear_from_n(d)
		assert_true("ask_subject" in _ids() or "ask_taste" in _ids(), "%s: %s" % [ask, _ids()])


func test_every_subject_can_be_said_and_asked() -> void:
	talk()
	for s in Data.file("small_talk").subjects:
		if s.group == "feeling":
			assert_ne(Data.row("feelings", s.id), {}, s.id)
			continue
		for r in c.small.remarks(s.id):
			var l := one({"i": "chat", "subject": s.id, "remark": r[1]})
			assert_eq(c.problem(l), "", s.id)
			assert_true(r[0].trim_suffix(".").right(12) in c.words.line(l, p, n), c.words.line(l, p, n))
		for q in c.small.questions(s.id):
			assert_eq(c.problem(one({"i": "ask", "topic": {"on": "idea", "what": s.id, "ask": q[1]}})), "", s.id)


func test_when_they_ask_you_there_are_three_answers() -> void:
	talk()
	_hear_from_n({"i": "ask", "topic": {"on": "idea", "what": "frogs", "ask": "q0"}})
	for id in ["say_a", "say_b", "say_c"]:
		assert_true(id in _ids(), id)
	say(_quick("say_b"))
