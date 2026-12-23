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
		var aimed := false
		# A stronger fighter can fairly knock the player out in one blow, so fight again if that happens.
		for attempt in 4:
			if attempt > 0:
				bs._preset(which)
				bs.start_fight()
			done = false
			for i in 4000:
				bs._process(0.25)
				# A cultivator can spend 100 qi before the full 500-qi bar.
				# Play the preset using that actual button instead of waiting helplessly.
				if not aimed and bs.need.is_empty() and bs._strike_btn.visible:
					bs._strike_now()
				if not bs.need.is_empty():
					if bs.need["need"] == "done":
						done = true
						break
					if bs.need["need"] == "turn" and not aimed:
						aimed = true
						_aim_with_the_mouse(bs, which)
						continue
					bs._auto_answer()
			if aimed or not done:
				break
		assert_true(aimed, "%s: the player got a turn to aim" % which)
		assert_true(done, "%s: the fight reaches an end" % which)
	bs._unhandled_input(_key(KEY_F6))
	assert_false(bs.visible, "F6 closes it")
	H.stop(sim)


func test_a_cultivator_can_strike_before_the_bar_is_full() -> void:
	var sim = H.start(tree, 778)
	var bs = sim.battle_sim
	bs.open()
	bs._preset("core")
	bs.start_fight()
	var me = bs.battle.fighters.filter(func(f): return f.control == "player")[0]
	assert_true(me.cap > 100.0, "a Core Formation bar holds more than 100 (%d)" % me.cap)
	var struck := false
	for i in 4000:
		bs._process(0.1)
		if not bs.need.is_empty():
			if bs.need["need"] == "done":
				break
			bs._auto_answer()
			continue
		if bs._strike_btn.visible:
			assert_true(me.atb >= 100.0 and me.atb < me.cap, "the button shows between 100 and a full bar (%d of %d)" % [me.atb, me.cap])
			bs._unhandled_input(_key(KEY_SPACE))
			assert_eq(bs.need.get("need", ""), "turn", "Space starts your move at once")
			assert_true(bs.need.get("f") == me or bs._turn.get("f") == me, "it is your fighter's move")
			struck = true
			break
	assert_true(struck, "the strike-now button appeared before the bar was full")
	bs.close()
	H.stop(sim)


func test_with_qi_to_spare_you_may_chain_a_combo_or_pass() -> void:
	var sim = H.start(tree, 779)
	var bs = sim.battle_sim
	bs.open()
	var combos := 0
	var passed := false
	# A lucky blow can end a beast fight before the second combo comes up, so fight again if it does.
	for attempt in 4:
		combos = 0
		bs._preset("core")
		bs.start_fight()
		var me = bs.battle.fighters.filter(func(f): return f.control == "player")[0]
		for i in 8000:
			bs._process(0.1)
			if bs.need.is_empty():
				if me.atb >= 260.0 and bs._strike_btn.visible:
					bs._strike_now()
				continue
			if bs.need["need"] == "done":
				break
			if bs.need["need"] == "turn" and bs._turn.get("step", "") == "combo":
				combos += 1
				assert_true(me.atb >= 100.0, "a combo is offered only with 100 qi left (%d)" % me.atb)
				if combos == 1:
					bs._unhandled_input(_key(KEY_SPACE))
					assert_eq(bs._turn.get("step", ""), "action", "Space continues the combo into the move menu")
					bs._auto_answer()
				else:
					var before: float = me.atb
					bs._pass_turn()
					assert_true(bs.need.is_empty(), "passing hands the fight back to the bars")
					assert_eq(me.atb, before, "passing keeps the qi")
					passed = true
					break
				continue
			bs._auto_answer()
		if passed:
			break
	assert_true(combos >= 2, "a cultivator with a deep bar was offered a combo (%d)" % combos)
	assert_true(passed, "and could pass")
	bs.close()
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
		var aimed := false
		for i in 4000:
			bs._process(0.25)
			if not bs.need.is_empty():
				if bs.need["need"] == "done":
					done = true
					break
				if bs.need["need"] == "turn" and not aimed:
					aimed = true
					_aim_with_the_mouse(bs, which)
					continue
				bs._auto_answer()
		assert_true(aimed, "%s: the player got a turn to aim" % which)
		assert_true(done, "%s: the fight reaches an end" % which)
	bs._unhandled_input(_key(KEY_F6))
	assert_true(dv.battle_focus == null, "closing sends the camera back")
	H.stop(sim)


