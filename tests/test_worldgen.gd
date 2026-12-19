## World generation: pantheon, clans, temple layouts and feng shui (scripts/worldgen/).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Pantheon := preload("res://scripts/worldgen/pantheon.gd")
const Clans := preload("res://scripts/worldgen/clans.gd")
const TempleLayout := preload("res://scripts/worldgen/temple_layout.gd")
const WorldGen := preload("res://scripts/worldgen/world_gen.gd")
const CastGenerator := preload("res://scripts/cast_generator.gd")
const Tiles := preload("res://scripts/render/vectoraith_tiles.gd")
const RoofLayer := preload("res://scripts/render/roof_layer.gd")
const FigureClearance := preload("res://scripts/render/figure_clearance.gd")


func test_raised_building_cover_accounts_for_sprite_height_outside_the_room() -> void:
	var foot := Rect2(96, 96, 128, 128)
	var cover := RoofLayer.cover_bounds(foot)
	for position in [Vector2(160, 240), Vector2(160, 80), Vector2(80, 160), Vector2(240, 160)]:
		assert_false(foot.has_point(position), "feet are on an adjacent tile outside the building")
		var figures: Array[Rect2] = [FigureClearance.body(position, 0.78)]
		assert_true(FigureClearance.overlaps(cover, figures), "the sprite overlaps the roof or its eaves")
	var far_figures: Array[Rect2] = [FigureClearance.body(Vector2(160, 320), 0.78)]
	assert_false(FigureClearance.overlaps(cover, far_figures), "a walker past the overhang leaves the roof alone")


func test_walkable_tiles_under_eaves_reveal_character_without_waiting_to_fade() -> void:
	var sim := H.start(tree, 222)
	var map = sim.map
	var player = sim.mode.player
	var count := 0
	for id in sim.roofs._rooms_south_first():
		var room: Rect2i = map.rooms[id]["rect"]
		var cover := RoofLayer.cover_bounds(sim.roofs._room_foot(id))
		for y in range(room.position.y - 1, room.end.y + 1):
			for x in range(room.position.x - 1, room.end.x + 1):
				var t := Vector2i(x, y)
				if room.has_point(t) or not map.walkable(t):
					continue
				var feet: Vector2 = map.tile_center(t)
				if not cover.intersects(FigureClearance.body(feet, map.OBLIQUE_Y)):
					continue
				player.tile = t
				player.position = feet
				sim.roofs.alpha[id] = 0.96
				sim.roofs._process(0.0)
				assert_eq(sim.roofs.alpha[id], 0.0, "the overlapping art clears in this frame")
				count += 1
	assert_true(count > 0, "the generated temple has walkable tiles below raised art")
	assert_false(sim.roofs._rooms_south_first().has("kitchen"), "the kitchen uses the refectory roof")
	H.stop(sim)


func test_notice_board_can_be_clicked_on_its_visible_sign() -> void:
	var sim := H.start(tree, 222)
	var board = null
	for prop in tree.get_nodes_in_group("tall_props"):
		if prop.get_parent() == sim and prop.tile == sim.map.BOARD:
			board = prop
			break
	assert_not_null(board, "the notice board has its own world sprite")
	if board != null:
		var found: bool = false
		var crop: Array = Tiles.prop_rect("notice_board", Vector2(0, -sim.map.TILE), float(sim.map.TILE))
		var bounds: Rect2 = crop[1]
		for y in range(1, int(bounds.size.y), 2):
			var world: Vector2 = board.to_global(bounds.position + Vector2(bounds.size.x * 0.5, y))
			if sim.map.world_to_tile(world) != sim.map.BOARD and board.hit(world):
				assert_eq(sim.tile_at(world), sim.map.BOARD, "clicks above the board tile still resolve to the board")
				found = true
				break
		assert_true(found, "part of the opaque board extends beyond its base tile")
	H.stop(sim)


