extends "res://tests/lib/talk_case.gd"
## Talk about anything, built from parts: thoughts, questions, opinions that move, and "what if".
const HONEST := {"k": "is", "v": "honest"}


func _chat(subject, think: Dictionary, more := {}) -> Dictionary:
	var d := {"i": "chat", "subject": subject, "think": think}
	d.merge(more)
	return d


func _from_n(idea: Dictionary) -> Dictionary:
	c.active.pending = []
	assert_eq(c.pieces.idea_problem(idea, n, p, {}), "", str(idea))
	var rec: Dictionary = c.say(n, p, one(idea), c.active)
	c.active.pending = []
	return rec


func _ids() -> Array:
	return c.quick_replies().map(func(r): return r.id)


func _quick(id: String) -> Dictionary:
	for r in c.quick_replies():
		if r.id == id:
			return one(r.idea)
	return {}


## Everything a disciple may say about anything has to be something the player can put together.
func test_every_shortcut_and_answer_can_be_built_by_hand() -> void:
	talk()
	var subjects := ["frogs", "goat", "weather", {"own": "mother", "who": n.id}, {"own": "luck", "who": p.id}, {"who": friend.id}, {"who": n.id}, {"place": s.map.rooms.keys()[0]}]
	for subj in subjects:
		for i in 9:
			var q: Dictionary = c.opinions.question(subj, p, n, {"log": []}, i)
			if q.is_empty():
				continue
			c.active.log.clear()
			c.active.pending = []
			var ask := one({"i": "ask", "topic": q})
			assert_eq(c.problem(ask), "", str(q))
			assert_false(c.words.line(ask, p, n).contains("{"), c.words.line(ask, p, n))
			c.say(p, n, ask, c.active)
			var a: Dictionary = c.answers.answer(n, p, ask.ideas[0], c.active)
			assert_false(a.is_empty(), "an answer to " + c.words.line(ask, p, n))
			if not a.is_empty():
				assert_eq(c.pieces.idea_problem(a, n, p, ask.ideas[0]), "", str(a))
				assert_false(c.words.line(one(a), n, p).contains("{"), c.words.line(one(a), n, p))
		if not c.small.is_person(subj) or int(subj.who) != p.id:
			c.active.log.clear()
			_from_n({"i": "ask", "topic": c.opinions.question(subj, n, p, {"log": []})} if not c.small.is_person(subj) or int(subj.who) != n.id else {"i": "ask", "topic": {"on": "person", "who": p.id, "ask": "is"}})
			for r in c.quick_replies():
				assert_eq(c.problem(one(r.idea)), "", "%s: %s" % [r.id, r.idea])


func test_every_piece_makes_a_sentence() -> void:
	talk()
	for subj in ["frogs", "gold", {"own": "mother", "who": p.id}]:
		for kind in c.small.kinds(subj, p):
			var list: Array = c.small.pieces(kind, subj, p) if kind == "feel" or c.small.LISTS.has(kind) else [["", null]]
			for r in list:
				for no in [false, true]:
					var th := {"k": kind}
					if r[1] != null:
						th.v = r[1]
					if kind in c.small.NEEDS_THING:
						th.thing = "moon"
					if no:
						th["not"] = true
					var l := one(_chat(subj, th))
					assert_eq(c.problem(l), "", str(th))
					for heard in [null, n.id, friend.id]:
						assert_false(c.small.quoted(subj, th, heard, p, n).contains("{"), c.small.quoted(subj, th, heard, p, n))


func test_the_words_fit_together() -> void:
	talk()
	var say_it := func(subj, th, heard = null): return c.small.quoted(subj, th, heard, p, n)
	assert_eq(say_it.call("frogs", {"k": "is", "v": "honest", "not": true}), "frogs are not honest")
	assert_eq(say_it.call("goat", {"k": "does", "v": "fear", "thing": "bell"}), "I think goats fear bells")
	assert_eq(say_it.call("gold", {"k": "did", "v": "chased", "place": "roof"}), "I was chased by gold on the roof")
	assert_eq(say_it.call("frogs", {"k": "did", "v": "chased"}, n.id), "you told me you were chased by frogs")
	assert_eq(say_it.call({"own": "mother", "who": n.id}, {"k": "like", "thing": "sun"}), "your mother reminds me of the sun")
	assert_eq(c.words.topic({"on": "idea", "what": "frogs", "ask": "does", "with": "dream"}, p, n), "What do frogs dream about?")


