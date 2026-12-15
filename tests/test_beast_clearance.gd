extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")
const Beast = preload("res://scripts/beast.gd")
const Data = preload("res://scripts/beast_data.gd")


func test_beast_body_clearance_covers_every_base() -> void:
	for id in Data.BASES:
		var size: Vector2 = Data.BODY_CLEARANCE.get(id, Vector2.ZERO)
		assert_true(size.x > 0 and size.y > 0, id + " has a travel width and height")


func test_beast_widens_door_and_waits_for_roof() -> void:
	var sim := H.start(tree, 81)
	if sim == null:
		fail("sim did not start")
		return
	var st = sim.structures
	var doors: Array = sim.map.rooms["buddha_hall"]["doors"]
	var door: Vector2i = doors[0]
	var side := door - Vector2i(doors[1])
	var wall := door + side
	var other := door - 2 * side
	var b = Beast.new()
	b.map = sim.map
	b.sim = sim
	b.tile = door + Vector2i.DOWN
	b.scale_f = 1.35
	b.base_id = "serpent"
	assert_true(b.clear_step(door), "a travelling serpent fits")
	b.base_id = "cat"
	assert_true(b.clear_step(door), "two tiles use the open side")
	assert_eq(st.roof_frac("buddha_hall"), 1.0)
	assert_false(st.parts[wall].cracked)
	b.base_id = "mantis"
	b.speed = 3
	b.state = "fleeing"
	b.exit_tile = door
	b.path = [door]
	b.tick_minute()
	assert_eq(b.tile, door + Vector2i.DOWN, "no clipping through on a fast step")
	assert_eq(b.path, [door])
	assert_true(st.roof_frac("buddha_hall") < 1.0)
	for i in 20:
		if b.tile == door:
			break
		b.tick_minute()
	assert_eq(b.tile, door)
	assert_true(st.roofs["buddha_hall"].broken)
	for t in [wall, other]:
		assert_true(st.parts[t].broken, "both sides widened")
		assert_true(sim.map.walkable(t))
		assert_false(sim.map.astar.is_point_solid(t))
	assert_false(st.parts[wall + side].broken, "spare wall outside the body")
	assert_true(st.repair_tile(wall, 1.0))
	assert_false(sim.map.walkable(wall))
	assert_true(sim.map.astar.is_point_solid(wall))
	b.free()
	H.stop(sim)


func test_beast_size_and_furniture_clearance() -> void:
	var sim := H.start(tree, 81)
	if sim == null:
		fail("sim did not start")
		return
	var st = sim.structures
	var b = Beast.new()
	b.map = sim.map
	b.sim = sim
	var door: Vector2i = sim.map.rooms["buddha_hall"].doors[0]
	b.tile = door + Vector2i.DOWN
	b.base_id = "cat"
	b.scale_f = Data.SIZES.huge.scale
	assert_true(b.clear_step(door))
	b.scale_f = Data.SIZES.giant.scale
	assert_false(b.clear_step(door), "the same body needs more space at Giant")
	assert_true(st.roof_frac("buddha_hall") < 1.0)

	# Cross a north-south line of obstacles while moving east. A low,
	# three-tile body must break solid furniture beside its route.
	var checked := false
	for t in st.parts:
		var part: Dictionary = st.parts[t]
		if part.kind != "furniture" or part.orig_kind != sim.map.SOLID:
			continue
		var at: Vector2i = t + Vector2i.DOWN
		if not sim.map.is_indoor_floor(at) or not sim.map.walkable(at + Vector2i.LEFT):
			continue
		var room: String = sim.map.room_at(at)
		if not st.roofs.has(room) or room == "buddha_hall":
			continue
		var hp: float = part.hp
		b.tile = at + Vector2i.LEFT
		b.base_id = "centipede"
		b.scale_f = Data.SIZES.giant.scale
		assert_false(b.clear_step(at))
		assert_true(part.hp < hp)
		assert_eq(st.roof_frac(room), 1.0, "no roof damage for the low body")
		for i in 30:
			if b.clear_step(at):
				break
		assert_true(part.broken)
		assert_true(b.clear_step(at), "broken furniture no longer blocks the body")
		checked = true
		break
	assert_true(checked, "the seeded temple has a furnished room")
	b.free()
	H.stop(sim)


func test_beast_hunts_through_a_narrow_entrance() -> void:
	var sim := H.start(tree, 81)
	if sim == null:
		fail("sim did not start")
		return
	var door: Vector2i = sim.map.rooms["buddha_hall"].doors[1]
	var target = sim.cast[0]
	target.tile = door + Vector2i.UP * 3
	target.asleep = false
	var b = Beast.new()
	b.sim = sim
	b.map = sim.map
	b.base_id = "mantis"
	b.tile = door + Vector2i.DOWN
	b.escort_rival = target.id
	b.speed = 3
	b.tick_minute()
	assert_eq(b.tile, door + Vector2i.DOWN)
	assert_true(sim.structures.roof_frac("buddha_hall") < 1.0)
	for i in 15:
		b.tick_minute()
		if b.tile.y < door.y:
			break
	assert_true(b.tile.y < door.y, "replanning the hunt still lets it enter")
	assert_true(sim.structures.roofs["buddha_hall"].broken)
	b.free()
	H.stop(sim)
