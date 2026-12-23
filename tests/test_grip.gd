extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")
const Live = preload("res://scripts/battle/live_battle.gd")
const R = preload("res://scripts/battle/atb_rules.gd")


func test_ambush_and_interrupted_tool_strike() -> void:
	var s = H.start(tree, 4242)
	s.mode.set_watch(false)
	var p = s.mode.player
	var g = s.gear
	var other = s.cast.filter(func(d): return d != p and g.scabbard_of(d) == null and g.hand_of(d) == null).front()
	var sword = g.make("sword")
	g.receive(p, g.make("scabbard"))
	g.receive(p, sword)
	var bucket = g.make("bucket")
	bucket.garden_water = 3
	var spare = g.make("bucket")
	g.receive(p, bucket)
	g.receive(p, spare)
	var live = Live.new(s.combat, "duel", 13)
	var f = live.add(p, "ally")
	var enemy = live.add(other, "enemy")
	var b = live.battle
	f.control = "player"
	enemy.control = "player"
	assert_false(R.has_sword(enemy), "skill cannot grant a sword")
	assert_false(R.has_sword(f), "sheathed sword cannot attack")
	assert_false(b.legal_strike(f, "kungfu"), "both hands full")
	f.atb = 29
	b.declare(enemy, {"type":"kungfu", "target":f, "part":f.parts[2]})
	b.choose_reaction({"type":"draw"})
	assert_eq(f.atb, 29.0, "unaffordable reaction spends nothing")
	assert_eq(g.hand_of(p), bucket, "no partial drop")
	f.atb = 60
	b.pending.options = b.reactions(f, b.pending)
	b.choose_reaction({"type":"draw"})
	assert_eq(f.atb, 30.0, "one drop and one draw")
	assert_eq(g.hand_of(p), sword, "exact sheathed sword now active")
	assert_eq(g.offhand_of(p), spare, "other hand preserved")
	assert_true(g.ground_at(p.tile).has(bucket), "dropped at actual tile")
	assert_eq(bucket.garden_water, 0, "spills when dropped")
	assert_not_null(b.pending, "preparation never evades a strike")
	b.choose_reaction({"type":"clear"})
	assert_eq(f.atb, 20.0, "two items cost two drops")
	assert_true(b.legal_strike(f, "kungfu"), "kung fu unlocked")
	b.choose_reaction({"type":"take"})
	assert_eq(b.pending, null, "incoming attack resolves once")
	assert_true(g.pick_up(p, p.tile, bucket.uid).ok, "same object recovered")
	bucket.garden_water = 3
	f.atb = 100
	b.do_turn(f, {"type":"tool", "target":enemy, "part":enemy.parts[2]})
	assert_eq(f.atb, 0.0, "tool attack spends a full attack")
	assert_eq(b.pending.move.uid, bucket.uid, "attack binds exact object")
	g.drop(p, "hand")
	g.pick_up(p, p.tile, spare.uid)
	var hp = enemy.hp
	b.choose_reaction({"type":"take"})
	assert_eq(enemy.hp, hp, "swapping identical buckets cancels attack")
	assert_eq(bucket.garden_water, 3, "cancelled swing did not spill")
	spare.garden_water = 3
	for i in 12:
		b.declare(f, {"type":"tool", "target":enemy, "part":enemy.parts[2]})
		b.choose_reaction({"type":"take"})
		if enemy.hp < hp:
			break
	assert_eq(spare.garden_water, 0, "actual swing empties bucket")
	assert_true(enemy.hp < hp, "tool inflicted damage")
	var old = other.wounds.duplicate()
	live.sync()
	assert_true(other.wounds.bruise > old.bruise, "bruise reaches season")
	assert_eq(other.wounds.cut, old.cut, "bucket cannot cut")
	H.stop(s)


