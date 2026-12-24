extends "res://tests/lib/talk_case.gd"
## Every line can be built, said and answered, and every shortcut can be built by hand.


func test_every_intent_can_be_built_said_and_answered() -> void:
	assert_eq(Data.intents().size(), 59)
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var silent := []
	for round in 3:
		for it in Data.intents():
			s.word.confrontations.clear()      # an Elder who came over what was said last time has gone,
			for inc in s.word.incidents:       # and has settled it
				inc.judged = true
			talk()
			var target := {}
			var re := {}
			if it.get("reply", false):
				hear({"i": "flirt", "admire": "eyes"} if it.id == "reject" else {"i": "check", "claim": {"p": "did", "who": p.id, "what": "theft", "made": true}} if it.id in ["deny", "justify"] else {"i": "request", "act": {"a": "coin", "n": 1}})
				re = last()
				target = c.target_of(c.active, re)
			var d := fill(it.id, p, n, target, re, dice)
			assert_false(d.is_empty(), it.id + " can be filled in from its drop-downs")
			if d.is_empty():
				continue
			assert_ne(c.words.line(one(d), p, n), "", it.id)
			assert_false("{" in c.words.line(one(d), p, n), "no hole in: " + c.words.line(one(d), p, n))
			var before: int = c.active.log.size()
			assert_eq(c.problem(one(d)), "", it.id)
			s.mode.act("talk_say", [one(d)])
			assert_eq(c.active.log.size(), before + 1, it.id + " is on the record")
			s.pass_minute()
			if c.active.is_empty() or (c.active.log.size() == before + 1 and it.id != "walk_away"):
				silent.append(it.id)
			for x in [p, n]:   # nothing said here should end the test
				x.fight = null
				x.coins = 5
			n.rel_to(p.id).grudge = 0.0
			n.rel_to(p.id).affection = 0.3
			settle(p, s.map.BOARD_FRONT)
			settle(n, s.map.BOARD_FRONT + Vector2i.DOWN)
	assert_true(silent.size() <= 6, "they answer: silent after %s" % str(silent))


func _known_paths(d: Dictionary, sp, li, target: Dictionary) -> Array:
	return ["i", "re", "join", "mean", "secret", "behalf"] + Data.intent(d.i).needs + Data.intent(d.i).opt


func test_shortcuts_are_built_from_the_same_pieces() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var none := []
	for it in Data.intents():
		if it.replies.is_empty():
			continue
		talk()
		var target := {}
		var re := {}
		if it.get("reply", false):
			say(one({"i": "invite", "outing": {"a": "dinner"}} if it.id == "reject" else {"i": "accuse", "claim": {"p": "did", "who": n.id, "what": "theft", "made": true}}))
			re = {"n": 0, "k": 0}
			target = c.target_of(c.active, re)
		var d := fill(it.id, n, p, target, re, dice)
		if d.is_empty():
			continue
		c.active.pending = []
		c.active.over = false
		c.say(n, p, one(d), c.active)
		c.active.over = false
		var quick: Array = c.quick_replies()
		if quick.is_empty() and not it.id in ["silent", "walk_away"]:
			none.append(it.id)
		for r in quick:
			assert_eq(c.problem(one(r.idea)), "", "%s to %s is a real line" % [r.id, it.id])
			for key in r.idea:
				assert_has(_known_paths(r.idea, p, n, target), key, "%s has only pieces with a drop-down" % r.id)
	assert_eq(none, [], "everything said to you has a quick answer")


func test_three_ideas_and_their_joins() -> void:
	talk()
	var line := {"ideas": [{"i": "thank", "for": {"f": "nothing"}},
		{"i": "ask", "topic": {"on": "person", "who": n.id, "ask": "health"}, "join": "but"},
		{"i": "share", "feeling": "tired", "join": "because"}], "tone": 1, "volume": 1, "all": false}
	assert_true(" but " in c.words.line(line, p, n).to_lower() and "because" in c.words.line(line, p, n).to_lower(), c.words.line(line, p, n))
	say(line)
	line.ideas.append({"i": "greet", "join": "and"})
	assert_ne(c.problem(line), "", "four ideas are too many for one line")


func test_preview_is_what_gets_said_and_marks_what_is_false() -> void:
	talk()
	var truth := one({"i": "inform", "claim": c.facts.self_fact(p, "home")})
	assert_false(c.preview(truth).begins_with("["), c.preview(truth))
	var lie := one({"i": "inform", "claim": {"p": "did", "who": friend.id, "what": "theft", "to": n.id, "src": "saw", "made": true}})
	assert_true(c.preview(lie).begins_with("[LIE]"), c.preview(lie))
	var flattery := one({"i": "praise", "for": {"f": "quality", "what": "kind"}, "mean": false})
	assert_true(c.preview(flattery).begins_with("[FLATTERY]"), c.preview(flattery))
	var empty := one({"i": "promise", "give": {"a": "coin", "n": 1}, "mean": false})
	assert_true(c.preview(empty).begins_with("[EMPTY PROMISE]"), c.preview(empty))
	var bluff := one({"i": "threaten", "act": {"a": "coin", "n": 1}, "harm": {"h": "hurt"}, "mean": false})
	assert_true(c.preview(bluff).begins_with("[BLUFF]"), c.preview(bluff))
	var words: String = c.words.line(lie, p, n)
	say(lie)
	assert_eq(c.active.log[0].text, words)
	assert_eq(c.active.log[0].marks, ["LIE"])


