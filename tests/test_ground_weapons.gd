extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")
const Live = preload("res://scripts/battle/live_battle.gd")
const Ground = preload("res://scripts/battle/ground_weapons.gd")
var s
var g
var p
var rival
var witness
var live
var b
var f
var e
var blade
var tile: Vector2i


func before_each() -> void:
	s = H.start(tree, 4242)
	s.mode.set_watch(false)
	g = s.gear
	p = s.mode.player
	var candidates = s.cast.filter(func(d): return d != p and g.hand_of(d) == null and g.scabbard_of(d) == null)
	rival = candidates[0]
	witness = candidates[1]
	for i in range(1, s.map.H - 1):
		for x in range(1, s.map.W - 3):
			var t = Vector2i(x, i)
			if s.map.walkable(t) and s.map.walkable(t + Vector2i.LEFT) and s.map.walkable(t + Vector2i.RIGHT) and s.map.walkable(t + 2 * Vector2i.RIGHT) and not s.map.walkable(t + 3 * Vector2i.RIGHT):
				tile = t
				break
		if tile != Vector2i.ZERO:
			break
	for d in [p, rival, witness]:
		d.asleep = false
		d._abort()
	p.tile = tile + Vector2i.LEFT
	rival.tile = tile
	witness.tile = tile + Vector2i.RIGHT
	live = Live.new(s.combat, "duel", 128)
	b = live.battle
	f = live.add(p, "ally")
	e = live.add(rival, "enemy")
	f.control = "player"
	e.control = "player"
	f.atb = 100
	e.atb = 100
	blade = g.make("sword")
	g.receive(rival, blade)
	b.disarm(e, "disarmed")


func after_each() -> void:
	H.stop(s)


func action(kind: String) -> Dictionary:
	return b.actions(f).filter(func(o): return o.type == kind and o.uid == blade.uid).front()


func test_steal_from_reach_after_pass() -> void:
	g.receive(p, g.make("scabbard"))
	b.do_turn(f, action("grab"))
	assert_eq(b.step().need, "react", "rival gets a reaction")
	assert_true(g.ground_at(tile).has(blade), "claim is not a reservation")
	b.choose_reaction({"type":"pass"})
	assert_eq(g.hand_of(p), blade, "other fighter wields the exact sword")
	assert_false(g.sword_sheathed(p), "ready rather than sheathed")
	assert_false(g.ground.has(tile), "no ghost pile")
	assert_eq(f.atb, 0.0)
	assert_eq(e.atb, 100.0)


func test_kick_stops_at_wall_and_can_be_collected() -> void:
	e.atb = 0
	b.do_turn(f, action("kick"))
	var dest = tile + Vector2i.RIGHT * 2
	assert_eq(f.atb, 65.0)
	assert_true(g.ground_at(dest).has(blade), "two real tiles away")
	assert_eq(g.kick_landing(dest, Vector2i.RIGHT), dest, "wall stops movement")
	assert_false(g.grab_weapon(p, dest, blade.uid), "no remote recovery")
	assert_true(g.grab_weapon(witness, dest, blade.uid))
	assert_eq(g.hand_of(witness), blade)
	assert_false(b.fighters.any(func(x): return x.who == witness))


func test_bystander_wins_race_and_identical_sword_stays_put() -> void:
	b.do_turn(f, action("grab"))
	var duplicate = g.make("sword")
	g._to_ground(tile, duplicate)
	witness.asleep = true
	Ground.bystanders(b)
	assert_eq(g.hand_of(witness), null, "sleeping person ignores it")
	witness.asleep = false
	Ground.bystanders(b)
	assert_eq(g.hand_of(witness), blade, "actual nonparticipant got the sword")
	b.choose_reaction({"type":"deny"})
	assert_eq(e.atb, 100.0, "no fee for a reaction to a missing blade")
	assert_eq(g.hand_of(p), null)
	assert_eq(g.ground_at(tile), [duplicate])
	assert_eq(b.fighters.size(), 2)


