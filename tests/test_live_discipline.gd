extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")


func _ready_pair(sim, accused):
	var elder = sim.cast[0]
	for d in [elder, accused]:
		d._abort()
		d.tile = sim.map.BOARD_FRONT
		d.goal_key = ""
	return elder


func test_composer_notice_board_damage_opens_chat_and_sentence_cannot_be_walked_off() -> void:
	var sim := H.start(tree, 41)
	sim.total_minutes = 550.0
	var player = sim.mode.player
	var elder = _ready_pair(sim, player)
	sim.law.punish["minor"] = {"kind": "kneel", "mins": 6.0, "text": "kneeling in the courtyard"}
	var board: Vector2i = sim.map.BOARD
	player.fortune = -1.0   # the Elder beside them is sure to notice
	sim.mode.act("smash", [board.x, board.y])
	for minute in 30:
		if sim.word.incidents.is_empty():
			elder.tile = sim.map.BOARD_FRONT   # they stay near while the board is broken
		sim._sim_step(1.0)
		if sim.conversations.is_discipline():
			break
	assert_true(sim.conversations.is_discipline(), "the real board-smashing command leads to a discipline conversation")
	if not sim.conversations.is_discipline():
		H.stop(sim)
		return
	assert_not_null(sim.mode._conversation_panel, "the existing conversation UI shows the charge")
	assert_true("damaged temple property" in sim.conversations.active["log"][0]["text"], "the Elder names the offence")
	var at_stop: Vector2i = player.tile
	sim.mode._order({"kind": "walk", "tile": sim.map.GATE_INSIDE})
	player.drive(Vector2i.RIGHT, 2.0, 8.0)
	sim.mode.act("conversation_leave")
	assert_eq(player.tile, at_stop, "the player cannot walk away during the charge")
	assert_true(sim.conversations.is_discipline(), "the charge cannot be dismissed")
	var confess: Array = sim.conversations.quick_replies().filter(func(q): return q.id == "confess")
	assert_eq(confess.size(), 1, "you can admit it")
	assert_eq(sim.word.stats["judged"], 0)
	if confess.is_empty():
		H.stop(sim)
		return
	assert_true(sim.mode.say_line({"ideas": [confess[0].idea], "tone": 0, "volume": 1, "all": false}))
	assert_true(sim.conversations.active.get("discipline_answered", false), "the chat gives the ruling")
	assert_true("kneeling" in sim.conversations.active["log"][-1]["text"], "it names the actual sentence")
	assert_eq(sim.word.stats["judged"], 1, "the reported deed is judged once")
	sim.mode.act("conversation_leave")
	sim.mode._order({"kind": "walk", "tile": sim.map.GATE_INSIDE})
	assert_true(sim.law.serving_sentence(player), "the sentence runs before free movement resumes")
	for minute in 50:
		sim._sim_step(1.0)
		if not sim.law.serving_sentence(player):
			break
	assert_false(sim.law.serving_sentence(player), "control returns after the punishment is served")
	assert_eq(sim.law.ledger[player.id]["status"], "served", "the Ledger records completion")
	H.stop(sim)


func test_npc_hears_same_charge_and_ruling_without_player_dialogue() -> void:
	var sim := H.start(tree, 41)
	var accused = sim.cast[3]
	var elder = _ready_pair(sim, accused)
	var inc: Dictionary = sim.word._incident(accused, "property_damage", "damaging the notice board", null, {})
	sim.word._open_case(inc, elder, elder)
	assert_true(sim.word.start_report_confrontation(elder, sim.word.cases[0]["id"]), "the Elder starts the NPC encounter")
	assert_true(sim.word.confronting(accused), "the NPC has its own active hearing")
	assert_eq(accused.activity, "court", "the NPC stops to listen too")
	assert_true(sim.conversations.active.is_empty(), "two NPCs do not open the player's chat")
	H.advance(sim, 5)
	assert_eq(sim.word.stats["judged"], 1, "the NPC response advances the ordinary ruling")
	assert_false(sim.word.confronting(accused), "the encounter ends after the ruling")
	assert_true(sim.law.ledger[accused.id]["serious"] > 0, "the same fault is recorded for the NPC")
	H.stop(sim)


func test_visible_target_reaims_approach_before_the_old_tile() -> void:
	var sim := H.start(tree, 41)
	var target = sim.mode.player
	var elder = _ready_pair(sim, target)
	# Pick two visible destinations in the same courtyard, both reachable from the Elder.
	var positions: Array = []
	for x in sim.map.W:
		var t := Vector2i(x, elder.tile.y)
		if sim.map.walkable(t) and sim.map.in_view(elder.tile, t) and absi(x - elder.tile.x) >= 5:
			if not sim.map.find_path(elder.tile, t).is_empty():
				positions.append(t)
	assert_true(positions.size() >= 2, "the Elder has two visible reachable destinations")
	if positions.size() < 2:
		H.stop(sim)
		return
	target.tile = positions.front()
	var inc: Dictionary = sim.word._incident(target, "property_damage", "damaging the notice board", null, {})
	sim.word._open_case(inc, elder, elder)
	var cs: Dictionary = sim.word.cases[0]
	elder.plan = sim.word._seek_culprit(elder, cs["id"], 0)
	elder._next_step()
	target.tile = positions.back()
	elder._walk(0.1)
	assert_eq(elder.approach_destination, target.tile, "the route changes before reaching the previously seen tile")
	assert_eq(cs["last_seen"], target.tile, "a fresh sighting updates the case")
	var last_seen: Vector2i = target.tile
	target.tile = sim.map.COOK_SPOT
	assert_false(sim.map.in_view(elder.tile, target.tile), "the kitchen is out of sight from the courtyard")
	elder._walk(0.1)
	assert_eq(cs["last_seen"], last_seen, "walking behind a wall does not reveal the new tile")
	H.stop(sim)


func test_friendly_invitation_can_reach_someone_mid_step() -> void:
	var sim := H.start(tree, 41)
	var player = sim.mode.player
	var caller = _ready_pair(sim, player)
	player.moving = true   # walking: pixel movement has no step target, only "walked this frame"
	assert_true(sim.conversations.begin(caller, player), "a nearby speaker can start a conversation while the player moves")
	assert_not_null(sim.mode._conversation_panel, "the invitation is visible")
	sim.mode.act("conversation_leave")
	assert_true(sim.conversations.active.is_empty(), "a friendly invitation can still be declined")
	H.stop(sim)



func test_an_innocent_person_can_deny_a_charge_and_be_believed() -> void:
	var sim := H.start(tree, 41)
	var player = sim.mode.player
	var elder = _ready_pair(sim, player)
	elder.rel_to(player.id).affection = 1.0
	elder.rel_to(player.id).respect = 1.0
	elder.traits.kindness = 1.0
	var inc: Dictionary = sim.word._incident(player, "property_damage", "damaging the notice board", null, {"false": true})
	inc["false"] = true
	sim.word._open_case(inc, elder, elder)
	assert_true(sim.word.start_report_confrontation(elder, sim.word.cases[0]["id"]))
	var deny: Array = sim.conversations.quick_replies().filter(func(q): return q.id == "dispute")
	assert_eq(deny.size(), 1, "you can say it is not so")
	if not deny.is_empty():
		var line := {"ideas": [deny[0].idea], "tone": 0, "volume": 1, "all": false}
		assert_false(sim.conversations.preview(line).begins_with("["), "and it is no lie: " + sim.conversations.preview(line))
		sim.mode.say_line(line)
	assert_true(sim.conversations.active.get("discipline_answered", false), "the Elder rules on it")
	H.stop(sim)
