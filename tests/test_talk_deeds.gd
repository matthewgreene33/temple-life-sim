extends "res://tests/lib/talk_case.gd"
## Thefts, bargains, tasks and charges, all carried by ordinary lines.


## a steals from the friend while b looks on, and the one who is not the player speaks up.
func _steal(a, b) -> Dictionary:
	c.finish()
	var item = friend.items.filter(func(i): return i.location == "chest").front()
	for d in s.cast:
		if d not in [a, b]:
			d.tile = s.map.GATE_INSIDE
	a.tile = friend.bed_tile
	b.tile = a.tile
	a.fortune = -1.0   # force notice, leave the actual theft and report logic intact
	b.traits.honesty = 1.0
	b.traits.piety = 1.0
	b.traits.courage = 1.0
	b.rel_to(a.id).affection = 0.0
	a.scheme = {"type": "steal", "target": friend.id}
	s.crime.do_theft(a, friend, item.id)
	assert_eq(a.carrying, item)
	assert_true(c.encounters.has_event(n))
	c.encounters.step()
	assert_true(c.active.has("encounter"), "the theft opens a talk at once")
	return s.word.incidents.back()


func _quiet(inc: Dictionary) -> Dictionary:
	return {"a": "quiet", "key": "incident:%d" % inc.id}


func _agreeable() -> void:
	n.traits.honesty = 0.1
	n.traits.piety = 0.1
	n.traits.greed = 0.9
	n.rel_to(p.id).affection = 0.8


func test_a_witness_accuses_and_every_way_out_is_open() -> void:
	var inc := _steal(p, n)
	assert_eq(c.active.log[0].line.ideas[0].i, "accuse")
	var ways: Array = c.quick_replies().map(func(q): return q.id)
	for w in ["confess", "dispute", "return_it", "buy_quiet", "beg_quiet", "had_leave"]:
		assert_has(ways, w)
	assert_true(s.word.reports[n.id].has(inc.id))


func test_giving_it_back_settles_only_this_theft() -> void:
	var inc := _steal(p, n)
	_agreeable()
	var item: Dictionary = p.carrying
	s.word.reports[n.id].append(999)
	say(one({"i": "bargain", "give": {"a": "putback", "name": item.name}, "get": _quiet(inc)}))
	assert_eq(c.restitution.cases.size(), 1, "they agree to wait and look: " + str(c.active.log.back().text))
	if c.restitution.cases.is_empty():
		return
	assert_eq(p.carrying, item, "a promise moves nothing")
	assert_false(s.word.reports[n.id].has(inc.id), "they hold their tongue")
	assert_true(s.word.reports[n.id].has(999))
	var r: Dictionary = c.restitution.cases.values().front()
	s.mode.act("conversation_leave")
	assert_true(book.summary(p).contains(item.name), "it is on your list")
	s.mode.act("return", [friend.id])
	assert_true(r.placed)
	s.total_minutes = r.due
	n.tile = friend.bed_tile
	c.restitution.at_chest(n, friend, item.id)
	assert_eq(r.state, "verified")


func test_a_broken_promise_to_return_it_frees_the_witness() -> void:
	var inc := _steal(n, p)
	var item: Dictionary = n.carrying
	n.traits.greed = 0.1
	n.traits.pride = 0.1
	assert_eq(c.active.log[0].speaker, n.id, "the thief comes to you")
	say(one({"i": "bargain", "give": _quiet(inc), "get": {"a": "putback", "name": item.name}}))
	assert_eq(c.restitution.cases.size(), 1, c.active.log.back().text)
	if c.restitution.cases.is_empty():
		return
	s.mode.act("conversation_leave")
	var r: Dictionary = c.restitution.cases.values().front()
	assert_false(c.restitution.can_check(p, friend), "not before the time")
	s.total_minutes = r.due
	s.mode.act("check_return", [friend.id])
	assert_eq(r.state, "missing")
	assert_true(s.word.reports[p.id].has(inc.id), "you may report it after all")
	assert_eq(n.carrying, item)


func test_a_coin_for_silence() -> void:
	n.coins = 1
	n.traits.greed = 0.2
	var inc := _steal(n, p)
	var coins: int = p.coins
	assert_eq(c.active.log[0].line.ideas[0].i, "bargain", "they offer first")
	assert_eq(p.coins, coins)
	answer({"i": "accept"})
	assert_eq([p.coins, n.coins], [coins + 1, 0])
	assert_true(c.information.sealed(p, "incident:%d" % inc.id))
	assert_true(s.word.reports_about(p, n).is_empty())