func test_contest_can_deny_or_redirect() -> void:
	for choice in ["deny", "kick", "grab"]:
		var won := false
		for seed_value in range(1, 30):
			f.atb = 100
			e.atb = 100
			b.rng.seed = seed_value
			b.do_turn(f, action("grab"))
			b.choose_reaction({"type":choice})
			assert_eq(e.atb, 100 - {"deny":30,"kick":35,"grab":100}[choice])
			if g.hand_of(p) == null:
				won = true
				break
			g.combat_drop(p, "hand")
			tile = p.tile
		assert_true(won, "defender can win " + choice)
		if choice == "deny":
			assert_true(g.ground_at(tile).has(blade))
		elif choice == "kick":
			assert_false(g.ground_at(tile).has(blade))
			for t in g.ground.keys():
				if g.ground_at(t).has(blade):
					g.ground.erase(t)
					g._to_ground(tile, blade)
					break
		else:
			assert_eq(g.hand_of(rival), blade)


func test_world_minute_boundary_and_bystander() -> void:
	f.control = "ai"
	e.control = "ai"
	f.atb = 0
	e.atb = 0
	b.T.atbFillBase = 0.01
	live.step_minute()
	assert_eq(b.tick, 100)
	assert_eq(g.hand_of(witness), blade, "automatic on the minute")
	assert_eq(b.fighters.size(), 2)
	for i in range(2, 5):
		live.step_minute()
		assert_eq(b.tick, i * 100, "no batch overshoot")


func test_screen_contest_is_a_reaction_without_an_attack() -> void:
	var screen = s.battle_sim
	await screen.open_real_fight("duel", [p], [rival], {})
	var battle = screen.battle
	var actor = battle.side("enemy")[0]
	var defender = battle.side("ally")[0]
	actor.atb = 100
	defender.atb = 100
	var claim = battle.ai_choice(actor)
	assert_eq(claim.type, "grab", "AI wants its lost sword")
	battle.do_turn(actor, claim)
	var step = battle.step(1)
	assert_eq(step.need, "react")
	screen._on_need(step)
	var buttons = screen._decide.find_children("*", "Button", true, false)
	var deny = buttons.filter(func(button): return "Block their reach" in button.text)
	assert_eq(deny.size(), 1)
	if not deny.is_empty():
		deny.front().pressed.emit()
		assert_eq(defender.atb, 70.0)
		assert_eq(battle.pending, null)
		assert_eq(actor.hp, actor.max_hp)
		assert_eq(defender.hp, defender.max_hp)
		assert_true(g.hand_of(rival) == blade or g.ground_at(tile).has(blade))


func test_player_can_take_kicked_sword_without_joining_npc_fight() -> void:
	# Give the blade back, then disarm its holder in a real NPC-only duel.
	assert_true(g.grab_weapon(rival, tile, blade.uid))
	witness.tile = tile + Vector2i.LEFT
	p.tile = tile + Vector2i.RIGHT
	p.sync_pos()
	g.receive(witness, g.make("sword"))
	s.combat.start_fight("duel", rival, witness, {"id": "pickup", "a": rival.id, "b": witness.id, "kind": "duel"})
	var duel = s.combat.fights.back().atb
	var fight = duel.battle
	var kicker = duel.fighter_of(witness)
	var owner = duel.fighter_of(rival)
	kicker.atb = 100
	owner.atb = 0
	fight.disarm(owner, "Disarmed")
	var kick = fight.ai_choice(kicker)
	assert_eq(kick.type, "kick", "armed opponent decides to deny recovery")
	assert_eq(kick.get("uid"), blade.uid)
	fight.do_turn(kicker, kick)
	var dest = tile + 2 * Vector2i.RIGHT
	assert_true(g.ground_at(dest).has(blade), "sword landed one tile beyond the player")
	s.mode._open_context_menu(s.map.tile_center(dest), Vector2(80, 80))
	var clicked := false
	for menu in [s.mode._menu] + s.mode._menu.get_children():
		if menu is PopupMenu:
			for i in menu.item_count:
				if menu.get_item_text(i) == "Pick it up":
					menu.id_pressed.emit(menu.get_item_id(i))
					clicked = true
	s.mode._menu.hide()
	assert_true(clicked, "ground menu exposes pickup during NPC fight")
	for i in 60:
		s.mode._process(1.0 / 60.0)
		if s.mode._pending.is_empty():
			break
	assert_eq(p.tile, dest, "walked to the weapon")
	assert_eq(g.hand_of(p), blade, "player took that exact sword")
	assert_false(g.ground_at(dest).has(blade))
	assert_eq(p.fight, null, "player did not join")
	assert_eq(fight.fighters.size(), 2)
	rival.tile = dest
	owner.atb = 100
	assert_false(fight.actions(owner).any(func(o): return o.get("uid") == blade.uid), "no recovery even at the landing tile")
	assert_true(fight.result.is_empty(), "fight still live")