## Point at a part of the foe: it is the one picked out, and a click strikes there.
func _aim_with_the_mouse(bs, which: String) -> void:
	if not bs._live:
		bs._auto_answer()
		return
	var acts: Array = bs.battle.actions(bs._turn["f"]).filter(func(x): return x["type"] in ["sword", "kungfu"] and x["ok"])
	assert_false(acts.is_empty(), "%s: a strike is on offer" % which)
	bs._pick_action(acts[0])
	if bs._turn["step"] == "target":
		bs._turn["target"] = bs._turn["foes"][0]
		bs._turn["step"] = "part"
		bs._draw_turn()
	var tg = bs._turn["target"]
	var zones: Array = bs._aim_zones(tg)
	assert_eq(zones.size(), bs._aim_parts(tg).size(), "%s: every part of %s can be pointed at" % [which, tg.name])
	var z: Dictionary = zones.filter(func(q): return q["part"]["kind"] == "head")[0]
	bs.aim_mouse = z["segs"][0][0].lerp(z["segs"][0][1], 0.5)
	bs._update_aim()
	assert_eq(bs._aim_hover.get("part"), z["part"], "%s: the part under the mouse lights up" % which)
	assert_true(bs._aim_tip.visible and bs._aim_tip.text.find(z["part"]["name"]) >= 0, "%s: and the tip names it" % which)
	bs.aim_mouse = Vector2(-500, -500)
	bs._update_aim()
	assert_true(bs._aim_hover.is_empty(), "%s: nothing lights up away from the foe" % which)
	bs.aim_mouse = z["segs"][0][0]
	bs._update_aim()
	bs._aim_pick(bs._aim_hover["f"], bs._aim_hover["part"])
	assert_true(bs.need.is_empty(), "%s: a click strikes and the fight runs on" % which)
	bs.aim_mouse = null


func test_sever_is_precision_not_extra_damage_and_reports_resolved_part() -> void:
	var T := R.default_tuning()
	var a = R.make_disciple(_even_disciple("ally", 1), T)
	var d = R.make_disciple(_even_disciple("enemy", 2), T)
	var b = Battle.new({"fighters":[a,d],"mode":"hunt","terms":"any","fire":false,"tuning":T,"seed":912})
	var leg: Dictionary = d.parts.filter(func(p): return p.kind == "leg").front()
	var swing: float = b.raw_damage(a,d,leg,"sword",null,null)
	var cut: float = b.raw_damage(a,d,leg,"sever",null,null)
	assert_between(cut/swing,0.649,0.651,"sever uses less raw damage")
	b.damage(a,d,leg,5.0,{"kind":"sword"})
	var event = b.events.filter(func(e): return e.has("dmg")).back()
	assert_eq(event.part_key,leg.key)
	assert_eq(event.dmg,5)

func test_injury_changes_real_move_set_and_speed_without_double_penalty() -> void:
	var node = preload("res://scripts/beast.gd").new()
	node.generate_custom({"base":"cat","seed":44})
	var tuning := R.default_tuning()
	var beast = R.make_beast(node,tuning)
	var a = R.make_disciple(_even_disciple("ally",1),tuning)
	var b = Battle.new({"fighters":[a,beast],"mode":"hunt","seed":4})
	var before := R.fill_rate(beast,tuning)
	var pounce: Dictionary = beast.moves.filter(func(m): return m.get("needs")=="leg").front()
	for part in beast.parts:
		if part.kind!="leg":
			continue
		if R.working_parts(beast,"leg")==1:
			assert_true(R.injury_hint(beast,part).contains(pounce.name))
		part.hp = 0.0
		part.crippled = true
		b.on_cripple(beast,part)
		b.sever(a,beast,part)
		b.sever(a,beast,part)
	assert_eq(a.severed_count,node.total("leg"))
	assert_true(R.fill_rate(beast,tuning)<before)
	assert_false(R.available_move(beast,pounce))
	b.resolve({"att":beast,"def":a,"kind":"beast","move":pounce},{})
	assert_true(b.events.back().text.contains("can no longer"))
	R.write_beast_parts(beast,node)
	assert_true(node.stride_rate()<1.0)
	var later = R.make_beast(node,tuning)
	R.carry_beast_parts(later,node)
	assert_eq(later.speed,beast.speed)
	assert_eq(R.working_parts(later,"leg"),0)
	node.free()