func test_wall_turns_map_to_all_four_corner_orientations() -> void:
	var sim := H.start(tree, 222)
	var map = sim.map
	var tile := Vector2i(15, 15)
	var offsets := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	map.kind[map.idx(tile)] = map.WALL
	map.room_ids[map.idx(tile)] = "test_wall"
	for i in offsets.size():
		var next := (i + 1) % offsets.size()
		for j in offsets.size():
			var neighbour: Vector2i = tile + offsets[j]
			map.kind[map.idx(neighbour)] = map.WALL if j in [i, next] else map.FLOOR
			map.room_ids[map.idx(neighbour)] = "test_wall"
		var mask: int = map.wall_connections(tile)
		assert_eq(mask, (1 << i) | (1 << next), "the turn uses exactly its two connected neighbours")
		assert_eq(Tiles.WALL_TURNS[mask], i, "each turn selects its own corner rotation")
		var unrelated: Vector2i = tile + offsets[(i + 2) % offsets.size()]
		map.kind[map.idx(unrelated)] = map.WALL
		map.room_ids[map.idx(unrelated)] = "separate_building"
		assert_eq(map.wall_connections(tile), mask, "a neighbouring building doesn't turn the corner into a junction")
	H.stop(sim)


func test_lantern_strings_require_two_real_supports() -> void:
	var count := 0
	for seed_value in [222, 777, 2026]:
		var sim := H.start(tree, seed_value)
		var map = sim.map
		for t in map.objects:
			if map.objects[t] != "prop:lantern_string":
				continue
			count += 1
			var far: Vector2i = t + Vector2i(Tiles.LANTERN_SPAN, 0)
			assert_eq(map.objects.get(far), "prop:lantern_anchor", "a span has an actual far post")
			assert_false(map.walkable(t) or map.walkable(far), "both post feet are solid")
			assert_true(map.has_lantern_span(t), "rendering can draw the supported strand")
			map.objects[far] = "broken"
			assert_false(map.has_lantern_span(t), "losing the far support removes the strand")
			map.objects[far] = "prop:lantern_anchor"
		H.stop(sim)
	assert_true(count > 0, "the generated examples have at least one supported strand")


func test_pantheon_shape() -> void:
	var gods: Array = Pantheon.generate(7)
	assert_eq(gods.size(), 100, "about 100 gods")
	var names := {}
	var hearth := 0
	var ranks := {}
	for g in gods:
		assert_between(g["domains"].size(), 2, 4, "%s has 2-4 domains" % g["name"])
		assert_false(names.has(g["name"]), "unique name %s" % g["name"])
		names[g["name"]] = true
		assert_gte(g["taboos"].size(), 1, "%s has a taboo" % g["name"])
		assert_gte(g["holy_days"].size(), 1, "%s has a holy day" % g["name"])
		assert_gte(g["myths"].size(), 1, "%s has a myth" % g["name"])
		ranks[g["rank"]] = true
		if g.get("hearth_spirit", false):
			hearth += 1
		for r in g["relations"]:
			var other: Dictionary = gods[int(r["god"])]
			var back := false
			for r2 in other["relations"]:
				if int(r2["god"]) == int(g["id"]):
					back = true
			assert_true(back, "relation %s -> %s is mutual" % [g["name"], other["name"]])
	assert_eq(hearth, 1, "exactly one hearth spirit")
	assert_eq(ranks.size(), 4, "all four ranks appear")


func test_pantheon_is_deterministic() -> void:
	var a: Array = Pantheon.generate(99)
	var b: Array = Pantheon.generate(99)
	var c: Array = Pantheon.generate(100)
	assert_eq(str(a), str(b), "same seed, same pantheon")
	assert_ne(str(a), str(c), "different seed, different pantheon")