func test_blame_and_nothing_read_right() -> void:
	talk()
	assert_eq(c.small.say("frogs", {"k": "blame", "thing": {"who": p.id}, "not": true}, p, n), "I am not to blame for frogs")
	assert_eq(c.small.say("frogs", {"k": "like", "thing": "nothing", "not": true}, p, n), "frogs do not remind me of anything")


func test_two_ideas_and_a_reason() -> void:
	talk()
	var l := {"ideas": [_chat("frogs", HONEST), _chat("frogs", {"k": "did", "v": "friends"}, {"join": "because"})], "tone": 0, "volume": 1, "all": false}
	assert_eq(c.problem(l), "")
	assert_true(c.words.line(l, p, n).ends_with("rogs are honest. Because I made friends with them."), c.words.line(l, p, n))


func test_a_reason_and_a_friend_can_change_a_mind() -> void:
	var th := {}
	for v in ["honest", "brave", "wise", "polite", "holy", "funny", "delicious", "beautiful"]:
		if c.opinions.lean(n, "goat", {"k": "is", "v": v}) < -0.1:
			th = {"k": "is", "v": v}
	if th.is_empty():
		th = {"k": "is", "v": "honest"}
		c.opinions.swayed[n.id] = {"goat|" + c.small.sig(th): -0.4}
	n.rel_to(p.id).affection = 0.7
	var before: float = c.opinions.lean(n, "goat", th)
	talk()
	var convinced := false
	for i in 4:
		c.active.pending = []
		c.opinions.heard.clear()
		var line := {"ideas": [_chat("goat", th), _chat("goat", {"k": "did", "v": "saved"}, {"join": "because"})], "tone": 0, "volume": 1, "all": false}
		var rec: Dictionary = c.say(p, n, line, c.active)
		convinced = convinced or rec.heard[n.id][0].get("convinced", false)
	assert_true(c.opinions.lean(n, "goat", th) > before, "their opinion moved")
	assert_true(convinced, "and in the end they were talked into it")


func test_they_notice_when_you_change_your_story() -> void:
	talk()
	c.say(p, n, one(_chat("frogs", HONEST)), c.active)
	var no := HONEST.duplicate()
	no["not"] = true
	var rec: Dictionary = c.say(p, n, one(_chat("frogs", no)), c.active)
	assert_true(rec.heard[n.id][0].get("changed_mind", false))


func test_quoting_somebody() -> void:
	talk()
	var quote := _chat("frogs", HONEST, {"heard": friend.id})
	assert_eq(c.marks(one(quote), p, n), ["LIE"], "they never told you this")
	c.say(friend, p, one(_chat("frogs", HONEST)), {"id": -1, "opener": friend.id, "other": p.id, "log": [], "closed": {}, "met": true, "pending": []})
	assert_eq(c.marks(one(quote), p, n), [], "now they did")
	c.say(p, n, one(quote), c.active)
	assert_true(c.opinions.told_me(n, friend.id, "frogs", HONEST), "and now it is known what they said")
	var rec: Dictionary = c.say(n, p, one(_chat("frogs", HONEST, {"heard": p.id})), c.active)
	assert_true(rec.heard[p.id][0].get("misquoted", false), "but you never said it yourself")


func test_a_joke_can_become_an_old_joke() -> void:
	n.traits.humour = 1.0
	talk()
	var th := {"k": "does", "v": "fear", "thing": "sneeze"}
	c.say(p, n, one(_chat("prior", th)), c.active)
	c.opinions.jokes[c.opinions._pair(p.id, n.id)][0].day -= 1
	var rec: Dictionary = c.say(p, n, one(_chat("prior", th)), c.active)
	assert_true(rec.heard[n.id][0].get("injoke", false), "they remember")


func test_somebody_likes_frogs() -> void:
	p.mind.affinity.erase("frogs")
	n.mind.affinity["frogs"] = {"kind": "love", "w": 0.8}
	talk()
	_from_n({"i": "inform", "claim": {"p": "likes", "who": n.id, "what": "frogs"}})
	for id in ["me_too", "not_for_me", "ask_taste", "ask_subject", "ask_subject2"]:
		assert_true(id in _ids(), "you can answer with " + id)
	var before: float = n.rel_to(p.id).affection
	var answer: Dictionary = say(_quick("ask_subject"))
	assert_eq(answer.line.ideas[0].get("subject", ""), "frogs", answer.text)
	assert_true(n.rel_to(p.id).affection > before, "being asked about frogs is nice")
	c.active.pending = []
	say(one({"i": "ask", "topic": {"on": "idea", "what": "frogs", "ask": "did"}}))
	assert_true(c.history.entries.get(n.id, []).any(func(m): return m.kind == "interest" and m.other == p.id), "and they remember who asked")


