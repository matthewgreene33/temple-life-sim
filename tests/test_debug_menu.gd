extends "res://tests/lib/test_case.gd"
## The F1 debug testing menu (scripts/ui/debug_menu.gd): spawning instruments.

const H := preload("res://tests/lib/sim_harness.gd")
const Instruments = preload("res://scripts/music/instruments.gd")


func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func test_f1_opens_and_closes_it() -> void:
	var sim = H.start(tree, 321)
	var dm = sim.debug_menu
	assert_not_null(dm, "the Season has a debug menu")
	assert_false(dm.is_open(), "closed at the start")
	dm._unhandled_input(_key(KEY_F1))
	assert_true(dm.is_open(), "F1 opens it")
	dm._unhandled_input(_key(KEY_QUOTELEFT))
	assert_false(dm.is_open(), "` closes it")
	H.stop(sim)


func test_spawns_every_instrument_beside_the_player() -> void:
	var sim = H.start(tree, 322)
	var dm = sim.debug_menu
	var p = sim.mode.player
	for id in Instruments.LIST:
		var msg: String = dm.spawn_instrument(id)
		assert_true(msg.begins_with("Debug: spawned"), "%s: %s" % [id, msg])
	assert_eq(dm.spawned.size(), Instruments.LIST.size(), "one of each")
	var kinds := {}
	for pair in dm.spawned:
		var t: Vector2i = pair[0]
		assert_true(sim.map.walkable(t), "on a walkable tile")
		assert_true(t != p.tile, "not under the player's feet")
		assert_true(Vector2(t - p.tile).length() <= 6.0, "%s lands near the player (%s vs %s)" % [pair[1]["inst"], t, p.tile])
		assert_true(sim.gear.ground_at(t).has(pair[1]), "and is really on the ground there")
		assert_true(sim.music.is_instrument(pair[1]), "it is a working instrument")
		kinds[pair[1]["inst"]] = true
	assert_eq(kinds.size(), 15, "all fifteen kinds")
	var msg: String = dm.clear_spawned()
	assert_eq(msg, "Debug: removed 15 spawned things still on the ground.", "tidy up")
	assert_true(dm.spawned.is_empty(), "nothing left to track")
	H.stop(sim)


func test_held_instruments_can_go_straight_to_hand() -> void:
	var sim = H.start(tree, 323)
	var dm = sim.debug_menu
	var p = sim.mode.player
	sim.gear.hands.erase(p.id)
	dm.into_hands = true
	var msg: String = dm.spawn_instrument("erhu")
	assert_eq(msg, "Debug: the erhu is in your hand.", msg)
	assert_eq(str(sim.gear.hand_of(p)["inst"]), "erhu", "the player holds it")
	assert_true(sim.mode.act("music", ["tune", "lively"]).begins_with("You play"), "and can play it")
	sim.mode.act("music", ["stop"])
	msg = dm.spawn_instrument("guzheng")
	assert_true(msg.begins_with("Debug: spawned"), "a big one still goes on the ground: %s" % msg)
	H.stop(sim)


func test_the_playtest_guide_opens_from_it() -> void:
	var sim = H.start(tree, 324)
	var dm = sim.debug_menu
	dm.toggle()
	assert_eq(dm.open_guide(), "", "opens")
	assert_true(dm.guide.is_open(), "the guide is up")
	assert_false(dm.is_open(), "and the menu is out of the way")
	assert_true(dm.guide.text.get_parsed_text().contains("Playtest"), "with the file's text in it")
	dm.guide._unhandled_input(_key(KEY_ESCAPE))
	assert_false(dm.guide.is_open(), "Esc shuts it")
	H.stop(sim)
