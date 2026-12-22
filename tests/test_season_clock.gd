extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")
var s
var screen
var p
var others


func before_each() -> void:
	s = H.start(tree, 4252)
	screen = s.battle_sim
	p = s.mode.player
	others = s.cast.filter(func(d): return d != p and not d.gone and not d.is_down())


func after_each() -> void:
	H.stop(s)


func test_viewed_clock_world_effects_and_other_fights() -> void:
	s.combat.start_fight("spar", others[1], others[2], {})
	var background = s.combat.fights[0]
	s.combat.start_fight("spar", p, others[0], {})
	var viewed = s.combat.fights[1]
	var b = screen.battle
	b.T.atbFillBase = 0.01
	var before = s.steps
	var start = s.total_minutes
	var f = b.side("ally")[0]
	var initial = p.hunger
	assert_true(s.env.ignite(p.tile, "test", true))
	b.step(99)
	assert_eq(s.steps, before, "no partial minutes")
	b.step(1)
	assert_eq(s.steps, before + 1, "exactly one world step")
	assert_eq(s.total_minutes, start + 1.0)
	assert_true(p.hunger > initial, "participant needs advance")
	assert_true(p.wounds.burn > 0, "temple fire reaches the fighter")
	assert_true(is_equal_approx(f.hp / f.max_hp, p.health()), "damage reaches ATB")
	assert_eq(viewed.atb.battle.tick, 0, "no duplicate background resolution")
	assert_eq(background.rounds, 1, "independent spar advanced")
	b.step(200)
	assert_eq(s.steps, before + 3, "batch crosses two more minutes")
	s.speed_index = 2
	s._min_carry = 4.5
	s._process(1.0)
	assert_eq(s.steps, before + 3, "frame clock cannot race the fight")
	var health = p.health()
	screen.close()
	assert_true(is_equal_approx(health, p.health()), "closing never reapplies fire damage")
	assert_eq(s.steps, before + 3, "closing does not charge another minute")


func test_turn_and_reaction_hold_both_clocks() -> void:
	s.combat.start_fight("spar", p, others[0], {})
	var b = screen.battle
	var f = b.side("ally")[0]
	var enemy = b.side("enemy")[0]
	var before = s.steps
	f.atb = f.cap
	assert_eq(b.step(500).need, "turn")
	assert_eq(b.step(500).need, "turn")
	assert_eq(b.tick, 0)
	b.choose_turn({"type":"wait"})
	f.atb = 20
	b.T.kungfuDamage = 1.0   # keep this spar running after the hit
	b.rng.seed = 17
	b.declare(enemy, {"type":"kungfu","target":f,"part":f.parts[2]})
	assert_eq(b.step(500).need, "react")
	assert_eq(b.tick, 0)
	assert_eq(s.steps, before)
	b.choose_reaction({"type":"take"})
	assert_true(b.result.is_empty(), "spar continues after the practice strike")
	b.T.atbFillBase = 0.01
	b.step(100)
	assert_eq(s.steps, before + 1, "time resumes after reaction")
	screen.close()


func test_hunt_advances_once_and_arrivals_require_presence() -> void:
	s.combat.summon_beast()
	var beast = s.combat.beast
	p.tile = beast.tile
	var friend = others[0]
	friend._abort()
	friend.tile = beast.tile
	friend.activity = "fight_beast"
	friend.activity_left = 2.0
	friend.think_timer = 5.0
	var start = s.steps
	var age = beast.minutes_here
	screen.open_real_beast_fight(beast, [p])
	var b = screen.battle
	b.T.atbFillBase = 0.01
	b.step(100)
	assert_eq(s.steps, start + 1)
	assert_eq(beast.minutes_here, age + 1.0)
	assert_eq(s.combat.beast_battle, null, "no second hunt")
	assert_true(b.side("ally").any(func(f): return f.who == friend), "arriving disciple joins at minute boundary")
	assert_not_null(friend.fight)
	b.step(100)
	assert_eq(b.side("ally").filter(func(f): return f.who == friend).size(), 1)
	screen.close()
	assert_eq(p.fight, null)
	assert_eq(friend.fight, null)


func test_practice_clock_is_isolated() -> void:
	screen.open()
	screen._preset("duel")
	screen.start_fight()
	var before = s.steps
	screen.battle.T.atbFillBase = 0.01
	screen.battle.step(300)
	assert_eq(screen.battle.minute, 3)
	assert_eq(s.steps, before)
	screen.close()


func test_two_npc_only_fights_share_one_world_clock() -> void:
	var start = s.steps
	s.combat.start_fight("spar", others[0], others[1], {})
	s.combat.start_fight("spar", others[2], others[3], {})
	var bouts = s.combat.fights.duplicate()
	for bout in bouts:
		bout.atb.battle.T.atbFillBase = 0.01
	others[0].take_hit("burn", 0.1)
	var injured = others[0].health()
	H.advance(s, 3)
	assert_eq(s.steps - start, 3, "concurrent fights do not multiply world time")
	assert_false(screen.is_open(), "NPC battles never open the player's action menu")
	for bout in bouts:
		assert_eq(bout.rounds, 3)
		assert_eq(bout.atb.battle.tick, 300)
		assert_eq(bout.atb.battle.pending, null)
	var fighter = bouts[0].atb.fighter_of(others[0])
	assert_true(is_equal_approx(fighter.hp / fighter.max_hp, others[0].health()), "NPC battle reflects map injury and healing")
	assert_between(others[0].health(), injured, injured + 0.002, "burn heals slightly and is not charged twice")