func test_a_chore_for_silence_is_kept_by_work_and_broken_by_none() -> void:
	for kept in [true, false]:
		var inc := _steal(p, n)
		_agreeable()
		n.job = "dust"
		n.duty_room = s.map.room_at(friend.bed_tile)
		n.chores_done = false
		var tile: Vector2i = s.map.dustiest_tile(n.duty_room, p.id)
		s.map.dust[s.map.idx(tile)] = 0.9
		say(one({"i": "bargain", "give": {"a": "dust", "room": n.duty_room}, "get": _quiet(inc)}))
		var job: Dictionary = book.current(p)
		assert_eq(job.get("state"), "active", c.active.log.back().text if not c.active.is_empty() else "")
		if job.is_empty():
			return
		assert_false(s.word.reports[n.id].has(inc.id))
		s.mode.act("conversation_leave")
		if kept:
			p.tile = tile
			p._player_dusted(tile)
			assert_eq(job.state, "kept")
			assert_true(c.information.sealed(n, "incident:%d" % inc.id))
			after_each()
			before_each()
		else:
			s.total_minutes = job.until + 1.0
			book.step(1.0)
			assert_eq(job.state, "broken")
			assert_false(c.information.sealed(n, "incident:%d" % inc.id))
			assert_true(s.word.reports[n.id].has(inc.id), "the report is theirs to make again")


func test_a_flat_denial_to_a_witness_is_a_lie_they_see() -> void:
	var inc := _steal(p, n)
	var line := one({"i": "deny", "claim": {"p": "did", "who": p.id, "what": "theft", "to": friend.id, "key": "incident:%d" % inc.id}})
	line.ideas[0].re = {"n": 0, "k": 0}
	assert_true("[LIE]" in c.preview(line), c.preview(line))
	say(line)
	assert_true(s.word.reports[n.id].has(inc.id), "it settles nothing")


func test_the_owner_can_contradict_a_claim_of_permission() -> void:
	var inc := _steal(p, n)
	n.rel_to(p.id).affection = 1.0
	n.rel_to(p.id).respect = 1.0
	var leave := {"p": "fact", "who": p.id, "key": "leave:%d" % inc.id}
	var row: Array = c.pieces._claims("inform", "claim", p, n, {}).filter(func(x): return x[1].get("key", "") == leave.key)
	assert_eq(row.size(), 1, "you can say the owner let you")
	if row.is_empty():
		return
	var line := one({"i": "inform", "claim": row[0][1]})
	assert_true("[LIE]" in c.preview(line), c.preview(line))
	say(line)
	assert_eq(c.restitution.cases.size(), 1, "they mean to ask the owner")
	if c.restitution.cases.is_empty():
		return
	assert_false(s.word.reports[n.id].has(inc.id))
	s.mode.act("conversation_leave")
	var r: Dictionary = c.restitution.cases.values().front()
	c.restitution.verify(n, r)
	assert_eq(r.state, "waiting", "the owner is not here")
	friend.tile = n.tile
	c.restitution.verify(n, r)
	assert_eq(r.state, "contradicted")
	assert_true(s.word.reports[n.id].has(inc.id))
	assert_eq(c.history.recent(n, p).kind, "deceit")


func test_showing_the_stolen_thing_is_evidence() -> void:
	var inc := _steal(p, n)
	var item: Dictionary = p.carrying
	say(one({"i": "gesture", "gesture": "show", "item": {"name": item.name}}))
	var key := Vector2i(inc.id, n.id)
	assert_true(c.encounters.inspections.has(key))
	assert_eq(p.carrying, item, "looking is not taking")
	assert_true(s.word.reports[n.id].has(inc.id), "and buys no silence")


func test_a_guard_job_paid_in_coin_and_one_walked_away_from() -> void:
	talk()
	_agreeable()
	p.coins = 3
	var had: int = n.coins
	assert_true(c.deeds.exchange(p, n, {"a": "coin", "n": 1}, {"a": "guard"}, true, 90.0))
	assert_eq([p.coins, n.coins], [2, had], "the coin waits for the work")
	var j: Dictionary = book.jobs.values().back()
	n.goal_key = "promise"
	n.tile = s.map.WELL_SIDE
	s.total_minutes += 91
	book.step(1)
	assert_eq(j.state, "broken")
	assert_eq(p.coins, 3, "and comes back when it is not done")


func test_fetching_a_tool_and_losing_it() -> void:
	talk()
	var h = s.gear.make("bucket")
	s.gear._to_ground(n.tile, h)
	var row: Array = c.deeds.ground_tools(p).filter(func(a): return a.uid == h.uid)
	assert_eq(row.size(), 1)
	assert_true(c.deeds.commit(n, p, row[0]))
	var j: Dictionary = book.jobs.values().back()
	n.goal_key = "promise"
	book.step(1)
	assert_eq(s.gear.hand_of(n).uid, h.uid)
	book.step(1)
	assert_eq(s.gear.hand_of(p).uid, h.uid)
	assert_eq(j.state, "kept")