func test_npc_reaction_and_disarm_use_physical_inventory() -> void:
	var s = H.start(tree, 4242)
	s.mode.set_watch(false)
	var p = s.mode.player
	var g = s.gear
	var enemy = s.cast.filter(func(d): return d != p and g.scabbard_of(d) == null and g.hand_of(d) == null).front()
	var blade = g.make("sword")
	var broom = g.make("broom")
	g.receive(enemy, g.make("scabbard"))
	g.receive(enemy, blade)
	g.receive(enemy, broom)
	var live = Live.new(s.combat, "duel", 14)
	var f = live.add(enemy, "enemy")
	var attacker = live.add(p, "ally")
	var b = live.battle
	f.atb = 100
	var a = {"att":attacker,"def":f,"kind":"kungfu","disarm":false}
	a.options = b.reactions(f, a)
	b.prepare_defence(a)
	assert_eq(f.atb, 70.0, "NPC pays the same drop and draw costs")
	assert_true(g.ground_at(enemy.tile).has(broom), "broom stays behind")
	assert_true(R.has_sword(f), "actual sword drawn")
	b.disarm(f, "disarmed")
	assert_true(g.ground_at(enemy.tile).has(blade), "disarm put the same sword on the ground")
	assert_false(R.has_sword(f), "no sword available")
	assert_true(b.ai_choice(f).type in ["kungfu", "tech", "trick"], "AI cannot recover a phantom blade")
	g.receive(enemy, g.make("hatchet"))
	assert_eq(b.ai_choice(f).type, "tool", "NPC chooses the held hatchet")
	b.mode = "spar"
	assert_eq(b.ai_choice(f).type, "clear", "no hatchet attacks in friendly sparring")
	H.stop(s)


func test_draw_preserves_one_handed_item_and_debug_fights_are_isolated() -> void:
	var s = H.start(tree, 4242)
	s.mode.set_watch(false)
	var p = s.mode.player
	var g = s.gear
	var tool = g.make("bucket")
	g.receive(p, g.make("scabbard"))
	g.receive(p, g.make("sword"))
	g.receive(p, tool)
	var live = Live.new(s.combat, "duel", 15)
	var f = live.add(p, "ally")
	var b = live.battle
	var preview = R.make_disciple({"who":p, "weapon":"sword"}, b.T)
	b.disarm(preview, "test")
	assert_eq(g.hand_of(p), tool, "preview cannot drop real gear")
	f.atb = 100
	b.do_turn(f, {"type":"draw"})
	assert_eq(f.atb, 75.0, "draw without dropping")
	assert_eq(g.offhand_of(p), tool, "bucket moves to free hand")
	assert_true(R.has_sword(f), "sword equipped")
	assert_false(b.legal_strike(f, "kungfu"), "cannot punch with sword and bucket")
	g.on_death(p)
	assert_eq(g.offhand_of(p), null, "death releases both grips")
	assert_true(g.ground_at(p.tile).has(tool), "second hand item survives death")
	H.stop(s)


func test_real_battle_menu_draw_during_incoming_strike() -> void:
	var s = H.start(tree, 4242)
	s.mode.set_watch(false)
	var p = s.mode.player
	var g = s.gear
	var screen = s.battle_sim
	var enemy = s.cast.filter(func(d): return d != p and g.hand_of(d) == null).front()
	g.receive(p, g.make("scabbard"))
	g.receive(p, g.make("sword"))
	g.receive(p, g.make("broom"))
	await screen.open_real_fight("duel", [p], [enemy], {})
	var b = screen.battle
	var f = b.side("ally")[0]
	f.atb = 85.0
	screen._update_plates()
	assert_eq(f.weapon, "broom", "view starts with actual tool")
	b.declare(b.side("enemy")[0], {"type":"kungfu", "target":f, "part":f.parts[2]})
	screen._on_need(b.step())
	var buttons = screen._decide.find_children("*", "Button", true, false)
	var draw = buttons.filter(func(button): return "draw sword" in button.text.to_lower())
	assert_eq(draw.size(), 1, "one draw reaction in battle UI")
	if not draw.is_empty():
		draw[0].pressed.emit()
		screen._update_plates()
		assert_eq(f.atb, 55.0, "UI paid for draw and drop")
		assert_true(g.holds_sword(p), "real player now armed")
		assert_eq(screen.need.need, "react", "still choosing defence")
		assert_true(b.pending.options.any(func(o): return o.type == "block" and o.ok), "block available after draw")
	H.stop(s)
