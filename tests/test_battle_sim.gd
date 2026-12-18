extends "res://tests/lib/test_case.gd"
## The in-game battle simulator (F6): the ATB rules (scripts/battle/atb_rules.gd, atb_battle.gd)
## and the screen that runs them over the real temple (scripts/battle/battle_sim_screen.gd).

const H := preload("res://tests/lib/sim_harness.gd")
const R = preload("res://scripts/battle/atb_rules.gd")
const Battle = preload("res://scripts/battle/atb_battle.gd")


func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func _even_disciple(side: String, id: int) -> Dictionary:
	var s := {"side": side, "kind": "disciple", "name": "D%d" % id, "control": "ai", "realm": 0, "weapon": "sword",
		"blade": "plain", "affection": 0.5, "stats": {}}
	for st in R.STATS:
		s["stats"][st] = 0.4
	return s


func test_odds_table_adds_up_and_the_neck_stays_rare() -> void:
	var T := R.default_tuning()
	var a = R.make_disciple(_even_disciple("ally", 1), T)
	var d = R.make_disciple(_even_disciple("enemy", 2), T)
	for part in d.parts:
		var tab: Dictionary = R.odds_table(a, d, part, T)
		var total: float = tab["miss"]
		for r in tab["rows"]:
			total += r["pct"]
		assert_between(total, 0.999, 1.001, "%s: odds add up to 100%%" % part["name"])
		if part["group"] != "neck":
			for r in tab["rows"]:
				if r["part"]["group"] == "neck":
					assert_true(r["pct"] < 0.021, "a stray blow finds the neck at most 2%% of the time (%s)" % part["name"])


func test_even_ai_duels_finish_and_split_close_to_even() -> void:
	var T := R.default_tuning()
	var wins := {"ally": 0, "enemy": 0, "none": 0}
	for i in 60:
		var fs := [R.make_disciple(_even_disciple("ally", 1), T), R.make_disciple(_even_disciple("enemy", 2), T)]
		var b = Battle.new({"fighters": fs, "mode": "duel", "terms": "any", "fire": false, "tuning": T, "seed": 1000 + i})
		var r: Dictionary = b.step(400000)
		assert_eq(r["need"], "done", "duel %d ends" % i)
		wins[r["result"]["winner"]] += 1
	assert_between(float(wins["ally"]), 15.0, 45.0, "even duels split roughly evenly: %s" % wins)


func test_f6_opens_it_over_the_temple_and_every_quick_setup_plays_out() -> void:
	var sim = H.start(tree, 777)
	var bs = sim.battle_sim
	assert_not_null(bs, "the Season has a battle simulator")
	assert_false(bs.visible, "closed at the start")
	bs._unhandled_input(_key(KEY_F6))
	assert_true(bs.visible, "F6 opens it")
	assert_eq(sim.speed_index, 0, "time stands still while it is open")
	for which in ["duel", "hunt5", "core", "team"]:
		bs._preset(which)
		bs.start_fight()
		var n: int = bs.setup["allies"].size() + bs.setup["enemies"].size()
		assert_eq(bs._nodes.size(), n, "%s: everyone stands on the stage" % which)
		for f in bs.battle.fighters:
			var node = bs._nodes[f.id]["node"]
			if f.kind == "disciple":
				assert_eq(node.facing, Vector2i(1, 0) if f.side == "ally" else Vector2i(-1, 0), "%s: %s faces the other side" % [which, f.name])
			else:
				assert_true(node is Node2D and node.beast_name != "", "%s: the beast is a real generated Beast" % which)
		var done := false
		for i in 4000:
			bs._process(0.25)
			if not bs.need.is_empty():
				if bs.need["need"] == "done":
					done = true
					break
				bs._auto_answer()
		assert_true(done, "%s: the fight reaches an end" % which)
	bs._unhandled_input(_key(KEY_F6))
	assert_false(bs.visible, "F6 closes it")
	H.stop(sim)


func test_the_debug_menu_opens_it() -> void:
	var sim = H.start(tree, 778)
	assert_eq(sim.debug_menu.open_battle_sim(), "", "the F1 menu button works")
	assert_true(sim.battle_sim.visible, "and the simulator is open")
	sim.battle_sim.close()
	H.stop(sim)


func test_with_the_3d_view_on_the_fight_stands_in_the_live_temple() -> void:
	var sim = H.start(tree, 779)
	if sim.diorama_view == null or not sim.diorama_view.visible:
		sim.toggle_diorama()
	var dv = sim.diorama_view
	var bs = sim.battle_sim
	bs._unhandled_input(_key(KEY_F6))
	for which in ["duel", "hunt5"]:
		bs._preset(which)
		bs.start_fight()
		assert_true(bs._live, "%s: played in the live view" % which)
		assert_true(dv.battle_focus is Vector3, "%s: the camera flies to the fight" % which)
		assert_eq(dv.battle_pitch, 18.0, "%s: at the pitch the battle frames are drawn at" % which)
		var rng := RandomNumberGenerator.new()
		for f in bs.battle.fighters:
			var e: Dictionary = bs._nodes.get(f.id, {})
			assert_true(e.has("f3d"), "%s: %s stands in the 3D scene" % [which, f.name])
			var n = e["f3d"]
			assert_eq(n.get_parent(), dv.vp, "%s: %s is in the temple's 3D world" % [which, f.name])
			if f.kind == "disciple" and n.kind == "disciple":
				assert_gte(n._parts.size(), 6, "%s: %s wears every layer of their own look" % [which, f.name])
				if n.armed:
					assert_not_null(n.sword, "%s: %s holds their own sword, drawn from its recipe" % [which, f.name])
					n._process(0.01)
					assert_true(n.sword.global_position.distance_to(n.global_position) < 2.5, "%s: %s's sword is in their hand" % [which, f.name])
				var s: String = n.strike({"kind": "sword"} if n.armed else {"kind": "kungfu"}, rng)
				assert_true(s in (["slash", "thrust"] if n.armed else ["punch", "kick"]), "%s: %s strikes (%s)" % [which, f.name, s])
		var done := false
		for i in 4000:
			bs._process(0.25)
			if not bs.need.is_empty():
				if bs.need["need"] == "done":
					done = true
					break
				bs._auto_answer()
		assert_true(done, "%s: the fight reaches an end" % which)
	bs._unhandled_input(_key(KEY_F6))
	assert_true(dv.battle_focus == null, "closing sends the camera back")
	H.stop(sim)
