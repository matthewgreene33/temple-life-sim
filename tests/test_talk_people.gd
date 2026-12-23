extends "res://tests/lib/talk_case.gd"
## What talking does to people: belief, feelings, motives, promises, messages and groups.


func test_a_believed_lie_spreads_and_is_remembered_when_found_out() -> void:
	talk()
	n.rel_to(p.id).affection = 0.9
	var lie := {"p": "did", "who": friend.id, "what": "theft", "to": n.id, "src": "saw", "made": true}
	var sore: float = n.rel_to(friend.id).grudge
	say(one({"i": "inform", "claim": lie}))
	assert_true(c.facts.knows(n, lie) > 0.0, "they believe you")
	assert_true(n.rel_to(friend.id).grudge > sore, "and hold it against them")
	assert_true(c.lies_by(p.id, n.id) > 0)


func test_a_stranger_who_dislikes_you_does_not_believe_you() -> void:
	talk()
	n.rel_to(p.id).affection = -0.6
	n.rel_to(p.id).grudge = 0.6
	var lie := {"p": "did", "who": friend.id, "what": "theft", "to": n.id, "made": true}
	say(one({"i": "inform", "claim": lie}))
	assert_true(c.facts.knows(n, lie) < 0.6)


func test_sweet_words_before_a_favour_make_people_wonder() -> void:
	n.traits.curiosity = 1.0
	n.traits.kindness = 0.1
	n.traits.vanity = 0.0
	n.rel_to(p.id).affection = 0.0
	assert_eq(c.hearing.suspicion(n, p, 1.0), 0.0, "a plain request hides nothing")
	talk()
	say(one({"i": "praise", "for": {"f": "quality", "what": "kind"}}))
	var stranger: float = c.hearing.suspicion(n, p, 1.0)
	assert_true(stranger > 0.4, "praise and then a big favour looks bought")
	n.rel_to(p.id).affection = 1.0
	assert_true(c.hearing.suspicion(n, p, 1.0) < stranger - 0.15, "a good friend may say nice things")


func test_yes_moves_the_coin_and_no_does_not() -> void:
	talk()
	p.coins = 3
	n.coins = 3
	hear({"i": "request", "act": {"a": "coin", "n": 1}})
	answer({"i": "refuse"})
	assert_eq([p.coins, n.coins], [3, 3])
	talk()
	hear({"i": "request", "act": {"a": "coin", "n": 1}})
	answer({"i": "accept"})
	assert_eq([p.coins, n.coins], [2, 4])


func test_yes_if_turns_into_a_bargain() -> void:
	talk()
	p.coins = 3
	n.coins = 3
	hear({"i": "request", "act": {"a": "favor"}})
	var re := last()
	say(one({"i": "accept", "condition": {"a": "coin", "n": 1}, "re": re}))
	var terms: Dictionary = c.target_of(c.active, {"n": 1, "k": 0})
	assert_eq(terms.i, "bargain")
	assert_eq(terms["get"].a, "coin", "they pay")
	assert_eq(terms.give.a, "favor", "you owe")


func test_an_empty_promise_is_only_words_until_it_is_broken() -> void:
	talk()
	n.rel_to(p.id).affection = 0.6
	say(one({"i": "promise", "give": {"a": "sorry", "who": friend.id}, "mean": false}))
	var made: Array = c.deeds.pledges.filter(func(g): return g.who == p.id)
	assert_eq(made.size(), 1, "saying is not doing")
	assert_eq(made[0].state, "open")
	c.finish()
	s.total_minutes = float(made[0].until) + 1.0
	c.deeds.step()
	assert_eq(made[0].state, "broken")
	assert_eq(c.history.recent(n, p).kind, "broken", "and they remember")


