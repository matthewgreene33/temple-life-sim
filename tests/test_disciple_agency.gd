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
