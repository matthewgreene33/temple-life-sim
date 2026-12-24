extends "res://tests/lib/talk_case.gd"
## Plans made in talk are carried out: people turn up, do their part, and it goes well or badly.
var who
var ve


func before_each() -> void:
	super.before_each()
	ve = c.ventures
	who = s.cast.filter(func(d): return d != p and d != n and d != friend and d.role == "outer" and d.age >= 18)[0]
	s.total_minutes = 1440.0 + 800.0
	s.mode.set_watch(true)
	for d in [n, friend, who]:
		d.rel_to(p.id).grudge = 0.0
		d.scheme = {}
		d.carrying = null


## n and friend agree, and are standing at the well when the hour comes.
func start(id: String, more := {}) -> Dictionary:
	var plan := {"id": id, "who": who.id, "does": n.id}
	plan.merge(more, true)
	ve.agree(n, friend, plan)
	var v: Dictionary = ve.list.back()
	s.total_minutes = float(t.plans[v.meet].at)
	for d in [n, friend]:
		settle(d, d.free_spot_near(s.map.WELL_SIDE, 1))
	t.step()
	ve.step()
	assert_eq(v.stage, "act", "both came, so it begins")
	return v


## Walks through somebody's plan at once: go there, do it.
func act(d) -> void:
	for step in ve.make_plan(d):
		if step.has("walk"):
			settle(d, step.walk)
		if step.has("done"):
			step.done.call()
		if step.has("call"):
			step.call.call()


func away(d, from: Vector2i) -> void:
	for tile in [s.map.GATE_INSIDE, s.map.WELL_SIDE, s.map.BOARD_FRONT, s.map.COOK_SPOT]:
		if tile.distance_to(from) > 14.0:
			settle(d, tile)
			return


func test_a_plan_is_said_with_a_time_and_a_part_for_each() -> void:
	s.mode.set_watch(false)
	talk()
	for id in Data.rows("plans").map(func(r): return r.id):
		var d := {"i": "plot", "plan": {"id": id}}
		if id != "sneak":
			d.plan.who = who.id
		d.meet_at = int(ve.times(id, p, n).front())
		assert_eq(c.pieces.problem(one(d), p, n, func(_re): return {}), "", id)
		var text: String = c.words.line(one(d), p, n)
		assert_true("Meet me at the well" in text and not "{" in text, text)
	assert_eq(c.pieces.fields({"i": "plot", "plan": {"id": "sneak"}, "who_does": "me"}, p, n).filter(func(f): return f.path == ["who_does"]), [], "nobody has to speak first at night")


func test_nobody_comes_and_nothing_happens() -> void:
	ve.agree(n, friend, {"id": "humble", "who": who.id, "does": n.id})
	var v: Dictionary = ve.list.back()
	s.total_minutes = float(t.plans[v.meet].at) + 60.0
	t.step()
	ve.step()
	assert_eq([v.stage, v.state], ["over", "nobody"])


func test_a_theft_needs_the_empty_room_and_a_lookout() -> void:
	assert_false(s.crime._chest_loot(who).is_empty(), "they own something")
	var v := start("steal")
	for d in s.cast:
		if s.map.room_at(d.tile) == who.dorm or d == who:
			away(d, who.bed_tile)
	act(friend)
	assert_true(friend.tile.distance_to(ve.post(v)) <= 5.0, "at the door")
	assert_true(s.map.room_at(friend.tile) != who.dorm, "not in the room")
	assert_true(ve.covers(n, friend), "a partner is not a witness")
	act(n)
	ve.step()
	assert_eq(s.crime.thefts.back().thief, n.id)
	assert_eq([v.state, v.backed], ["done", true])
	assert_eq(book.owed(n, friend), 1, "the lookout is owed")
	assert_eq(n.scheme.stage, "carrying", "and it still has to be hidden")


func test_a_lookout_who_wanders_off_is_resented() -> void:
	var v := start("steal")
	for d in s.cast:
		if s.map.room_at(d.tile) == who.dorm or d == who:
			away(d, who.bed_tile)
	away(friend, ve.post(v))
	act(n)
	ve.step()
	assert_false(v.backed)
	assert_true(float(n.rel_to(friend.id).grudge) > 0.05)


func test_two_go_and_make_a_fool_of_somebody() -> void:
	var v := start("humble")
	settle(who, s.map.BOARD_FRONT)
	act(friend)
	c.cooldowns.clear()
	act(n)
	assert_eq([v.state, v.backed], ["done", true])
	assert_true(float(who.rel_to(friend.id).grudge) > 0.05, "they remember who laughed")
	assert_true(c.talks.any(func(x): return n.id in [x.opener, x.other] and who.id in [x.opener, x.other]), "it was a real talk")


func test_a_visit_cheers_somebody_up() -> void:
	var v := start("cheer")
	settle(who, s.map.BOARD_FRONT)
	var before: float = who.rel_to(friend.id).affection
	act(friend)
	c.cooldowns.clear()
	act(n)
	assert_eq(v.state, "done")
	assert_true(float(who.rel_to(friend.id).affection) > before)