func test_you_decide_what_you_like() -> void:
	p.mind.affinity.erase("frogs")
	talk()
	var yes := one({"i": "inform", "claim": {"p": "likes", "who": p.id, "what": "frogs", "made": true}})
	assert_eq(c.marks(yes, p, n), [], "your tastes are never a lie")
	say(yes)
	assert_true(p.mind.loves("frogs"), "now your disciple likes frogs")
	var no: Dictionary = yes.duplicate(true)
	no.ideas[0].claim["not"] = true
	var rec: Dictionary = c.say(p, n, no, c.active)
	assert_true(rec.heard[n.id][0].get("changed_mind", false), "they notice you said the opposite before")
	assert_false(p.mind.loves("frogs"))


func test_enough_good_words_win_somebody_over() -> void:
	n.mind.affinity.erase("frogs")
	n.mind.topic_op.erase("frogs")
	talk()
	for v in ["honest", "brave", "wise", "polite", "funny", "holy", "beautiful", "quiet"]:
		for i in 2:
			c.opinions.hear(p, n, _chat("frogs", {"k": "is", "v": v}), {}, {"line": {"ideas": []}})
	assert_true(n.mind.loves("frogs"), "they have come to like frogs: %s" % n.mind.topic_op.get("frogs"))


func test_what_would_you_do() -> void:
	n.traits.honesty = 1.0
	n.traits.greed = 0.0
	talk()
	var got: Dictionary = say(one({"i": "ask", "topic": {"on": "suppose", "ask": "do", "e": "purse"}}))
	assert_eq(got.line.ideas[0].i, "would", got.text)
	assert_eq(got.line.ideas[0].would, "give_back", got.text)
	assert_false(c.opinions.heard_vow(p.id, n.id, {"e": "purse"}).is_empty(), "and you will remember it")
	n.traits.honesty = 0.0
	n.traits.greed = 1.0
	assert_eq(c.opinions.would(n, {"e": "purse"}), "keep", "a greedy person keeps it")


func test_when_they_ask_you_there_are_ready_answers() -> void:
	talk()
	_from_n({"i": "ask", "topic": {"on": "idea", "what": "frogs", "ask": "is", "with": "honest"}})
	for id in ["say_a", "say_b", "say_c"]:
		assert_true(id in _ids(), id)
	say(_quick("say_b"))
	_from_n({"i": "ask", "topic": {"on": "suppose", "ask": "do", "e": "beast"}})
	assert_true("say_a" in _ids())
	say(_quick("say_a"))


func test_a_nickname_sticks_and_spreads() -> void:
	for d in [n, friend]:
		d.traits.humour = 1.0
	talk()
	c.say(p, n, one({"i": "nickname", "person": friend.id, "nick": "the Radish"}), c.active)
	assert_eq(c.opinions.nick_of(n, friend.id), "the Radish")
	assert_eq(c.opinions.nick_of(friend, friend.id), "", "nobody told them yet")


func test_surprise_me_always_makes_something_that_can_be_said() -> void:
	talk()
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 60:
		for d in [{"i": "chat"}, {"i": "chat", "subject": "frogs"}, {"i": "ask", "topic": {"on": "idea", "what": "frogs"}}, {"i": "ask", "topic": {"on": "suppose", "ask": "do"}}, {"i": "would"}]:
			var made: Dictionary = c.small.surprise(d, p, n, dice)
			assert_eq(c.problem(one(made)), "", str(made))


# ---------------------------------------------------------------- what really happened

func _happen(kind := "fire", who := [], what := "") -> Dictionary:
	c.news.events.clear()
	n.asleep = false
	c.news.happened(kind, who, n.tile, what)
	var e: Dictionary = c.news.events.back()
	e.saw = who + [n.id]
	e.told = {}
	return {"event": 0}


func test_every_event_can_be_talked_about() -> void:
	talk()
	for r in c.small.rows("events"):
		var s1 := _happen(r.id, [p.id, friend.id], "bowl")
		for part in ["good", "bad_is", "feel", "there"]:
			for v in r[part]:
				var th := {"k": {"good": "is", "bad_is": "is"}.get(part, part), "v": v}
				var l := one(_chat(s1, th))
				assert_eq(c.problem(l), "", str(th))
				assert_false(c.words.line(l, p, n).contains("{"), c.words.line(l, p, n))
		for v in r.blame + r.like:
			assert_false(c.small._thing(v, p, n) == "something", "%s knows %s" % [r.id, v])
		for i in 9:
			var q: Dictionary = c.opinions.question(s1, p, n, {"log": []}, i)
			if not q.is_empty():
				assert_eq(c.problem(one({"i": "ask", "topic": q})), "", str(q))


