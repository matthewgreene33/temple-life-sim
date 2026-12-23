extends RefCounted
## Scatters the tileset's courtyard props (banners, guardian statues, lantern posts, benches,
## hedges, big trees, barrels and crates, a cart and signpost at the gate) around a generated
## temple. What goes where follows the layout (door of the Hall, the gate, the woodshed and
## refectory) and the temple's theme and wealth. Nothing ever cuts off a bed, door or key spot.

const Tiles = preload("res://scripts/render/vectoraith_tiles.gd")


static func place(map, rng: RandomNumberGenerator, theme: String, wealth: float) -> int:
	var placed := 0
	var natural: bool = theme == "grass"
	var key: Array = map._key_tiles()
	var blocked := {}
	for t in key:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				blocked[t + Vector2i(dx, dy)] = true
	for t in map.spare_plot_tiles():
		blocked[t] = true
	var base: Dictionary = map._reach(map.BOARD_FRONT)
	var need: Array = key.filter(func(t): return base.has(t))
	var try := func(t: Vector2i, prop: String) -> bool:
		if blocked.has(t) or not map.in_bounds(t) or map.paths.has(t) or map.objects.has(t) or not map.walkable(t) or map.room_ids[map.idx(t)] != "courtyard":
			return false
		return map.place_prop(t, prop, need)
	# The Hall's front: a banner either side, guardian statues beside the steps.
	if map.rooms.has("buddha_hall") and not map.rooms["buddha_hall"]["doors"].is_empty():
		var d: Vector2i = map.rooms["buddha_hall"]["doors"][0]
		for off in [Vector2i(-4, 2), Vector2i(4, 2), Vector2i(-4, 3), Vector2i(4, 3)]:
			if try.call(d + off, "banner"):
				placed += 1
				break
		for off in [Vector2i(-2, 2), Vector2i(2, 2), Vector2i(-2, 3), Vector2i(2, 3)]:
			if try.call(d + off, "guardian"):
				placed += 1
	# Lantern posts along the worn paths.
	var path_tiles: Array = map.paths.keys()
	path_tiles.sort()
	Seeded.shuffle(path_tiles, rng)
	var posts := 0
	for pt in path_tiles:
		if posts >= 6:
			break
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if try.call(pt + off, "lantern_post"):
				posts += 1
				break
	placed += posts
	# Benches, hedges and big trees: more of them in a natural temple.
	var courtyard: Array = map.courtyard_tiles.duplicate()
	Seeded.shuffle(courtyard, rng)
	var want := {"bench": 4 if natural else 2, "hedge": 6 if natural else 1, "big_tree": 3 if natural else 0, "bush": 5 if natural else 2, "stele": 1}
	for prop in want.keys():
		var n := 0
		for t in courtyard:
			if n >= int(want[prop]):
				break
			if try.call(t, prop):
				n += 1
		placed += n
	# Stores near the woodshed and refectory: barrels, jars, crates, hay.
	var stores := ["barrel", "jar", "crates", "hay", "barrel"]
	for room in ["woodshed", "refectory"]:
		if not map.rooms.has(room):
			continue
		var rect: Rect2i = map.rooms[room]["rect"]
		var around := Rect2i(rect.position - Vector2i(2, 2), rect.size + Vector2i(4, 4))
		var n := 0
		for t in courtyard:
			if n >= 3:
				break
			if around.has_point(t) and not rect.has_point(t) and try.call(t, stores[rng.randi_range(0, stores.size() - 1)]):
				n += 1
		placed += n
	# Low stone fences along the north and south edges of each pond.
	for rect in map.ponds:
		for yy in [rect.position.y - 1, rect.end.y]:
			for xx in range(rect.position.x, rect.end.x):
				if (xx + yy) % 2 == 0 and try.call(Vector2i(xx, yy), "fence"):
					placed += 1
	# Landmarks: a pagoda for temples that can afford one, a small shrine with urns near the Hall.
	if wealth > 0.35:
		for t in courtyard:
			var side_ok: bool = not blocked.has(t + Vector2i(-1, 0)) and not blocked.has(t + Vector2i(1, 0))
			if side_ok and try.call(t, "pagoda"):
				try.call(t + Vector2i(-1, 0), "none")
				try.call(t + Vector2i(1, 0), "none")
				placed += 1
				break
	for t in courtyard:
		if try.call(t, "shrine"):
			placed += 1
			break
	for t in courtyard:
		if try.call(t, "urns"):
			placed += 1
			break
	# A cart and a signpost near the Mountain Gate.
	var g: Vector2i = map.GATE_INSIDE
	for off in [Vector2i(-5, -2), Vector2i(5, -2), Vector2i(-6, -3), Vector2i(6, -3)]:
		if try.call(g + off, "cart"):
			placed += 1
			break
	for off in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-3, -2), Vector2i(3, -2)]:
		if try.call(g + off, "signpost"):
			placed += 1
			break
	# Place the last wide props together so neither a collision failure nor a later prop splits the span.
	var strings := 0
	for t in courtyard:
		if strings >= (2 if natural else 1):
			break
		var far: Vector2i = t + Vector2i(Tiles.LANTERN_SPAN, 0)
		if blocked.has(t) or blocked.has(far) or map.paths.has(t) or map.paths.has(far):
			continue
		if _lantern_clearance(map, t) and map.place_lantern_span(t, need):
			strings += 1
			placed += 2
	return placed + _tea_corners(map, try)


## A few tea tables out in the open, each with a bench and a water jar beside it. People gossip
## here, and a fight here has something to kick. Placed last and without dice, so nothing else moves.
static func _tea_corners(map, try: Callable) -> int:
	var placed := 0
	var corners: Array = []
	for t in map.courtyard_tiles.duplicate():
		if corners.size() >= 4:
			break
		var clear := not corners.any(func(c): return Vector2(c).distance_to(Vector2(t)) < 10.0)
		for y in range(-2, 3):
			for x in range(-2, 3):
				var n: Vector2i = t + Vector2i(x, y)
				clear = clear and map.walkable(n) and map.room_at(n) == "courtyard" and not map.objects.has(n)
			if not clear:
				break
		if not clear or not try.call(t, "tea_table"):
			continue
		corners.append(t)
		placed += 1
		for row in [[Vector2i(0, 2), "bench"], [Vector2i(2, -1), "jar"]]:
			if try.call(t + row[0], row[1]):
				placed += 1
	return placed


static func _lantern_clearance(map, left: Vector2i) -> bool:
	for dx in range(Tiles.LANTERN_SPAN + 1):
		for dy in [-1, 0]:
			var t := left + Vector2i(dx, dy)
			if not map.walkable(t) or map.room_at(t) != "courtyard" or map.objects.has(t) or map.bridge_tiles.has(t):
				return false
	return true