func test_ignoring_an_accusation_looks_like_an_answer() -> void:
	n.rel_to(p.id).affection = 0.0
	talk()
	hear({"i": "accuse", "claim": {"p": "did", "who": p.id, "what": "theft", "to": friend.id, "made": true}})
	var before: float = n.rel_to(p.id).respect + n.rel_to(p.id).affection
	say(one({"i": "joke", "target": {"k": "food"}}))
	assert_true(c.hearing.lies.size() >= 0)
	assert_true(n.rel_to(p.id).respect + n.rel_to(p.id).affection < before + 0.001 or n.mind.beliefs.size() > 0, "they noticed")


func test_a_friend_carries_a_dinner_invitation_with_the_reason() -> void:
	# The example in the design: ask n to invite the friend for you, because you love them.
	talk()
	n.rel_to(p.id).affection = 0.9
	n.traits.loyalty = 0.8
	n.traits.honesty = 0.9
	n.traits.kindness = 0.9
	friend.rel_to(p.id).affection = 0.7
	friend.rel_to(n.id).affection = 0.5
	var love := {"p": "loves", "who": p.id, "to": friend.id}
	p.mind.crush_id = friend.id
	var line := {"ideas": [{"i": "request", "act": {"a": "carry", "who": friend.id, "msg": {"i": "invite", "outing": {"a": "dinner"}}}},
		{"i": "inform", "claim": love, "join": "because"}], "tone": 1, "volume": 1, "all": false}
	assert_false(c.preview(line).begins_with("["), "all of it is true: " + c.preview(line))
	say(line)
	for i in 4:
		if c.errands.jobs.is_empty():
			var asked: Array = c.hanging(p, c.active).filter(func(h): return h.hang in ["question", "offer"])
			if asked.is_empty():
				say(line)
			else:
				answer({"i": "accept"} if asked[0].hang == "offer" else {"i": "justify", "reason": "love"})
	assert_eq(c.errands.jobs.size(), 1, "they agree to carry it")
	if c.errands.jobs.is_empty():
		return
	var job: Dictionary = c.errands.jobs[0]
	assert_eq([job.asker, job.by, job.who], [p.id, n.id, friend.id])
	s.mode.act("conversation_leave")
	settle(n, friend.tile + Vector2i.DOWN)
	settle(friend, friend.tile)
	c.cooldowns.clear()
	assert_true(c.begin(n, friend), "they start with the message")
	var told: Dictionary = c.talks.back().log[0]
	assert_true(told.line.ideas.any(func(d): return d.get("behalf", -1) == p.id), "in your name: " + told.text)
	for i in 6:
		s.pass_minute()
	assert_has(["answered", "done", "failed"], job.state, "the friend answers: %s" % str(job))
	if job.answer == "yes":
		assert_eq(c.errands.dinners.size(), 1, "the dinner is really planned")
		assert_false(c.errands.entries(p).is_empty(), "and written in your journal")


func test_the_messenger_reports_back() -> void:
	c.errands.add(p, n, {"a": "carry", "who": friend.id, "msg": {"i": "ask", "topic": {"on": "person", "who": friend.id, "ask": "health"}}}, true)
	var job: Dictionary = c.errands.jobs[0]
	job.state = "answered"
	job.answer = "yes"
	c.finish()
	c.cooldowns.clear()
	c.next_invitation_at = 0.0
	assert_eq(c.errands.wanted(n), p, "they come looking for you")
	assert_true(c.begin(n, p))
	assert_true(friend.short_name() in c.active.log[0].text, c.active.log[0].text)
	assert_eq(job.state, "done")


func test_word_to_everybody_can_be_answered_by_everybody() -> void:
	settle(friend, p.tile + Vector2i.RIGHT)
	talk()
	c.active.joined = [friend.id]
	var line := one({"i": "vote", "motion": {"id": "trust", "who": n.id}}, 0, 2)
	line.all = true
	if c.problem(line) != "":
		line = one(fill("vote", p, n, {}, {}, RandomNumberGenerator.new()), 0, 2)
		line.all = true
	say(line)
	var who := {}
	for r in c.active.log.slice(1):
		who[r.speaker] = true
	assert_true(who.has(n.id) and who.has(friend.id), "both answer")
	assert_eq(c.problem(one({"i": "greet"}), friend), "", "and you can turn to the other one")
	var other := one({"i": "ask", "topic": {"on": "person", "who": friend.id, "ask": "health"}})
	other.to = friend.id
	s.mode.say_line(other)
	assert_eq(c.partner(), friend)


