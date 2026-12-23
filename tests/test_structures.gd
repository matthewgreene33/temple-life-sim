## The breakable temple, the Hall of Works and the Guardian Array (scripts/structures.gd).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SEED := 4242


func _first_part(st, kind: String) -> Vector2i:
	for t in st.parts.keys():
		if st.parts[t]["kind"] == kind:
			return t
	return Vector2i(-1, -1)


func test_temple_is_built_of_materials() -> void:
	var sim := H.start(tree, SEED)
	var st = sim.structures
	assert_not_null(st, "sim.structures exists")
	var kinds := {}
	for t in st.parts.keys():
		kinds[st.parts[t]["kind"]] = true
	for k in ["wall", "screen", "furniture", "node"]:   # outer wall and gate vary with generated outlines
		assert_has(kinds, k, "has %s parts" % k)
	assert_eq(st.array.nodes.size(), 4, "four Array nodes")
	assert_gte(st.flammability(_first_part(st, "screen")), 2.0, "paper screens burn easily")
	assert_gte(st.roofs.size(), sim.map.rooms.size() - 1, "every room has a roof")
	H.stop(sim)


func test_wall_breaks_open_and_repairs_closed() -> void:
	var sim := H.start(tree, SEED)
	var st = sim.structures
	var t := _first_part(st, "wall")
	assert_false(sim.map.walkable(t), "wall starts solid")
	var broke: bool = st.damage_tile(t, 9999.0, "blow")
	assert_true(broke, "damage_tile reports the break")
	assert_true(st.is_broken(t), "is_broken")
	assert_true(sim.map.walkable(t), "a broken wall is a hole you can walk through")
	assert_false(sim.map.astar.is_point_solid(t), "pathfinding sees the hole")
	assert_true(st.repair_tile(t, 1.0), "repair_tile succeeds")
	assert_false(st.is_broken(t), "rebuilt")
	assert_false(sim.map.walkable(t), "solid again")
	assert_true(sim.map.astar.is_point_solid(t), "pathfinding sees the wall again")
	H.stop(sim)


func test_builders_fix_damage_on_their_own() -> void:
	var sim := H.start(tree, SEED)
	var st = sim.structures
	H.advance(sim, 60)   # day 1 bookkeeping names the Hall of Works
	assert_gte(st.builders.size(), 1, "the Hall of Works has volunteers")
	assert_not_null(st.master_of_works(), "a Master of Works")
	var t := _first_part(st, "screen")
	st.damage_tile(t, 9999.0, "blow")
	assert_true(st.is_broken(t), "screen torn")
	var timber_before: float = st.stock["paper"]
	H.advance(sim, 1440)
	assert_gte(st.hp_frac(t), 0.4, "someone patched the screen within a day")
	assert_true(st.stock["paper"] < timber_before + 2.5, "patching used paper from the stockpile")
	H.stop(sim)


func test_player_can_repair() -> void:
	var sim := H.start(tree, SEED)
	var st = sim.structures
	var t := _first_part(st, "furniture")
	st.damage_tile(t, 9999.0, "blow")
	assert_true(st.is_broken(t), "smashed")
	st.player_repair(t)
	assert_eq(st.hp_frac(t), 1.0, "the player's repair makes it whole")
	H.stop(sim)


func test_neglected_array_ends_season_in_ruin() -> void:
	var sim := H.start(tree, SEED)
	var st = sim.structures
	for nd in st.array.nodes:
		nd["charge"] = 0.25
	var minutes := 0
	while not st.ruined and minutes < 3 * 1440:
		# Nobody tends it: every mind refuses the job (re-applied, since a new day clears blocks).
		for d in sim.cast:
			d.blocked["works:job"] = 1.0e12
		H.advance(sim, 30)
		minutes += 30
	assert_true(st.ruined, "the seal broke within three days")
	var joined := "\n".join(PackedStringArray(H.plain_feed(sim)))
	assert_true("RUIN" in joined, "the feed records the Ruin")
	assert_true("Chronicle blames" in joined, "and who was to blame")
	H.stop(sim)


func test_kept_array_holds() -> void:
	var sim := H.start(tree, SEED)
	var st = sim.structures
	H.advance(sim, 4 * 1440)
	assert_false(st.ruined, "a tended Array holds for four days")
	assert_gte(st.array.strength(), 0.2, "and stays reasonably strong")
	H.stop(sim)


func test_wall_crack_and_repair_notify_diorama_without_opening_wall() -> void:
	var sim := H.start(tree,SEED)
	var st = sim.structures
	var t := _first_part(st,"wall")
	var changes := []
	st.structure_changed.connect(func(tile, broken, cause):
		if tile == t:
			changes.append([broken,cause]))
	var part: Dictionary = st.parts[t]
	var amount: float = float(part.max) * 0.6 / st.MATERIALS[part.mat].get("blow",1.0)
	assert_false(st.damage_tile(t,amount,"blow"),"crack but don't break")
	assert_true(part.cracked)
	assert_false(sim.map.walkable(t),"cracked wall is still solid")
	assert_eq(changes,[[false,"blow"]],"renderer notified at crack threshold")
	assert_true(st.repair_tile(t,0.2))
	assert_false(part.cracked)
	assert_eq(changes,[[false,"blow"],[false,"repair"]],"renderer notified when repaired")
	H.stop(sim)