func test_the_words_for_what_happened() -> void:
	talk()
	var s1 := _happen("duel", [p.id, friend.id])
	assert_eq(c.news.name(s1, p, n), "my duel with " + friend.short_name())
	assert_eq(c.small.quoted(s1, {"k": "is", "v": "honest"}, null, p, n), "my duel with %s was honest" % friend.short_name())
	assert_eq(c.small.quoted(s1, {"k": "blame", "thing": {"who": n.id}}, null, p, n), "you are to blame for my duel with " + friend.short_name())
	assert_eq(c.words.topic({"on": "idea", "what": s1, "ask": "there"}, p, n), "Where were you during my duel with %s?" % friend.short_name())
	assert_eq(c.words.topic({"on": "idea", "what": s1, "ask": "blame"}, p, n), "Whose fault was my duel with %s?" % friend.short_name())


func test_news_travels_by_being_told() -> void:
	talk()
	var s1 := _happen()
	c.news.events[0].saw = [p.id]
	assert_false(c.news.knows(n, s1))
	assert_eq(c.opinions.answer(n, p, {"on": "idea", "what": s1, "ask": "blame"}, c.active).think.v, "missed", "they cannot blame anybody for what they never heard of")
	var rec: Dictionary = c.say(p, n, one(_chat(s1, {"k": "there", "v": "saw"})), c.active)
	assert_true(rec.heard[n.id][0].get("news", false))
	assert_true(c.news.knows(n, s1), "now they know")


func test_saying_you_were_there_when_you_were_not() -> void:
	talk()
	var s1 := _happen()
	var claim := one(_chat(s1, {"k": "there", "v": "saw"}))
	assert_eq(c.marks(claim, p, n), ["LIE"])
	assert_eq(c.marks(one(_chat(s1, {"k": "there", "v": "missed"})), p, n), [])
	var rec: Dictionary = c.say(p, n, claim, c.active)
	assert_true(rec.heard[n.id][0].get("not_there", false), "somebody who was there knows better")


func test_blame_sticks_to_people() -> void:
	n.rel_to(p.id).affection = 0.6
	n.rel_to(friend.id).affection = 0.0
	n.rel_to(friend.id).grudge = 0.3
	talk()
	var s1 := _happen()
	var before: float = n.rel_to(friend.id).grudge
	c.say(p, n, one(_chat(s1, {"k": "blame", "thing": {"who": friend.id}})), c.active)
	assert_true(n.rel_to(friend.id).grudge > before)
	var liked: float = n.rel_to(p.id).affection
	c.active.pending = []
	c.say(p, n, one(_chat(s1, {"k": "blame", "thing": {"who": n.id}})), c.active)
	assert_true(n.rel_to(p.id).affection < liked, "nobody likes to be blamed")


func test_shortcuts_fit_the_moment() -> void:
	talk()
	c.active.pending = []
	c.say(n, p, one(_chat("frogs", HONEST)), c.active)
	c.active.pending = []
	for id in ["not_there", "was_news", "never_said", "our_joke", "turned"]:
		assert_false(id in _ids(), id + " does not fit")
	c.say(n, p, one(_chat("frogs", HONEST, {"heard": p.id})), c.active)
	c.active.pending = []
	assert_true("never_said" in _ids(), "but somebody misquoted can say so")


func test_somebody_who_is_asked_something_stays_to_answer() -> void:
	if not c.active.is_empty():
		s.mode._end_conversation()
	c.cooldowns.clear()
	n.goal_key = "mind:extra_chores"
	n.activity = ""
	n.think_timer = 0.0
	p.tile = s.word._near_tile(n.tile)
	assert_true(c.begin(p, n))
	assert_true(n.hold_until > s.total_minutes, "they stop what they were doing")
	c.speak(one({"i": "ask", "topic": {"on": "idea", "what": "frogs", "ask": "is"}}))
	H.advance(s, 2)
	assert_true(c.active.get("log", []).any(func(r): return r.speaker == n.id), "and answer")


# ---------------------------------------------------------------- telling and asking what happened