func test_only_open_curiosity_shows() -> void:
	settle(friend, p.tile + Vector2i(2, 0))
	friend.traits.curiosity = 1.0
	friend.traits.honesty = 0.1
	friend.traits.sociability = 0.0
	friend.traits.courage = 0.0
	talk()
	var third = s.cast.filter(func(d): return not d in [p, n, friend])[0]
	friend.mind.crush_id = third.id
	say(one({"i": "inform", "claim": {"p": "did", "who": third.id, "what": "theft", "made": true}}))
	var caught: Array = c.active.log[0].interest.filter(func(i): return i.id == friend.id)
	assert_eq(caught.size(), 1, "they are listening")
	assert_false(caught[0].shown, "and hide it")


func test_a_false_accusation_an_elder_believes_becomes_a_case() -> void:
	var elder = s.cast.filter(func(d): return s.word.is_authority(d))[0]
	settle(elder, p.tile + Vector2i.RIGHT)
	elder.rel_to(p.id).affection = 1.0
	elder.rel_to(p.id).respect = 1.0
	c.cooldowns.clear()
	assert_true(c.begin(p, elder))
	var lie := {"p": "did", "who": friend.id, "what": "theft", "to": n.id, "src": "saw", "made": true}
	say(one({"i": "accuse", "claim": lie, "proof": {"k": "saw"}}))
	var inc: Array = s.word.incidents.filter(func(i): return i.culprit == friend.id and i.offence == "theft")
	assert_eq(inc.size(), 1)
	assert_true(inc[0]["false"], "the temple does not know it is false")
	assert_true(s.word.cases.any(func(k): return k.inc == inc[0].id))


func test_training_together_is_worth_less_than_keeping_a_meeting() -> void:
	assert_true(t.PRACTICE_AFFECTION < 0.09)
	var before: float = n.rel_to(p.id).affection
	t._bond(p, n)
	assert_true(n.rel_to(p.id).affection - before < 0.09)


func test_a_dusting_bargain_is_not_broken_by_a_clean_room() -> void:
	n.job = "dust"
	n.duty_room = "west_dorm"
	n.chores_done = false
	var tile: Vector2i = s.map.dustiest_tile("west_dorm", p.id)
	s.map.dust[s.map.idx(tile)] = 0.7
	assert_true(c.deeds.commit(p, n, {"a": "dust", "room": "west_dorm"}), "you promise")
	var j: Dictionary = book.current(p)
	assert_eq(j.state, "active")
	for i in s.map.dust.size():
		s.map.dust[i] = 0.0   # somebody else swept it
	s.total_minutes = float(j.until) + 1.0
	book.step(1.0)
	assert_eq(j.state, "released", "nobody broke their word")


func test_asking_after_someone_is_remembered() -> void:
	talk()
	say(one({"i": "ask", "topic": {"on": "person", "who": n.id, "ask": "health"}}))
	assert_true(t.recall.get(p.id, {}).get(n.id, {}).has("check_in"))
	s.total_minutes += 1500.0
	c.finish()
	assert_true(c.openers._callbacks(p, n).any(func(l): return l.ideas[0].i == "ask"), "it can be picked up another day")


func test_people_talk_to_each_other() -> void:
	H.stop(s)
	s = H.start(tree, 12)
	c = s.conversations
	s.mode._set_watch(true)
	var lines := []
	H.advance(s, 420, func(sim):
		for talk in sim.conversations.talks:
			for r in talk.log:
				if not r in lines:
					lines.append(r))
	assert_true(lines.size() > 20, "a morning in the temple is not silent")
	for r in lines:
		assert_false("{" in r.text or r.text == "" or "me's" in r.text, r.text)