func test_clans_cover_cast_and_feuds_bite() -> void:
	var clans: Array = Clans.generate(3, Pantheon.generate(3))
	for s in CastGenerator.SURNAMES:
		assert_false(Clans.find_by_surname(clans, s).is_empty(), "clan for surname %s" % s)
	var feuds := 0
	var friends := 0
	for c in clans:
		assert_gte(c["history"].size(), 2, "%s has a history" % c["surname"])
		for key in c["relations"].keys():
			var other: Dictionary = clans[int(key)]
			assert_true(other["relations"].has(str(c["id"])), "clan link %s-%s is mutual" % [c["surname"], other["surname"]])
			var m: Dictionary = Clans.starting_modifier(clans, c["id"], int(key))
			match c["relations"][key]["kind"]:
				"blood_feud":
					feuds += 1
					assert_true(m["grudge"] > 0.0 and m["affection"] < 0.1, "feud gives a grudge")
				"fought_together", "intermarried":
					friends += 1
					assert_true(m["affection"] > 0.1, "allies start warm")
	assert_gte(feuds, 1, "the world has blood feuds")
	assert_gte(friends, 1, "the world has old friendships")


func test_layouts_are_valid_for_many_gods() -> void:
	var gods: Array = Pantheon.generate(11)
	var rng := RandomNumberGenerator.new()
	var buildings := {}
	var with_wall := 0
	var without_wall := 0
	for i in 40:
		rng.seed = 1000 + i
		var god: Dictionary = gods[i * 2]
		var scale: float = [0.8, 1.0, 1.4][i % 3]
		var L: Dictionary = TempleLayout.generate(rng, {"weights": Pantheon.temple_weights(god),
			"wealth": float(i % 10) / 10.0, "size_scale": scale})
		assert_false(L.is_empty(), "layout %d generated" % i)
		if L.is_empty():
			continue
		assert_eq(TempleLayout.validate(L), [], "layout %d reachable" % i)
		for id in ["buddha_hall", "west_dorm", "east_dorm", "refectory", "woodshed", "prior_quarters", "elders_court", "medicine_hall"]:
			assert_has(L["rooms"], id, "layout %d has %s" % [i, id])
		assert_eq(L["elder_beds"].size(), 4, "four elder cells")
		assert_false(L["prior_bed"].is_empty(), "the Prior has a bed")
		assert_eq(L["rooms"]["prior_quarters"]["rect"].intersects(L["rooms"]["elders_court"]["rect"]), false, "separate buildings")
		assert_eq(L["beds"].size(), 16, "16 beds")
		assert_eq(L["beds"][0]["dorm"], "west_dorm", "west beds first")
		assert_eq(L["beds"][8]["dorm"], "east_dorm", "east beds next")
		assert_true(L["w"] <= TempleLayout.GRID_W and L["h"] <= TempleLayout.GRID_H, "fits the grid")
		for id in L["rooms"].keys():
			buildings[id] = true
		var hall_risk: float = L["feng_shui"]["rooms"]["buddha_hall"]
		if L["spirit_wall"].is_empty() and L["bridge_kind"] != "zigzag":
			without_wall += 1
			# A Hall whose door looks straight down an open line to the gate is exposed. (Halls off the
			# gate's line, or behind a terrace wall or pond, are not on the spirits' path.)
			var gate: Vector2i = L["gates"][0]["tiles"][0]
			var door: Vector2i = L["rooms"]["buddha_hall"]["doors"][0]
			var open_line: bool = absi(door.x - gate.x) <= 1
			for y in range(door.y + 1, gate.y):
				var k: int = L["kind"][y * TempleLayout.GRID_W + gate.x]
				if k == TempleLayout.WALL or k == TempleLayout.WATER or k == TempleLayout.ROCK:
					open_line = false
			if open_line:
				assert_true(hall_risk > 0.0, "layout %d: open axis exposes the main hall" % i)
		elif not L["spirit_wall"].is_empty():
			with_wall += 1
			assert_eq(hall_risk, 0.0, "layout %d: spirit wall protects the main hall" % i)
	assert_gte(buildings.size(), 12, "domains produce varied buildings (%s)" % str(buildings.keys()))
	assert_gte(with_wall, 1, "some temples have spirit walls")
	assert_gte(without_wall, 1, "some temples are badly protected")


