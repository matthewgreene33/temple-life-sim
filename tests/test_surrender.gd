extends "res://tests/lib/test_case.gd"
const H = preload("res://tests/lib/sim_harness.gd")
const Live = preload("res://scripts/battle/live_battle.gd")
var s
var b
var a
var d

func before_each() -> void:
	s = H.start(tree, 4242)
	if s.mode.watch:
		s.mode.set_watch(false)
	var p = s.mode.player
	var n = s.cast.filter(func(x): return x != p and s.gear.scabbard_of(x) == null and s.gear.hand_of(x) == null).front()
	p._abort()
	n._abort()
	p.tile = s.map.DUEL_SPOT_A
	n.tile = s.map.DUEL_SPOT_B
	var live = Live.new(s.combat, "duel", 1)
	a = live.add(p, "ally")
	d = live.add(n, "enemy")
	b = live.battle
	for f in [a,d]:
		f.control = "player"
		f.atb = b.T.attackCost

func after_each() -> void:
	H.stop(s)

func test_surrender_demand() -> void:
	var item = s.gear.make("sword")
	s.gear.receive(d.who, item)
	b.do_turn(d, {"type":"surrender"})
	b.choose_reaction({"type":"demand"})
	assert_true(b.pending.terms)
	b.choose_reaction({"type":"agree"})
	assert_eq(a.gear.hand_of(a.who).uid, item.uid)
	assert_true(d.gear.hand_of(d.who) == null)
	assert_eq(d.out, "yields")

func test_surrender_npc() -> void:
	a.control = "ai"
	d.control = "ai"
	d.hp = 1
	a.who.rel_to(d.who.id).grudge = 0
	d.who.traits.honesty = 1
	b.check_fighter(d)
	assert_true(d.alive())
	b.ai_turn(d)
	assert_eq(d.out, "yields")
	assert_eq(d.atb, 0.0)

func test_surrender_pin() -> void:
	b.do_turn(d, {"type":"surrender"})
	b.choose_reaction({"type":"pin"})
	assert_true(a.who.pinned() and d.who.pinned())
	s.total_minutes += 5
	assert_false(a.who.pinned() or d.who.pinned())

func test_surrender_feint() -> void:
	b.do_turn(a, {"type":"feign"})
	b.choose_reaction({"type":"accept"})
	assert_eq(b.pending.kind, "kungfu")
	assert_true(b.result.is_empty())

func test_surrender_execution() -> void:
	s.gear.receive(d.who, s.gear.make("sword"))
	b.do_turn(a, {"type":"surrender"})
	b.choose_reaction({"type":"execute"})
	assert_eq(b.pending.kind, "sword")
	assert_false(a.who.dead)
	b.pending.area = true # bypass aim roll to isolate a direct neck hit
	b.choose_reaction({"type":"take"})
	assert_true(a.who.dead and a.who.killer == d.who)

func test_surrender_menu() -> void:
	var screen = s.battle_sim
	await screen.open_real_fight("duel", [a.who], [d.who], {})
	b = screen.battle
	d = b.side("enemy")[0]
	d.atb = b.T.attackCost
	b.do_turn(d, {"type":"surrender"})
	screen._on_need(b.step(1))
	var buttons = screen._decide.find_children("*", "Button", true, false)
	var accept = buttons.filter(func(button): return "accept surrender" in button.text.to_lower())
	assert_eq(accept.size(), 1)
	if not accept.is_empty():
		accept[0].pressed.emit()
		assert_eq(d.out, "yields")

func test_surrender_refusal_and_spar() -> void:
	b.do_turn(d, {"type":"surrender"})
	b.choose_reaction({"type":"continue"})
	assert_true(d.alive() and b.result.is_empty())
	d.atb = b.T.attackCost
	assert_false(b.actions(d).any(func(o): return o.type == "surrender"))
	b.mode = "spar"
	a.hp = 1
	b.check_fighter(a)
	assert_eq(a.out, "yields")

func test_surrender_demand_changed_item() -> void:
	s.gear.receive(d.who, s.gear.make("sword"))
	b.do_turn(d, {"type":"surrender"})
	b.choose_reaction({"type":"demand"})
	s.gear._take_off(d.who, "hand")
	s.gear.receive(d.who, s.gear.make("broom"))
	b.choose_reaction({"type":"agree"})
	assert_true(b.result.is_empty() and a.gear.hand_of(a.who) == null)
	assert_eq(d.gear.hand_of(d.who).kind, "broom")
