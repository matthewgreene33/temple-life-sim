extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")
const Live = preload("res://scripts/battle/live_battle.gd")
var s
var beast
var player
var veteran


func before_each() -> void:
	s = H.start(tree, 4242)
	s.combat.summon_beast()
	beast = s.combat.beast
	player = s.mode.player
	veteran = s.cast.filter(func(d): return d != player and not d.is_down()).front()
	beast.tile = s.map.GATE_INSIDE
	player.tile = beast.tile + Vector2i.RIGHT
	veteran.tile = beast.tile + Vector2i.LEFT
	player.energy = 1.0
	player.skills.stance = 0.5
	if beast.brain != null:
		beast.brain.target_id = veteran.id
		beast.brain.angry_at = -1


func after_each() -> void:
	H.stop(s)


func ongoing():
	var live = Live.new(s.combat, "hunt", 101)
	live.add(beast, "enemy")
	live.add(veteran, "ally")
	live.battle.tick = 100
	live.battle.minute = 1
	return live


func test_reinforcement_costs_and_ambush() -> void:
	var g = s.gear
	var rest = ongoing().add(player, "ally")
	g.receive(player, g.make("scabbard"))
	g.receive(player, g.make("sword"))
	assert_eq(ongoing().add(player, "ally").atb, rest.atb, "sheathed weapon gives no advantage")
	g.draw_sword(player)
	var ready = ongoing().add(player, "ally")
	assert_true(ready.atb > rest.atb, "real drawn sword bonus")
	s.on_step(player, player.tile)
	var live = ongoing()
	var enemy = live.fighter_of(beast)
	var target = live.fighter_of(veteran)
	live.battle.declare(enemy, {"type":"beast","target":target,"part":target.parts[2],"move":{"verb":"strikes","power":0.1}})
	var ambush = live.add(player, "ally")
	assert_true(ambush.entry.surprise, "single step behind a recent attack")
	assert_true(ambush.atb > ready.atb, "surprise grants initiative")
	assert_true(ambush.atb <= ambush.cap)
	live.battle.entrants.erase(player.id)
	live.battle.tick += 101
	live.battle.arrive(ambush, beast)
	assert_false(ambush.entry.surprise, "expired opening")
	live.battle.arrive(ambush, beast)
	assert_eq(ambush.atb, 0.0, "cannot farm initiative by rejoining")
	for i in 3:
		player.record_crossing(s.steps)
	var rushed = ongoing().add(player, "ally")
	assert_true(rushed.atb < ready.atb, "fast approach")
	player.energy = 0.1
	player.take_hit("cut", 0.3)
	var tired = ongoing().add(player, "ally")
	assert_true(tired.atb < rushed.atb, "fatigue and wounds")
	player.limbs.eyes = 0.7
	assert_false(ongoing().add(player, "ally").entry.aware, "eye injury affects awareness")


func test_reinforcement_view_handoff_preserves_existing_atb() -> void:
	var live = ongoing()
	s.combat.beast_battle = live
	var first = live.fighter_of(veteran)
	first.atb = 73
	first.parts[3].crippled = true
	live.fighter_of(beast).atb = 41
	var expected = ongoing().add(player, "ally")
	var screen = s.battle_sim
	screen.open_real_beast_fight(beast, [player, veteran])
	var b = screen.battle
	var arriving = b.side("ally").filter(func(f): return f.who == player).front()
	var existing = b.side("ally").filter(func(f): return f.who == veteran).front()
	assert_eq(arriving.atb, expected.atb, "same entry as background hunt")
	assert_eq(existing.atb, 73.0)
	assert_true(existing.parts[3].crippled)
	assert_eq(b.side("enemy")[0].atb, 41.0)
	assert_eq(s.combat.beast_battle, null)
	screen.close()
