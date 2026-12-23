## Playing as a disciple: the game asks the player instead of rolling dice for their character,
## and the dusting chore can't get stuck on a cushion (tools/disciple_playtest.gd found these).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_the_player_is_never_a_secret_villain() -> void:
	for seed in [148, 185, 259, 296]:   # seeds where the player used to be handed a hidden heart
		var sim = H.start(tree, seed)
		var you = sim.mode.player
		for h in sim.season.hearts.hearts:
			assert_ne(int(h["who"]), you.id, "seed %d: the player is not the %s" % [seed, h["type"]])
		H.stop(sim)


func test_you_choose_your_plea_at_your_hearing() -> void:
	for plea in [0, 1]:
		var sim = H.start(tree, 5)
		var you = sim.mode.player
		var accuser = sim.cast.filter(func(d): return d != you and d.role == "outer")[0]
		sim.law.file_case(accuser, you, "slack", null, [], false)
		var c: Dictionary = sim.law.cases.back()
		var key := "plea:%d" % int(c["id"])
		assert_true(sim.mode.has_decision(key), "being accused asks how you will plead")
		sim.mode.act("decide", [key, plea])
		assert_false(sim.mode.has_decision(key), "the choice is made")
		for d in [sim.law.judge, you, accuser]:   # a plea is only heard from somebody who came
			d._abort()
			d.asleep = false
		sim.law.judge.tile = sim.law.JUDGE_SPOT
		you.tile = sim.law.JUDGE_SPOT
		sim.law._hold_hearing(c)
		var feed: Array = H.plain_feed(sim)
		var said: String = "confesses" if plea == 0 else "denies everything"
		assert_true(feed.any(func(l): return l.contains(you.given_name) and l.contains(said)), "the hearing follows your plea: " + said)
		H.stop(sim)


func test_a_letter_from_home_asks_before_sending_you_away() -> void:
	var sim = H.start(tree, 5)
	var you = sim.mode.player
	var l := {"id": 9001, "kind": "ill", "from": "Mother", "to": you.id}
	sim.kin.letters._effects(l, you)
	assert_true(sim.mode.has_decision("leave:9001"), "a sick parent: you are asked, not sent")
	assert_true(sim.cast.has(you), "still at the temple until you decide")
	sim.mode.act("decide", ["leave:9001", 1])
	assert_true(sim.cast.has(you), "staying keeps you here")
	var l2 := {"id": 9002, "kind": "ill", "from": "Mother", "to": you.id}
	sim.kin.letters._effects(l2, you)
	sim.mode.act("decide", ["leave:9002", 0])
	assert_false(sim.cast.has(you), "asking for leave takes you home")
	assert_true(sim.mode.skipping, "and the days away pass quickly")
	H.stop(sim)


func test_watch_mode_still_rolls_for_the_character() -> void:
	var sim = H.start(tree, 5)
	var you = sim.mode.player
	sim.mode.set_watch(true)
	assert_false(sim.mode.offer_decision(you, "x", "t", "t", [["a", func(): pass]], sim.total_minutes + 10.0), "no choices on autopilot")
	H.stop(sim)


func test_dusting_chore_works_on_a_cushion() -> void:
	var sim = H.start(tree, 7)
	var you = sim.mode.player
	var c: Vector2i = sim.map.cushions[0]
	sim.map.dust[sim.map.idx(c)] = 0.9
	you.tile = c
	var broom := {}
	for t in sim.gear.containers:
		for it in sim.gear.containers[t]["items"]:
			if str(it["kind"]) == "broom" and broom.is_empty():
				broom = {"t": t}
	assert_false(broom.is_empty(), "there is a broom somewhere")
	if broom.is_empty():
		H.stop(sim)
		return
	you._abort()   # the Season opens before dawn, with you asleep
	you.asleep = false
	sim.gear.take(you, broom["t"], "broom")
	assert_true(you.has_tool("broom"), "you hold a broom")
	you.tile = c
	assert_eq(str(you.available_action().get("kind", "")), "pray", "Enter on a cushion means pray")
	sim.mode._arrive({"kind": "dust", "tile": c})
	assert_eq(you.activity, "dust", "but a dusting order dusts")
	H.stop(sim)


