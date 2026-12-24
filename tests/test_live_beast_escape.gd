extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SeasonBeasts := preload("res://scripts/season_beasts.gd")


func _serpent(sim):
	sim.combat._get_encounter().queue_custom(SeasonBeasts.first_beast(int(sim.season_seed)))
	sim.combat.summon_beast()
	return sim.combat.beast


func _place(sim, b, t: Vector2i) -> void:
	b.tile = t
	b.position = sim.map.tile_center(t)
	b.path.clear()


func test_stun_wears_off_with_nobody_in_reach() -> void:
	var sim := H.start(tree, 423701)
	var b = _serpent(sim)
	_place(sim, b, sim.map.walkable_near(sim.map.GATE_INSIDE + Vector2i(0, -5)))
	for d in sim.cast:
		d.tile = sim.map.BOARD_FRONT + Vector2i(0, -20)
	b.state = "fleeing"
	b.stunned = 1
	var from: Vector2i = b.tile
	b.tick_minute()
	assert_eq(b.tile, from, "a stun costs a minute")
	b.tick_minute()
	assert_ne(b.tile, from, "and then wears off")
	H.stop(sim)


func test_fleeing_beast_leaves_though_rubble_blocks_the_gate() -> void:
	var sim := H.start(tree, 423701)
	var b = _serpent(sim)
	_place(sim, b, sim.map.walkable_near(sim.map.GATE_INSIDE + Vector2i(0, -5)))
	b.state = "fleeing"
	var gate: Vector2i = sim.map.GATE_INSIDE
	sim.map.kind[sim.map.idx(gate)] = sim.map.SOLID
	sim.map.astar.set_point_solid(gate, true)
	for i in 40:
		if b.state == "gone":
			break
		b.tick_minute()
	assert_eq(b.state, "gone", "it gets out by the nearest way")
	H.stop(sim)


func test_beast_that_broke_away_cannot_be_re_engaged_at_once() -> void:
	var sim := H.start(tree, 423701)
	var b = _serpent(sim)
	_place(sim, b, sim.map.walkable_near(sim.map.GATE_INSIDE + Vector2i(0, -20)))
	var d = sim.cast[0]
	d.tile = b.tile
	d.activity = "fight_beast"
	b.break_away()
	var from: Vector2i = b.tile
	sim.combat._beast_round()
	assert_eq(sim.combat.beast_battle, null, "no new fight from two inches away")
	assert_gte(absi(b.tile.x - from.x) + absi(b.tile.y - from.y), 2, "it runs")
	for i in b.BREAKAWAY_MINUTES:
		b.tick_minute()
		if b.state == "gone":
			break
	assert_eq(b.broke_away, 0, "the head start ends")
	H.stop(sim)


func test_generated_cats_and_apes_wear_new_art() -> void:
	for base in ["serpent", "cat", "ape"]:
		var g := SeasonBeasts.dressed(12345, base)
		assert_false(g.is_empty(), "ready-made art for " + base)
		assert_ne(str(g.get("art", "")), "", base + " has pictures")
		assert_false(g.has("name"), "takes its own name")


func test_serpent_lies_on_the_ground_in_the_diorama() -> void:
	var sim := H.start(tree, 423701)
	sim.toggle_diorama()      # headless runs start on the flat map
	var view = sim.diorama_view
	var b = _serpent(sim)
	b.facing4 = "up"
	view._sync_beast()
	var spr = view.beast_view["sprite"]
	assert_between(spr.sprite.rotation.x, -PI / 2.0 - 0.01, -PI / 2.0 + 0.01, "flat on the ground")
	assert_between(spr.sprite.scale.y, 1.0, 2.01, "stretched along it")
	H.stop(sim)
