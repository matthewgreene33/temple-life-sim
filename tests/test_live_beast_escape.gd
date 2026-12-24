extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SeasonBeasts := preload("res://scripts/season_beasts.gd")
const CustomMonsters := preload("res://scripts/custom_monsters.gd")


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


func test_an_apes_lower_body_is_laid_on_the_floor_not_under_it() -> void:
	var sim := H.start(tree, 423701)
	sim.toggle_diorama()
	var view = sim.diorama_view
	sim.combat._get_encounter().queue_custom(CustomMonsters.by_id("red_sash_ape"))
	sim.combat.summon_beast()
	view._sync_beast()
	var spr = view.beast_view["sprite"]
	var pivot: float = spr.sheet["info"]["pivot"][1]
	assert_true(spr.foot.visible, "the rows below the feet are drawn")
	assert_eq(spr.sprite.region_rect.size.y, pivot, "the upright picture ends at the feet")
	assert_eq(spr.foot.region_rect.size.y, float(spr.sheet["info"]["cell"][1]) - pivot, "the rest is on the floor")
	H.stop(sim)


func test_f6_random_pick_can_be_an_ape() -> void:
	var sim := H.start(tree, 423701)
	var bases := {}
	for i in 30:
		var b = sim.battle_sim._make_beast_node({"builder": -1, "seed": 1000 + i})
		bases[b.base_id] = true
		assert_ne(b.art_dir, "", "new art for a " + b.base_id)
		b.free()
	assert_has(bases, "ape", "apes turn up")
	H.stop(sim)


func test_beasts_are_drawn_to_the_temples_scale() -> void:
	# A Huge beast: taller than a disciple (about 1.3 units), not a house and a half.
	for g in CustomMonsters.list_bundled():
		var sh := CustomMonsters.sheet(str(g.art))
		var row := -1
		for i in sh.info.rows.size():
			if sh.info.rows[i].anim == "idle" and sh.info.rows[i].facing == "left":
				row = i
		var cell: Array = sh.info.cell
		var art: Image = sh.texture.get_image().get_region(Rect2i(0, row * int(cell[1]), int(cell[0]), int(cell[1])))
		var tall: float = (float(sh.info.pivot[1]) - art.get_used_rect().position.y) / 32.0
		assert_between(tall * CustomMonsters.draw_scale(str(g.base), 1.35), 1.6, 4.0, str(g.id))


func test_people_stand_on_cushions_not_in_them() -> void:
	var sim := H.start(tree, 423701)
	sim.toggle_diorama()
	var view = sim.diorama_view
	var d = sim.cast[0]
	for t in sim.map.objects:
		if sim.map.objects[t] == "cushion":
			d.tile = t
			d.position = sim.map.tile_center(t)
			break
	view._sync_people(0.0)
	view._sync_people(0.0)
	assert_between(view.people[int(d.id)].sprite.position.y, 0.11, 0.13, "on top of the cushion")
	H.stop(sim)