func test_the_clock_shows_your_path_to_the_next_rank() -> void:
	var sim = H.start(tree, 5)
	var you = sim.mode.player
	var line: String = sim.progression.path_line(you)
	assert_true(line.begins_with("Next: Inner disciple"), "the goal line names the next rank: " + line)
	assert_true(line.contains("Merit"), "and the merit it needs")
	var before: float = you.merit
	for i in 6:
		sim.progression.on_practice(you)
	assert_between(you.merit - before, 0.59, 0.61, "practice earns merit, capped per day")
	H.stop(sim)


func test_a_favour_is_asked_in_person_and_kept_for_merit() -> void:
	var sim = H.start(tree, 5)
	var you = sim.mode.player
	H.advance(sim, int(790 - sim.minute_of_day()) + 2)   # after the midday meal someone asks
	assert_eq(sim.mode.favours.asking.size(), 1, "someone sets out to ask you a favour")
	var asked := false
	for i in 90:
		H.advance(sim, 1)
		if sim.conversations.active.has("favour"):
			asked = true
			break
	assert_true(asked, "they walk up and ask in the conversation window")
	if not asked:
		H.stop(sim)
		return
	var who = sim.conversations.partner()
	assert_true(absi(who.tile.x - you.tile.x) + absi(who.tile.y - you.tile.y) <= 2, "face to face")
	var replies: Array = sim.conversations.quick_replies()
	var ids: Array = replies.map(func(q): return q.idea.i)
	assert_has(ids, "accept", "you can agree")
	assert_has(ids, "refuse", "or decline")
	var yes: Dictionary = replies.filter(func(q): return q.idea.i == "accept" and not q.idea.has("condition"))[0].idea
	sim.mode.say_line({"ideas": [yes], "tone": 0, "volume": 1, "all": false})
	assert_eq(sim.mode.favours.active.size(), 1, "agreeing makes it a promise")
	var f: Dictionary = sim.mode.favours.active[0]
	var merit: float = you.merit
	sim.mode.favours._kept(f, sim.by_id[f["who"]])
	assert_gte(you.merit - merit, 0.5, "a kept favour earns merit")
	assert_true(sim.mode.favours.active.is_empty(), "kept favours are done")
	H.stop(sim)


func test_repeated_chore_steps_report_as_one_line() -> void:
	var sim = H.start(tree, 5)
	var you = sim.mode.player
	you._abort()
	you.asleep = false
	H.advance(sim, int(14 * 60 - sim.minute_of_day()))
	var n0: int = H.plain_feed(sim).filter(func(l): return l.contains("You finish")).size()
	for i in 4:
		you._start("dust", 3.0, "Dusting", Callable())
		H.advance(sim, 4)
	H.advance(sim, 10)
	var lines: Array = H.plain_feed(sim).filter(func(l): return l.contains("You finish"))
	assert_eq(lines.size() - n0, 1, "four dustings, one line")
	assert_true(lines.back().contains("4 times"), "that says how many: " + str(lines.back()))
	H.stop(sim)


func test_failed_walk_cannot_complete_remote_action() -> void:
	var sim = H.start(tree,4242)
	var d = sim.law.investigator
	d._abort()
	d.tile = d.bed_tile
	var completed := []
	d.plan = [{"walk":Vector2i(-1,-1)},{"call":func(): completed.append("unreachable")}]
	d._next_step()
	assert_true(d.path.is_empty())
	assert_true(d.plan.is_empty(),"unreachable walk cancels dependent plan")
	assert_true(completed.is_empty())
	d.plan = [{"walk":d.tile},{"call":func(): completed.append("already there")}]
	d._next_step()
	d._next_step()
	assert_eq(completed,["already there"],"already at legitimate destination is not failure")
	var t = sim.law.judge
	t._abort()
	t.tile = d.tile
	d.plan = [d._approach_step(t.tile,t,"test approach",1),{"call":func(): completed.append("remote conversation")}]
	d._next_step()
	t.tile = sim.map.GATE_INSIDE
	d._next_step()
	assert_eq(completed,["already there"],"moving target cannot trigger stale arrival")
	assert_true(d.plan.is_empty())
	H.stop(sim)
