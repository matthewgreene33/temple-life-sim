## World generation: pantheon, clans, temple layouts and feng shui (scripts/worldgen/).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Pantheon := preload("res://scripts/worldgen/pantheon.gd")
const Clans := preload("res://scripts/worldgen/clans.gd")
const TempleLayout := preload("res://scripts/worldgen/temple_layout.gd")
const WorldGen := preload("res://scripts/worldgen/world_gen.gd")
const CastGenerator := preload("res://scripts/cast_generator.gd")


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
		var L: Dictionary = TempleLayout.generate(rng, {"weights": Pantheon.temple_weights(god), "wealth": float(i % 10) / 10.0})
		assert_false(L.is_empty(), "layout %d generated" % i)
		if L.is_empty():
			continue
		assert_eq(TempleLayout.validate(L), [], "layout %d reachable" % i)
		for id in ["buddha_hall", "west_dorm", "east_dorm", "refectory", "woodshed", "prior_quarters", "elders_court"]:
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