func test_medicine_hall_and_garden_access_survive_fallback() -> void:
	var map := H.TempleMap.new({}, true)
	var hall: Dictionary = map.rooms.get("medicine_hall", {})
	assert_false(hall.is_empty(), "the fallback temple has a Medicine Hall")
	if not hall.is_empty():
		for tile in hall["doors"] + TempleLayout.medicine_access_tiles(hall["medicine"]):
			assert_true(map.walkable(tile), "fallback hall access tile %s is walkable" % tile)
			assert_false(map.find_path(map.BOARD_FRONT, tile).is_empty(), "fallback hall access tile %s is reachable" % tile)
	map.free()


func test_domains_drive_buildings() -> void:
	var god := {"domains": ["Smithing", "Swords"], "form": "human"}
	var w: Dictionary = Pantheon.temple_weights(god)
	assert_has(w["build"], "forge_court", "smith god wants a forge")
	assert_has(w["focus"], "sword", "sword god leans to a sword focus")
	var rng := RandomNumberGenerator.new()
	var forges := 0
	for i in 10:
		rng.seed = i
		var L: Dictionary = TempleLayout.generate(rng, {"weights": w, "wealth": 0.6})
		if L["rooms"].has("forge_court") or L["rooms"].has("armoury"):
			forges += 1
	assert_gte(forges, 8, "smith-and-sword temples nearly always get a forge or armoury")


func test_seasons_run_on_generated_temples() -> void:
	for s in [11, 222, 3333, 44444]:
		var sim := H.start(tree, s)
		assert_false(sim.temple.is_empty(), "seed %d generated a temple" % s)
		assert_false(sim.map.layout.is_empty(), "seed %d uses the generated layout" % s)
		var stuck := {}
		H.advance(sim, 1440, func(x):
			for d in x.cast:
				if not x.map.walkable(d.tile):
					stuck[d.short_name()] = true)
		assert_eq(sim.day(), 2, "seed %d: a full day passed" % s)
		assert_true(stuck.is_empty(), "seed %d: nobody stood inside a wall: %s" % [s, str(stuck.keys())])
		var joined := "\n".join(H.plain_feed(sim))
		assert_true("This temple belongs to" in joined, "seed %d: the god is announced" % s)
		H.stop(sim)


## validate() checks the bare layout. This checks the finished temple, after trees, props, kitchen
## jars, Guardian Array stones and the Medicine Hall have gone in: every door, bed, seat and key
## spot can still be walked to from the notice board, and every Array stone can be seen from above.
func test_finished_temples_are_walkable() -> void:
	for i in 12:
		var s: int = 2000 + i * 13
		var sim := H.start(tree, s)
		var m = sim.map
		var cut: Array = []
		for t in m._key_tiles():
			if m.walkable(t) and t != m.BOARD_FRONT and m.find_path(m.BOARD_FRONT, t).is_empty():
				cut.append("%s %s" % [m.room_at(t), str(t)])
		assert_eq(cut, [], "seed %d: everything can be walked to" % s)
		var nodes: Array = sim.structures.array.nodes
		assert_eq(nodes.size(), 4, "seed %d: four Array stones" % s)
		for nd in nodes:
			var t: Vector2i = nd["tile"]
			assert_true(m.open_to_sky(t), "seed %d: %s can be seen from above" % [s, nd["name"]])
			for o in nodes:
				if o != nd:
					assert_gte(absi(o["tile"].x - t.x) + absi(o["tile"].y - t.y), 4, "seed %d: stones spaced apart" % s)
		H.stop(sim)