func test_keeping_somebody_talking() -> void:
	talk()
	settle(friend, n.tile + Vector2i.DOWN)
	assert_true(c.deeds.commit(n, p, {"a": "distract", "who": friend.id}))
	n.goal_key = "promise"
	for i in 4:
		book.step(1)
	assert_eq(book.jobs.values().back().state, "kept")


func test_a_secret_meeting_told_to_someone_else_is_betrayal() -> void:
	t.schedule(p, n, "meet", 945.0)
	talk()
	assert_true(c.deeds.commit(n, p, {"a": "secret"}))
	c.finish()
	n.traits.loyalty = 0.1
	n.traits.honesty = 0.1
	friend.tile = n.tile + Vector2i.DOWN
	assert_false(s.minds.gossip(n, friend).is_empty())
	assert_eq(book.jobs[1].state, "betrayed")


func test_a_debt_is_called_in_and_paid_by_work() -> void:
	n.job = "dust"
	n.duty_room = "west_dorm"
	n.chores_done = false
	for i in s.map.dust.size():
		if s.map.dust[i] > 0.0:
			s.map.dust[i] = 0.7
	book.credit(p, n)
	c.next_invitation_at = 0.0
	assert_eq(book.debtor(n, c), p, "%s %s" % [book._can_call(n, p), c.can_approach(n, p)])
	c.cooldowns.clear()
	assert_true(c.begin(n, p))
	var asked: Array = c.active.log[0].line.ideas.filter(func(d): return d.get("act", {}).get("a", "") == "dust")
	assert_eq(asked.size(), 1, "they ask for what you owe: " + c.active.log[0].text)
	if asked.is_empty():
		return
	assert_eq(book.owed(p, n), 1)
	answer({"i": "accept"})
	assert_eq(book.owed(p, n), 0)
	var j: Dictionary = book.current(p)
	assert_eq(j.get("state"), "active")
	s.mode.act("conversation_leave")
	p.tile = j.tile
	p._dusted(j.tile)
	assert_eq(j.state, "kept")


func test_a_tool_changes_hands_only_if_they_still_hold_it() -> void:
	talk()
	var h = s.gear.make("bucket")
	s.gear.receive(n, h)
	assert_true(c.deeds.commit(n, p, {"a": "hand", "uid": h.uid, "name": h.name}))
	assert_eq(s.gear.hand_of(p).uid, h.uid)
	assert_false(c.deeds.commit(n, p, {"a": "hand", "uid": h.uid, "name": h.name}))


func test_a_meeting_is_kept_and_never_double_booked() -> void:
	talk()
	var at: float = t.open_times(p, n).front()
	hear({"i": "invite", "outing": {"a": "meet", "place": "board", "at": at}})
	answer({"i": "accept"})
	assert_eq(t.plans.size(), 1)
	if t.plans.is_empty():
		return
	var plan: Dictionary = t.plans[1]
	assert_false(t.open_times(friend, n).has(at))
	assert_true(s.mode.journal.has("social:1"))
	s.mode.act("conversation_leave")
	s.total_minutes = plan.at
	for d in [p, n]:
		d.tile = t.destination(plan, d)
	t.step()
	assert_eq(plan.status, "kept")


func test_a_physician_hears_who_is_sick() -> void:
	var doc = s.by_id[s.outdoors.physician_id]
	n.wounds["cut"] = 0.5
	assert_true(c.deeds.commit(p, n, {"a": "physician", "who": n.id}))
	assert_eq(s.outdoors.social_care[n.id].state, "promised")
	settle(doc, p.tile + Vector2i.RIGHT)
	c.cooldowns.clear()
	c.finish()
	assert_true(c.begin(p, doc))
	var row: Array = c.pieces._claims("inform", "claim", p, doc, {}).filter(func(x): return x[1].get("key", "") == "care:%d" % n.id)
	assert_true(row.size() > 0, "their state is something you can tell")
	if row.is_empty():
		return
	say(one({"i": "inform", "claim": row[0][1]}))
	assert_eq(s.outdoors.social_care[n.id].state, "notified")


func test_a_spill_is_remembered_for_how_people_took_it() -> void:
	n.traits.kindness = 0.0
	s._spill(p, [n])
	assert_eq(c.history.recent(p, n).kind, "mockery")
	n.traits.kindness = 1.0
	s._spill(p, [n])
	assert_eq(c.history.recent(p, n).kind, "kindness")
