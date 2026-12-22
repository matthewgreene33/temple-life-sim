extends "res://tests/lib/talk_case.gd"

func _claim(intent: String, pieces: Dictionary) -> Dictionary:
	var claim: Dictionary = c.claims.start(intent, p)
	for slot in pieces:
		c.claims.put(claim, slot, str(pieces[slot]))
	return claim


func test_built_lie_is_marked_believed_and_repeated() -> void:
	n.rel_to(p.id).affection = 0.6
	n.rel_to(friend.id).affection = 0.0
	_compose(["speak:accuse", "piece:who:%d" % friend.id, "piece:deed:theft", "piece:to:-1",
		"piece:where:any", "piece:when:today", "piece:source:saw", "tone:0", "volume:1"])
	assert_true(c.Composer.preview(c).begins_with("Polite"), c.Composer.preview(c))
	assert_true(c.panel_choices().any(func(r): return r[1] == "[LIE] Say it"), str(c.panel_choices()))
	_compose(["say"])
	assert_eq(c.active.lines[0].marker, "[LIE] ")
	assert_true(c.active.lines[0].text.begins_with("I saw it: "), c.active.lines[0].text)
	var beliefs: Array = n.mind.beliefs.values().filter(func(b): return b.about == friend.id)
	assert_eq(beliefs.size(), 1, "the listener believes a trusted speaker")
	assert_true(not beliefs[0].truth)
	assert_true(s.minds.rumour_text(beliefs[0]).contains(friend.given_name), "gossip can repeat it")


func test_what_you_saw_is_not_a_lie_until_you_change_a_piece() -> void:
	s.word.note_player_saw(friend, "lifts the coin from their chest", "theft")
	var honest := _claim("accuse", {"who":friend.id, "deed":"theft", "to":-1, "where":"any", "when":"today", "source":"saw"})
	assert_true(not c.claims.is_lie(honest, p))
	assert_true(c.claims.is_lie(honest.merged({"when":"yesterday"}, true), p))
	assert_true(c.claims.is_lie(honest.merged({"deed":"arson"}, true), p))
	assert_true(c.claims.is_lie(_claim("defend", {"who":friend.id, "deed":"theft", "source":"think"}), p))


func test_the_accused_knows_the_truth() -> void:
	var lie := _claim("accuse", {"who":n.id, "deed":"arson", "where":"any", "when":"any", "source":"think"})
	var answer: Dictionary = c.claims.hear(n, p, lie, false)
	assert_eq(answer.result, "caught")
	assert_true(n.rel_to(p.id).grudge > 0.1)


func test_an_elder_who_believes_a_lie_opens_a_case() -> void:
	var elder = s.word.authorities().front()
	elder.rel_to(p.id).affection = 0.8
	elder.rel_to(friend.id).affection = 0.0
	var lie := _claim("accuse", {"who":friend.id, "deed":"wasting_stores", "where":"any", "when":"today", "source":"saw"})
	assert_eq(c.claims.hear(elder, p, lie, true).result, "reported")
	assert_true(s.word.cases.any(func(k): return k.reporter == p.id and k.authority == elder.id))


func test_every_intent_and_deed_builds_a_sentence_and_resolves() -> void:
	var built := 0
	for spec in c.Claims.data().intents:
		var base: Dictionary = c.claims.start(spec.id, p)
		if c.claims.next_slot(base) == "who":
			c.claims.put(base, "who", c.claims.options(base, "who", p, n)[0][0])
		for deed in c.claims.options(base, "deed", p, n):
			var claim := base.duplicate()
			c.claims.put(claim, "deed", deed[0])
			while c.claims.next_slot(claim) != "":
				var slot: String = c.claims.next_slot(claim)
				c.claims.put(claim, slot, c.claims.options(claim, slot, p, n)[0][0])
			var line: String = c.claims.words(claim, p, n)
			assert_true(line.ends_with(".") and not line.contains("{"), spec.id + " " + deed[0] + ": " + line)
			c.claims.hear(n, p, claim, c.claims.is_lie(claim, p))
			built += 1
	assert_true(built > 40, str(built))