func test_elders_and_prior_have_their_own_quarters() -> void:
	for s in [11, 222, 3333, 44444]:
		var sim := H.start(tree, s)
		var map = sim.map
		var prior_home: String = ""
		for d in sim.cast:
			if d.role == "prior":
				prior_home = d.dorm
				assert_eq(d.dorm, "prior_quarters", "seed %d: the Prior sleeps in their own building" % s)
				assert_eq(map.room_at(d.bed_tile), "prior_quarters", "seed %d: the Prior's bed is inside it" % s)
			elif d.role == "elder":
				assert_eq(d.dorm, "elders_court", "seed %d: %s sleeps in the Elders' Court" % [s, d.short_name()])
				assert_eq(map.room_at(d.bed_tile), "elders_court", "seed %d: elder bed inside the court" % s)
			else:
				assert_true(d.dorm == "west_dorm" or d.dorm == "east_dorm", "seed %d: disciples sleep in the dormitories" % s)
		H.stop(sim)


func test_structures_vary_between_temples() -> void:
	var rng := RandomNumberGenerator.new()
	var outlines := {}
	var terraced := 0
	var notched := 0
	var pathed := 0
	for i in 30:
		rng.seed = 500 + i
		var L: Dictionary = TempleLayout.generate(rng, {"wealth": float(i % 10) / 10.0})
		assert_false(L.is_empty(), "layout %d generated" % i)
		if L.is_empty():
			continue
		var rocks := 0
		for y in int(L["h"]):
			for x in int(L["w"]):
				if L["kind"][y * TempleLayout.GRID_W + x] == TempleLayout.ROCK:
					rocks += 1
		if rocks > 0:
			notched += 1
		if not L["terraces"].is_empty():
			terraced += 1
		if L["paths"].size() > 20:
			pathed += 1
		outlines["%dx%d/%d" % [L["w"], L["h"], rocks]] = true
	assert_gte(notched, 5, "some temples have cut corners (%d)" % notched)
	assert_gte(terraced, 5, "some temples are terraced (%d)" % terraced)
	assert_gte(pathed, 25, "most temples have worn paths (%d)" % pathed)
	assert_gte(outlines.size(), 12, "outlines differ a lot (%d distinct)" % outlines.size())


## Every tile the flat map draws has a floor type the diorama can texture too, and temples differ.
func test_every_floor_tile_has_a_diorama_tile_and_temples_differ() -> void:
	var gods: Array = Pantheon.generate(11)
	var rng := RandomNumberGenerator.new()
	var looks := {}
	var used := {}
	for i in 8:
		rng.seed = 2000 + i
		var L: Dictionary = TempleLayout.generate(rng, {"weights": Pantheon.temple_weights(gods[i]), "wealth": float(i) / 8.0})
		if L.is_empty():
			continue
		var map := H.TempleMap.new(L)
		var again := H.TempleMap.new(L)
		assert_eq(map.floors, again.floors, "temple %d's floors come from its layout" % i)
		again.free()
		map.theme = ["stone", "grass", "dirt", "sand"][i % 4]
		for y in map.temple_h:
			for x in map.temple_w:
				var t := Vector2i(x, y)
				var f: String = map.floor_at(t)
				if map.kind[map.idx(t)] == map.ROCK:
					assert_eq(f, "", "the mountain has no floor")
					continue
				assert_has(Tiles.FLOOR_TYPES, f, "tile %s of temple %d" % [t, i])
				used[f] = true
		looks[[map.courtyard_floor, map.path_floor, map.floors.get("buddha_hall"), map.floors.get("west_dorm")]] = true
		map.free()
	assert_gte(looks.size(), 4, "temples are laid with different floors")
	assert_gte(used.size(), 8, "many floor types turn up")
	var images := Tiles.floor_tile_images()
	for type in Tiles.FLOOR_TYPES.keys():
		for v in (Tiles.FLOOR_TYPES[type]["tiles"] as Array).size():
			var img: Image = images.get([type, v])
			assert_not_null(img, "%s tile %d has pixels for the diorama" % [type, v])
			if img != null:
				assert_eq(img.get_size(), Vector2i(32, 32), "%s tile %d is one tile" % [type, v])