func test_you_is_at_the_top_and_a_whisper_needs_them_close() -> void:
	assert_eq(c.pieces.people(p, n)[0], ["%s (talking to you)" % n.short_name(), n.id])
	talk()
	assert_eq(c.problem(one({"i": "greet"}, 0, 0)), "")
	n.tile = p.tile + Vector2i(0, 2)
	assert_ne(c.problem(one({"i": "greet"}, 0, 0)), "")


func test_court_is_for_adults() -> void:
	n.age = 15
	for id in ["flirt", "declare", "invite", "reject"]:
		assert_true(not Data.intent(id).get("adult", false) or not c.pieces.allowed(id, p, n, {"i": "flirt"}), id)
	assert_false(c.pieces.allowed("declare", p, n, {}))
	assert_false(c.pieces.allowed("flirt", p, n, {}))
	n.age = 30
	assert_true(c.pieces.allowed("declare", p, n, {}))


func test_no_answer_repeats_or_contradicts_itself() -> void:
	talk()
	var home := {"i": "ask", "topic": {"on": "person", "who": n.id, "ask": "home"}}
	var first: Dictionary = say(one(home))
	assert_true(n.home in first.text, first.text)
	c.active.get_or_add("said", {})[n.id] = [{"p": "did", "who": n.id, "what": "theft", "not": true}]
	assert_true(c.answers._clash(n, c.active, {"i": "inform", "claim": {"p": "did", "who": n.id, "what": "theft"}}))
	assert_false(c.answers._clash(n, c.active, {"i": "confess", "mydeed": {"p": "did", "who": n.id, "what": "theft"}}), "giving in is allowed")


func test_phrases_do_not_come_back_until_the_others_are_used() -> void:
	talk()
	var seen := {}
	var l := {"ideas": [{"i": "greet", "warmth": "plain"}], "tone": 0, "volume": 1, "all": false}
	var ways: int = Data.file("words").lines.greet.plain.size()
	for i in ways:
		var shown: String = c.words.line(l, p, n)
		assert_eq(c.words.line(l, p, n), shown, "looking at a line does not change it")
		assert_false(seen.has(shown), "said already: " + shown)
		seen[shown] = true
		c.words.spoken()
	assert_eq(seen.size(), ways, "every greeting gets its turn")


func test_every_other_wording_is_whole() -> void:
	var also: Dictionary = Data.file("words").also
	for k in also:
		for row in also[k]:
			assert_eq(row.contains("*"), k.contains("*"), "keeps the changing part: " + row)
			assert_eq(row.contains("{who"), k.contains("{who"), "keeps the person: " + row)


func test_an_invented_story_is_not_told_as_true() -> void:
	var made := {"i": "story", "memory": c.play.new_story(n, p, c.rng)}
	for i in 12:
		var text: String = c.words.line(one(made), n, p)
		assert_false("happened to me" in text or "This one is true" in text, text)
		c.words.spoken()
	var opened: bool = Data.file("words").lines.story.made.any(func(r): return c.words.line(one(made), n, p).begins_with(str(r).replace("{memory}", "").strip_edges()))
	assert_true(opened, "it says it is invented")


func test_menus_are_plain_and_sentences_keep_the_voice() -> void:
	var gloomy := {"p": "is", "who": n.id, "what": "grim"}
	assert_eq(c.words.menu_claim(gloomy, p), "%s is gloomy" % n.short_name())
	assert_true("wet broom" in c.words.line(one({"i": "inform", "claim": gloomy}), p, null), "the sentence is the funny one")
	var tastes := {"p": "likes", "who": n.id, "what": "stars"}
	assert_true(c.words.menu_claim(tastes, p).begins_with(n.short_name() + " likes "), c.words.menu_claim(tastes, p))
	assert_true(" like " in c.words.line(one({"i": "inform", "claim": tastes}), p, null), "temple talk drops the ending")
	for it in Data.intents():
		assert_ne(str(it.get("hint", "")), "", it.id + " says what it does")
	for r in Data.rows("flaws"):
		assert_true(Data.file("words").flaws.has(r.id), r.id)
	assert_eq(Data.rows("flaws").size(), Data.file("words").flaws.size())


func test_a_declared_love_can_be_returned() -> void:
	p.age = 20
	n.age = 20
	p.mind.crush_id = n.id
	var d: Dictionary = c.answers.build("love_back", p, n, {"i": "declare", "how": "plain"}, {}, c.active, true)
	assert_eq(d.get("i", ""), "declare")
	assert_eq(c.pieces.idea_problem(d, p, n, {"i": "declare", "how": "plain"}), "")
	assert_true("love_back" in c.answers.options(p, n, {"i": "declare", "how": "plain"}, c.active))