func test_every_event_can_be_told_and_asked_about() -> void:
	talk()
	for r in c.small.rows("events"):
		var s1 := _happen(r.id, [p.id, friend.id], "bowl")
		c.news.events[0].text = "%s did a thing. %s was there." % [p.short_name(), friend.short_name()]
		for listener in [n, friend]:
			for k in c.small.kinds(s1, p):
				if not k in c.news.FACTS:
					continue
				for no in [false, true]:
					for v in (["what", "scene", "after"] if k == "tell" else [p.id, listener.id, friend.id]):
						var th := {"k": k}
						th.merge({"v": v} if k == "tell" else {"thing": {"who": v}})
						if no:
							th["not"] = true
						var text: String = c.small.quoted(s1, th, null, p, listener)
						assert_false(text.contains("{") or text.contains("me fought") or text.contains("you was") or text == "", text)
				assert_eq(c.problem(one({"i": "ask", "topic": {"on": "idea", "what": s1, "ask": k}})), "", k)
	assert_true(c.small.rows("events").size() > 35)


func test_the_news_says_what_happened_and_who_did_it() -> void:
	talk()
	var s1 := _happen("duel", [friend.id, p.id])
	assert_eq(c.small.quoted(s1, {"k": "who", "thing": {"who": friend.id}}, null, p, n), "%s won their duel with me" % friend.short_name())
	assert_true(c.small.quoted(s1, {"k": "tell", "v": "what"}, null, p, n).begins_with(friend.short_name() + " and I fought"))
	assert_eq(c.marks(one(_chat(s1, {"k": "who", "thing": {"who": friend.id}})), p, n), [])
	assert_eq(c.marks(one(_chat(s1, {"k": "who", "thing": {"who": p.id}})), p, n), ["LIE"])
	assert_eq(c.marks(one(_chat(s1, {"k": "tell", "v": "what", "not": true})), p, n), ["LIE"])


func test_a_named_event_is_it_the_second_time() -> void:
	talk()
	var s1 := _happen("duel", [friend.id, p.id])
	c.say(p, n, one(_chat(s1, {"k": "tell", "v": "what"})), c.active)
	var rec: Dictionary = c.say(n, p, one({"i": "ask", "topic": {"on": "idea", "what": s1, "ask": "who"}}), c.active)
	assert_true("Who won it?" in rec.text, rec.text)
	assert_true("duel" in rec.whole[0], "the log still names it")


func test_a_wrong_name_travels_until_a_witness_corrects_it() -> void:
	talk()
	var s1 := _happen("duel", [friend.id, p.id])
	c.news.events[0].saw = [friend.id, p.id]
	var ask := {"on": "idea", "what": s1, "ask": "who"}
	c.say(p, n, one(_chat(s1, {"k": "who", "thing": {"who": p.id}})), c.active)
	assert_eq(c.opinions.answer(n, friend, ask, {"log": []}).think.thing.who, p.id, "they repeat what they were told")
	assert_eq(c.marks(one(_chat(s1, {"k": "who", "thing": {"who": p.id}})), n, friend), [], "believing it is not lying")
	assert_true(c.news.believe(n, s1, {"k": "who", "thing": {"who": friend.id}}, friend))
	assert_eq(c.opinions.answer(n, friend, ask, {"log": []}).think.thing.who, friend.id)


func test_asking_about_news_gives_nothing_away() -> void:
	talk()
	var s1 := _happen("raid", [], "the Black Banner Sect")
	c.news.events[0].saw = [p.id]
	var rec: Dictionary = c.say(p, n, one({"i": "ask", "topic": {"on": "idea", "what": s1, "ask": "tell"}}), c.active)
	assert_false(c.news.knows(n, s1), "a question is not an answer")
	assert_eq(c.opinions.answer(n, p, rec.line.ideas[0].topic, {"log": []}).think.k, "there", "they say they only heard, and invent nothing")
	c.say(p, n, one(_chat(s1, {"k": "tell", "v": "what"})), c.active)
	assert_true(c.news.knows(n, s1))
	assert_eq(c.opinions.answer(n, friend, {"on": "idea", "what": s1, "ask": "tell", "with": "scene"}, {"log": []}).think, {"k": "witness", "thing": {"who": p.id}}, "they did not see it, but know who did")


func test_the_big_moments_of_the_season_become_news() -> void:
	c.news.events.clear()
	s.season.add_moment("The altar was found defiled.", 0.7, "sacrilege", [])
	s.season.add_moment("%s was exposed as the Spy." % n.short_name(), 0.8, "exposure", [n.id])
	assert_eq(c.news.events.map(func(e): return e.kind), ["sacrilege", "exposure"])
	assert_eq(c.news.telling({"event": 1}, "what", n, p), "I was exposed as the Spy")
	assert_eq(c.news.telling({"event": 1}, "what", p, n), "you were exposed as the Spy")