func test_they_compare_what_they_know_before_they_ask() -> void:
	c.facts.believe(friend, p, {"p": "did", "who": who.id, "what": "theft", "src": "saw"}, false)
	assert_eq(ve.line_for("press", n, who), {}, "n knows nothing to ask about")
	start("press")
	var l: Dictionary = ve.line_for("press", n, who)
	assert_eq(l.ideas[0].i, "interrogate")
	var k: Dictionary = c.facts.known(n).filter(func(x): return x.who == who.id and x.p == "did")[0]
	assert_eq(k.src, "told:%d" % friend.id, "it is still only something they were told")


func test_watching_ends_when_there_is_something_to_report() -> void:
	var v := start("expose")
	act(n)
	ve.step()
	assert_eq(v.stage, "act")
	s.word.reports.erase(friend.id)
	var inc: Dictionary = s.word._incident(who, "slack", "sleeping through chores", null, {})
	inc.witnesses.append(friend.id)
	ve.step()
	assert_eq([v.state, v.finder], ["done", friend.id])
	assert_true(inc.id in s.word.reports[friend.id], "and they carry it to an Elder")


func test_nothing_seen_is_no_proof_unless_they_lie() -> void:
	n.traits.honesty = 0.9
	var v := start("expose")
	v.count = 9
	var before: int = s.law.stats.false_accusations
	ve.step()
	assert_eq([v.state, s.law.stats.false_accusations], ["nothing", before])


func test_cleaning_for_somebody() -> void:
	who.duty_room = "refectory"
	for i in s.map.dust.size():
		if s.map.room_ids[i] == "refectory":
			s.map.dust[i] = 1.0
	var v := start("work")
	settle(who, s.map.rooms["refectory"]["rect"].get_center())
	var before: float = who.rel_to(friend.id).affection
	for i in 3:
		act(n)
		act(friend)
	settle(who, friend.free_spot_near(friend.tile, 1))
	ve.step()
	assert_eq(v.state, "done")
	assert_true(float(who.rel_to(friend.id).affection) > before, "seen at it, and thanked")


func test_a_search_finds_what_was_hidden() -> void:
	var it: Dictionary = s.crime._chest_loot(who)[0]
	settle(p, who.bed_tile)
	p.scheme = {"type": "steal", "target": who.id, "owner": who.id, "stage": "start", "method": "empty_room"}
	s.crime.do_theft(p, who, it.id)
	p.scheme.stash = s.crime.stashes[0]
	settle(p, s.crime.stashes[0].tile)
	s.crime.hide_loot(p)
	assert_eq(it.stash, s.crime.stashes[0].id, "hidden")
	n.traits.honesty = 0.9
	var v := start("search")
	assert_eq(v.lost, [it.id])
	act(n)
	ve.step()
	assert_eq([v.state, v.get("finder", -1)], ["done", n.id])
	assert_eq(s.crime.ground_returns.get(n.id), it.id, "and they mean to give it back")


func test_out_of_bed_together() -> void:
	ve.agree(n, friend, {"id": "sneak", "does": n.id})
	var v: Dictionary = ve.list.back()
	assert_eq(fmod(t.plans[v.meet].at, 1440.0), 1350.0, "at night")
	s.total_minutes = float(t.plans[v.meet].at) - 10.0
	assert_eq(ve.candidates(n, true)[0].key, "plot", "they get up for it")
	s.total_minutes += 10.0
	for d in [n, friend]:
		settle(d, d.free_spot_near(s.map.WELL_SIDE, 1))
	t.step()
	ve.step()
	var before: float = n.rel_to(friend.id).affection
	for d in [n, friend]:
		settle(d, d.free_spot_near(s.map.HIDE_SPOT, 1))
	for i in 15:
		ve.step()
	assert_eq(v.state, "done")
	assert_true(float(n.rel_to(friend.id).affection) > before)


func test_a_false_friend_tells() -> void:
	friend.rel_to(who.id).affection = 0.6
	ve.agree(n, friend, {"id": "steal", "who": who.id, "does": n.id}, false)
	var v: Dictionary = ve.list.back()
	s.total_minutes = float(t.plans[v.meet].at) - 5.0
	assert_eq(t.next_meeting(friend), {}, "they never meant to come")
	assert_false(t.next_meeting(n).is_empty(), "the other one goes and waits")
	assert_eq(s.word.reports[friend.id].size(), 1, "an Elder will hear of it")
	var l: Dictionary = c.afterwards.lines(friend, who)[0]
	assert_eq(c.pieces.problem(l, friend, who, func(_re): return {}), "")
	assert_true("plot" in c.words.line(l, friend, who), c.words.line(l, friend, who))


func test_the_player_does_their_own_part() -> void:
	s.mode.set_watch(false)
	ve.agree(p, n, {"id": "humble", "who": friend.id, "does": p.id})
	var v: Dictionary = ve.list.back()
	assert_true("Meet at the well" in book.summary(p), book.summary(p))
	s.total_minutes = float(t.plans[v.meet].at)
	for d in [p, n]:
		settle(d, d.free_spot_near(s.map.WELL_SIDE, 1))
	t.step()
	ve.step()
	assert_true("speak first" in book.summary(p), book.summary(p))
	assert_eq(ve.candidates(p, false), [], "nobody moves the player")
	settle(friend, p.free_spot_near(p.tile, 1))
	c.say(p, friend, one({"i": "mock", "flaw": c.answers.flaw(friend)}), {"id": -1, "opener": p.id, "other": friend.id, "log": [], "closed": {}, "met": true, "pending": []})
	assert_eq([v.state, v.backed], ["done", true])
