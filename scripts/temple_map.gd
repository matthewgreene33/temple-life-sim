extends Node2D
## The temple grounds as a tile grid: rooms, furniture, dust, footprints and paths.
## Placeholder art: everything is drawn with coloured rectangles in _draw().

## Oblique view: the camera squashes the vertical axis by this much (a ~38 degree tilt), and
## anything that should stand upright (people, trees, buildings' fronts) scales back by 1/OBLIQUE_Y.
const TempleLayout = preload("res://scripts/worldgen/temple_layout.gd")
const FloorStyles = preload("res://scripts/worldgen/floor_styles.gd")
const OBLIQUE_Y := 0.78
const TILE := 32
const WALL_HEIGHT := 2.3  # world units from floor to roof support
## The grid is a fixed canvas; the temple occupies temple_w x temple_h of it (from the
## generated layout), and the rest is the mountain around the walls.
const W := 72
const H := 72

const GROUND := 0   # outdoor courtyard
const FLOOR := 1    # indoor floor (gathers dust)
const WALL := 2
const SOLID := 3    # furniture you can't walk through
const WATER := 4    # ponds (cross by bridge)
const ROCK := 5     # the mountain outside the walls

const DUST_PER_MINUTE := 0.0007   # about one full layer per game day
const PRINT_DUST := 0.2           # dust needed before footprints show

# Spots that the AI walks to. Set by the layout (these defaults are the hand-made map's).
var BOARD := Vector2i(21, 14)
var BOARD_FRONT := Vector2i(21, 15)
var BURNER := Vector2i(21, 12)
var WELL := Vector2i(29, 16)
var WELL_SIDE := Vector2i(29, 17)
var PRIOR_SPOT := Vector2i(21, 4)
var INCENSE_SPOT := Vector2i(20, 3)
var COOK_SPOT := Vector2i(11, 26)
var REFECTORY_ENTRY := Vector2i(12, 22)
var HIDE_SPOT := Vector2i(39, 27)
var NAP_SPOT := Vector2i(37, 26)
var GATE_INSIDE := Vector2i(21, 28)
var DUEL_SPOT_A := Vector2i(21, 21)
var DUEL_SPOT_B := Vector2i(22, 21)

## The hand-made map from the first slice, used if no generated layout is given.
const ROOM_DEFS := [
	{"id": "buddha_hall", "name": "Hall of the Great Buddha", "rect": Rect2i(15, 1, 14, 9),
		"doors": [Vector2i(21, 9), Vector2i(22, 9)], "floor": Color(0.46, 0.31, 0.22)},
	{"id": "west_dorm", "name": "West Dormitory", "rect": Rect2i(1, 1, 11, 10),
		"doors": [Vector2i(11, 5)], "floor": Color(0.43, 0.36, 0.27)},
	{"id": "east_dorm", "name": "East Dormitory", "rect": Rect2i(32, 1, 11, 10),
		"doors": [Vector2i(32, 5)], "floor": Color(0.43, 0.36, 0.27)},
	{"id": "refectory", "name": "Refectory", "rect": Rect2i(1, 17, 13, 12),
		"doors": [Vector2i(13, 21), Vector2i(13, 22)], "floor": Color(0.40, 0.33, 0.25)},
	{"id": "woodshed", "name": "Woodshed", "rect": Rect2i(35, 21, 8, 8),
		"doors": [Vector2i(35, 24)], "floor": Color(0.36, 0.30, 0.22)},
	{"id": "elders_court", "name": "Elders' Court", "rect": Rect2i(1, 11, 10, 5),
		"doors": [Vector2i(5, 15)], "floor": Color(0.45, 0.34, 0.26)},
	{"id": "prior_quarters", "name": "Prior's Quarters", "rect": Rect2i(34, 11, 9, 5),
		"doors": [Vector2i(34, 13)], "floor": Color(0.47, 0.33, 0.24)},
]

var COURTYARD_A := Color(0.56, 0.54, 0.47)
var COURTYARD_B := Color(0.53, 0.51, 0.44)
var WALL_COLOR := Color(0.24, 0.15, 0.12)
var ROCK_COLOR := Color(0.27, 0.28, 0.27)
var ACCENT_COLOR := Color(0.66, 0.16, 0.14)
const DUST_COLOR := Color(0.70, 0.62, 0.46)
const WATER_COLOR := Color(0.22, 0.40, 0.50)

var kind := PackedInt32Array()
var dust := PackedFloat32Array()
var room_ids: Array = []
var objects := {}        # Vector2i -> String
var prints := {}         # Vector2i -> Array of {who, sandal, size, t}
var rooms := {}          # id -> room def
var seats: Array = []    # refectory seats (Vector2i)
var seat_across := {}    # seat -> the seat facing it across the table
var head_seats: Array = []
var cushions: Array = [] # prayer cushions (Vector2i)
var beds: Array = []     # {tile, dorm}: the dormitory beds (outer and inner disciples)
var elder_beds: Array = []   # {tile, dorm}: the Elders' Court cells
var prior_bed := {}          # {tile, dorm}: the Prior's own bed
var paths := {}              # Vector2i -> true: worn stone paths (drawn, walkable ground)
var steps: Array = []        # stairs through terrace retaining walls
var terraces: Array = []
var training_spots: Array = []
var training_stations: Array = []   # {kind, spots, objects, face, tiles}: dummies, posts, weights (training_stations.gd)
var courtyard_tiles: Array = []
var theme := "stone"          # courtyard ground: stone, grass, dirt or sand (set by the god's character)
var floors := {}             # room id -> floor type (VectoraithTiles.FLOOR_TYPES), from FloorStyles
var area_floors := {}        # outdoor area id -> floor type, for areas laid differently from the courtyard
var courtyard_floor := "flagstone"   # the courtyard's paving when the theme is "stone"
var path_floor := "stone_brick"      # worn paths across the courtyard
var building_styles := {}   # room id -> {wall, tint, roof_tint, gold}: generated per building by main.gd
var ponds: Array = []
var bridges: Array = []        # Rect2i spans of stone bridges across ponds
var bridge_tiles := {}         # Rect2i of ponds made by apply_theme
var astar := AStarGrid2D.new()
var focus_id := "buddha"   # what sits on the altar: set by the simulation
var focus_design := {}     # this temple's own version of it (worldgen/focus_design.gd)

## From the generated layout (empty on the hand-made map).
var layout := {}
var temple_w := 44
var temple_h := 30
var gates: Array = [{"name": "Mountain Gate", "tiles": [Vector2i(21, 29), Vector2i(22, 29)], "dir": Vector2i(0, -1), "main": true}]
var areas: Array = []
var labels: Array = []
var spirit_wall: Array = []
var array_nodes: Array = []
var feng_shui := {"score": 1.0, "rooms": {}, "paths": [], "notes": []}
var traits := {}          # this temple's character (temple_traits.gd): terrain, character, specials...
var danger: Array = []    # {id, kind, name, rect}: places where people can slip and fall


func _init(generated_layout: Dictionary = {}, require_medicine_hall := false) -> void:
	if generated_layout.is_empty():
		_build()
		if require_medicine_hall:
			_build_fallback_medicine_hall()
	else:
		_build_from(generated_layout)
	_finish()


func idx(t: Vector2i) -> int:
	return t.y * W + t.x


func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < W and t.y < H


func walkable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var k := kind[idx(t)]
	return k == GROUND or k == FLOOR


func room_at(t: Vector2i) -> String:
	if not in_bounds(t):
		return ""
	return room_ids[idx(t)]


## Can someone at `a` see what happens at `b`? Walls block sight: they must share a room (the
## courtyard counts as one), or stand on either side of a doorway. Range limits are the caller's.
func in_view(a: Vector2i, b: Vector2i) -> bool:
	if room_at(a) == room_at(b):
		return true
	return absi(a.x - b.x) + absi(a.y - b.y) <= 1


## Roofs are drawn raised on their walls (roof_layer.gd FACADE_H, 46 px), so from above they hide
## this many rows of ground behind (north of) each building.
const ROOF_HIDES_ROWS := 2


## Seen from above: open courtyard ground, not inside a building, not hidden behind a raised
## roof and not under a gate.
func open_to_sky(t: Vector2i) -> bool:
	if room_at(t) != "courtyard":
		return false
	var rects: Array = rooms.keys().map(func(id): return rooms[id]["rect"])
	var plot: Rect2i = layout.get("spare_plot", Rect2i())
	if plot.size.x > 0:
		rects.append(plot)   # the Medicine Hall's roof goes up there later
	for r in rects:
		if t.x >= r.position.x - 1 and t.x <= r.end.x and t.y >= r.position.y - ROOF_HIDES_ROWS and t.y < r.position.y:
			return false
	for g in gates:
		for gt in g["tiles"]:
			if absi(gt.x - t.x) <= 1 and absi(gt.y - t.y) <= 1:
				return false
	return true


## The placement checker for something solid set down on the finished temple (a Guardian Array
## stone, a statue...). It asks the basic questions and returns "" if the tile passes, else why not:
##   is it free, open courtyard ground that can be seen from above?
##   is it off the worn paths, off the plot kept for the Medicine Hall, and clear of every entrance?
##   is it at least `spacing` tiles from each of `others`?
##   does every tile in `need` that can be reached now stay reachable once it stands there?
func placement_problem(t: Vector2i, need: Array, others: Array = [], spacing: int = 0) -> String:
	if not walkable(t) or objects.has(t):
		return "taken"
	if not open_to_sky(t):
		return "hidden from above"
	if paths.has(t):
		return "on a path"
	if t in spare_plot_tiles():
		return "kept for a later building"
	for id in rooms.keys():
		for d in rooms[id]["doors"]:
			if absi(d.x - t.x) + absi(d.y - t.y) <= 2:
				return "blocks an entrance"
	for o in others:
		if absi(o.x - t.x) + absi(o.y - t.y) < spacing:
			return "too close to another"
	var k: int = kind[idx(t)]
	kind[idx(t)] = SOLID
	var ok := _all_reachable(need)
	kind[idx(t)] = k
	return "" if ok else "cuts something off"


## The tile nearest `want` (within `radius`, nearest first) that passes placement_problem, or (-1, -1).
func find_placement(want: Vector2i, need: Array, others: Array = [], spacing: int = 0, radius: int = 8) -> Vector2i:
	for r in radius + 1:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) + absi(dy) != r:
					continue
				var t := want + Vector2i(dx, dy)
				if in_bounds(t) and placement_problem(t, need, others, spacing) == "":
					return t
	return Vector2i(-1, -1)


## The tiles that must stay reachable from the notice board when something solid is added.
func reachable_key_tiles() -> Array:
	var base: Dictionary = _reach(BOARD_FRONT)
	return _key_tiles().filter(func(t): return base.has(t))


## The walkable tile nearest `t` (itself if it is walkable), else BOARD_FRONT.
func walkable_near(t: Vector2i) -> Vector2i:
	if walkable(t):
		return t
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) + absi(dy) == r and walkable(t + Vector2i(dx, dy)):
					return t + Vector2i(dx, dy)
	return BOARD_FRONT


## A free floor tile inside the first of `room_ids` this temple has: the n-th nearest the room's
## middle, so fixed chores and hiding places land in the right building on generated temples.
## The hand-made map keeps `old`, its own tile. No such room: the walkable tile nearest `old`.
func spot_in(room_ids: Array, old: Vector2i, n: int = 0) -> Vector2i:
	if layout.is_empty():
		return old
	for id in room_ids:
		if not rooms.has(id):
			continue
		var r: Rect2i = rooms[id]["rect"]
		var c := r.get_center()
		var free: Array = []
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var t := Vector2i(x, y)
				if walkable(t) and room_at(t) == id and not objects.has(t) and not (t in rooms[id]["doors"]):
					free.append(t)
		if free.is_empty():
			continue
		free.sort_custom(func(a, b):
			var da: int = (a - c).length_squared()
			var db: int = (b - c).length_squared()
			return da < db or (da == db and idx(a) < idx(b)))
		return free[n % free.size()]
	return walkable_near(old)


func room_name(id: String) -> String:
	if rooms.has(id):
		return rooms[id]["name"]
	if id == "courtyard":
		return "Main Courtyard"
	return id


func is_indoor_floor(t: Vector2i) -> bool:
	return in_bounds(t) and kind[idx(t)] == FLOOR and room_ids[idx(t)] != "courtyard"


func tile_center(t: Vector2i) -> Vector2:
	return Vector2(t.x * TILE + TILE * 0.5, t.y * TILE + TILE * 0.5)


func world_to_tile(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / TILE)), int(floor(p.y / TILE)))


## The centre of the temple grounds in world pixels (for the camera).
func temple_center() -> Vector2:
	return Vector2(temple_w * TILE * 0.5, temple_h * TILE * 0.5)


## How exposed a room is to spirits travelling in straight lines (0 = safe, ~0.6 = wide open).
## Events and mood can read this (systems-map.md §30e).
func spirit_risk(room_id: String) -> float:
	return float(feng_shui.get("rooms", {}).get(room_id, 0.0))


## Which generated extra building or outdoor area a tile is in ("" if none).
func area_at(t: Vector2i) -> String:
	for a in areas:
		if (a["rect"] as Rect2i).has_point(t):
			return a["id"]
	return ""


## The floor type laid on a tile (a key of VectoraithTiles.FLOOR_TYPES), or "" for the mountain.
## The flat map and the diorama both draw from this, so the two always agree.
func floor_at(t: Vector2i) -> String:
	if not in_bounds(t):
		return ""
	var i := idx(t)
	var k := kind[i]
	if k == ROCK:
		return ""
	if k == WATER or bridge_tiles.has(t):
		return "water"
	var rid: String = room_ids[i]
	if rooms.has(rid) and rid != "courtyard":
		return floors.get(rid, "brick")
	if rid != "courtyard":
		return "dirt" if theme == "dirt" else "grass"   # outside the walls, as the scenery draws it
	if paths.has(t):
		return path_floor
	var a := area_at(t)
	if area_floors.has(a):
		return area_floors[a]
	return courtyard_floor if theme == "stone" else theme


## How a floor tile is tinted: a room's stone or wood takes a little of the room's floor colour,
## so halls laid with the same floor still differ; the courtyard and outdoor ground stay as drawn.
func floor_tint(t: Vector2i) -> Color:
	var rid: String = room_ids[idx(t)]
	if rid == "courtyard" or not rooms.has(rid):
		return Color.WHITE
	var col = rooms[rid].get("floor", null)
	if not (col is Color):
		return Color.WHITE
	return Color.WHITE.lerp((col as Color).lightened(0.35), 0.45)


## Which of a floor type's tiles a tile shows, so a floor doesn't repeat one tile exactly.
static func floor_variant(t: Vector2i) -> int:
	return posmod(t.x * 3 + t.y * 5 + (t.x / 3) * 7, 4)


# ---------------------------------------------------------------- building

func _build_from(L: Dictionary) -> void:
	layout = L
	kind = L["kind"].duplicate()
	room_ids = L["room_ids"].duplicate()
	var n := W * H
	dust.resize(n)
	for i in n:
		dust[i] = 0.0
	objects = L["objects"].duplicate()
	rooms = L["rooms"].duplicate(true)
	seats = L["seats"].duplicate()
	seat_across = L["seat_across"].duplicate()
	head_seats = L["head_seats"].duplicate()
	cushions = L["cushions"].duplicate()
	beds = L["beds"].duplicate(true)
	elder_beds = L.get("elder_beds", []).duplicate(true)
	prior_bed = L.get("prior_bed", {}).duplicate(true)
	paths = L.get("paths", {}).duplicate()
	steps = L.get("steps", []).duplicate()
	terraces = L.get("terraces", []).duplicate(true)
	training_spots = L["training_spots"].duplicate()
	temple_w = L["w"]
	temple_h = L["h"]
	gates = L["gates"].duplicate(true)
	areas = L["areas"].duplicate(true)
	labels = L["labels"].duplicate(true)
	spirit_wall = L["spirit_wall"].duplicate()
	array_nodes = L["array_nodes"].duplicate()
	feng_shui = L["feng_shui"]
	traits = L.get("traits", {})
	danger = L.get("danger", [])
	for k in L["spots"].keys():
		set(k, L["spots"][k])
	var pal: Dictionary = L["palette"]
	WALL_COLOR = pal["wall"]
	ACCENT_COLOR = pal["accent"]
	ROCK_COLOR = pal["rock"]
	COURTYARD_A = pal["ground"]
	COURTYARD_B = pal["ground"].darkened(0.05)


## Ponds the layout generator made (blocks of WATER tiles) get the pack's pond art too.
func _register_layout_ponds() -> void:
	var seen := {}
	for y in temple_h:
		for x in temple_w:
			var t := Vector2i(x, y)
			if kind[idx(t)] != WATER or seen.has(t) or _in_pond(t):
				continue
			var lo := t
			var hi := t
			var stack: Array = [t]
			var count := 0
			seen[t] = true
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				count += 1
				lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
				hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
				for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + dv
					if in_bounds(n) and kind[idx(n)] == WATER and not seen.has(n):
						seen[n] = true
						stack.append(n)
			var rect := Rect2i(lo, hi - lo + Vector2i(1, 1))
			if rect.size.x >= 3 and rect.size.y >= 2 and float(count) >= 0.8 * float(rect.size.x * rect.size.y):
				ponds.append(rect)


func _in_pond(t: Vector2i) -> bool:
	for pr in ponds:
		if pr.has_point(t):
			return true
	return false


func _draw_pond_rim(t: Vector2i, r: Rect2) -> void:
	var rim := Color(0.80, 0.78, 0.70)
	for dv in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var n: Vector2i = t + dv
		if in_bounds(n) and kind[idx(n)] != WATER:
			if dv.y != 0:
				draw_rect(Rect2(r.position + Vector2(0, 0 if dv.y < 0 else TILE - 4), Vector2(TILE, 4)), rim)
			else:
				draw_rect(Rect2(r.position + Vector2(0 if dv.x < 0 else TILE - 4, 0), Vector2(4, TILE)), rim)


## Reshapes the courtyard to suit the god: grass, ponds and trees for a natural deity, raked sand
## for a contemplative one, bare earth for a craft one, flagstones for a martial or lawful one.
## Ponds and trees never cut a key spot off from the rest of the temple.
func apply_theme(theme_name: String, rng: RandomNumberGenerator, pond_count: int, tree_count: int) -> void:
	theme = theme_name
	_register_layout_ponds()
	var key: Array = _key_tiles()
	var base: Dictionary = _reach(BOARD_FRONT)
	var need: Array = key.filter(func(t): return base.has(t))
	var blocked := {}
	for t in key:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				blocked[t + Vector2i(dx, dy)] = true
	for t in spare_plot_tiles():
		blocked[t] = true
	var tries := 0
	while ponds.size() < pond_count and tries < 60:
		tries += 1
		if courtyard_tiles.is_empty():
			break
		var o: Vector2i = courtyard_tiles[rng.randi_range(0, courtyard_tiles.size() - 1)]
		var sz: Vector2i = [Vector2i(3, 3), Vector2i(5, 4), Vector2i(5, 5), Vector2i(5, 4)][rng.randi_range(0, 3)]   # the pack's pond sprite sizes
		var rect := Rect2i(o, sz)
		if _pond_fits(rect, blocked):
			var saved: Array = []
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var t := Vector2i(x, y)
					saved.append([t, kind[idx(t)]])
					kind[idx(t)] = WATER
					astar.set_point_solid(t, true)
			if _all_reachable(need):
				ponds.append(rect)
			else:
				for sv in saved:
					kind[idx(sv[0])] = sv[1]
					astar.set_point_solid(sv[0], false)
	tries = 0
	var planted := 0
	while planted < tree_count and tries < 200:
		tries += 1
		if courtyard_tiles.is_empty():
			break
		var t: Vector2i = courtyard_tiles[rng.randi_range(0, courtyard_tiles.size() - 1)]
		if blocked.has(t) or paths.has(t) or objects.has(t) or not walkable(t) or room_ids[idx(t)] != "courtyard":
			continue
		var ok := true
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if objects.get(t + dv, "") == "tree":
				ok = false
		if not ok:
			continue
		objects[t] = "tree"
		kind[idx(t)] = SOLID
		astar.set_point_solid(t, true)
		if _all_reachable(need):
			planted += 1
		else:
			objects.erase(t)
			kind[idx(t)] = GROUND
			astar.set_point_solid(t, false)
	_add_bridges(rng)
	_rebuild_courtyard_list()


## A stone arch bridge across each pond that is wide enough, so ponds are crossed, not walked round.
func _add_bridges(_rng: RandomNumberGenerator) -> void:
	for rect in ponds:
		if rect.size.x < 3 or rect.size.y < 2:
			continue
		var row: int = rect.position.y + rect.size.y / 2
		var span := Rect2i(rect.position.x, row, rect.size.x, 1)
		# Both ends must meet walkable ground for the bridge to connect anything.
		if not walkable(Vector2i(rect.position.x - 1, row)) or not walkable(Vector2i(rect.end.x, row)):
			continue
		for x in range(span.position.x, span.end.x):
			var t := Vector2i(x, row)
			bridge_tiles[t] = true
			kind[idx(t)] = GROUND
			astar.set_point_solid(t, false)
		bridges.append(span)


## Sets a decorative prop on a courtyard tile (impassable) if nothing important gets cut off.
func place_prop(t: Vector2i, prop: String, need: Array) -> bool:
	objects[t] = "prop:" + prop
	kind[idx(t)] = SOLID
	astar.set_point_solid(t, true)
	if _all_reachable(need):
		return true
	objects.erase(t)
	kind[idx(t)] = GROUND
	astar.set_point_solid(t, false)
	return false


func has_lantern_span(left: Vector2i) -> bool:
	var right := left + Vector2i(VectoraithTiles.LANTERN_SPAN, 0)
	return objects.get(left) == "prop:lantern_string" and objects.get(right) in ["prop:lantern_anchor", "prop:none"]


func place_lantern_span(left: Vector2i, need: Array) -> bool:
	var right := left + Vector2i(VectoraithTiles.LANTERN_SPAN, 0)
	var previous := {}
	for t in [left, right]:
		if need.has(t) or not walkable(t) or objects.has(t):
			return false
		previous[t] = kind[idx(t)]
	objects[left] = "prop:lantern_string"
	objects[right] = "prop:lantern_anchor"
	for t in previous:
		kind[idx(t)] = SOLID
		astar.set_point_solid(t, true)
	if _all_reachable(need):
		return true
	for t in previous:
		objects.erase(t)
		kind[idx(t)] = previous[t]
		astar.set_point_solid(t, false)
	return false


## The open plot the layout kept for a building added later (the Medicine Hall), with its ring.
## Ponds, trees and props keep off it.
func spare_plot_tiles() -> Array:
	var out: Array = []
	var plot: Rect2i = layout.get("spare_plot", Rect2i())
	if plot.size.x <= 0:
		return out
	var g := plot.grow(1)
	for y in range(g.position.y, g.end.y):
		for x in range(g.position.x, g.end.x):
			out.append(Vector2i(x, y))
	return out


## Things a fight has knocked from one tile to another: old tile -> new tile.
var moved := {}


func _rebuild_courtyard_list() -> void:
	courtyard_tiles.clear()
	for y in temple_h:
		for x in temple_w:
			var t := Vector2i(x, y)
			if walkable(t) and room_ids[idx(t)] == "courtyard":
				courtyard_tiles.append(t)


func _pond_fits(rect: Rect2i, blocked: Dictionary) -> bool:
	for y in range(rect.position.y - 1, rect.end.y + 1):
		for x in range(rect.position.x - 1, rect.end.x + 1):
			var t := Vector2i(x, y)
			if not in_bounds(t) or room_ids[idx(t)] != "courtyard" or paths.has(t) or objects.has(t) or kind[idx(t)] == WATER:
				return false
			if rect.has_point(t) and (blocked.has(t) or not walkable(t)):
				return false
	return true


func _key_tiles() -> Array:
	var out: Array = [BOARD_FRONT, WELL_SIDE, COOK_SPOT, REFECTORY_ENTRY, HIDE_SPOT, NAP_SPOT, PRIOR_SPOT, INCENSE_SPOT, GATE_INSIDE, DUEL_SPOT_A, DUEL_SPOT_B]
	out.append_array(seats)
	out.append_array(cushions)
	out.append_array(training_spots)
	for st in training_stations:
		out.append_array(st["spots"])
	for b in beds + elder_beds:
		out.append(b["tile"])
	if not prior_bed.is_empty():
		out.append(prior_bed["tile"])
	for id in rooms.keys():
		out.append_array(rooms[id]["doors"])
		if rooms[id].has("medicine"):
			out.append_array(TempleLayout.medicine_access_tiles(rooms[id]["medicine"]))
	return out


func _reach(start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + dv
			if not seen.has(n) and walkable(n):
				seen[n] = true
				queue.append(n)
	return seen


func _all_reachable(need: Array) -> bool:
	var seen: Dictionary = _reach(BOARD_FRONT)
	for t in need:
		if walkable(t) and not seen.has(t):
			return false
	return true


func _finish() -> void:
	FloorStyles.assign(self)
	courtyard_tiles.clear()
	for y in temple_h:
		for x in temple_w:
			var t := Vector2i(x, y)
			if walkable(t) and room_ids[idx(t)] == "courtyard":
				courtyard_tiles.append(t)
	astar.region = Rect2i(0, 0, W, H)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()
	for y in H:
		for x in W:
			var t := Vector2i(x, y)
			astar.set_point_solid(t, not walkable(t))


func _build() -> void:
	var n := W * H
	kind.resize(n)
	dust.resize(n)
	room_ids.resize(n)
	for i in n:
		var inside := i % W < temple_w and i / W < temple_h
		kind[i] = GROUND if inside else ROCK
		dust[i] = 0.0
		room_ids[i] = "courtyard" if inside else "outside"
	for x in temple_w:
		kind[idx(Vector2i(x, 0))] = WALL
		kind[idx(Vector2i(x, temple_h - 1))] = WALL
	for y in temple_h:
		kind[idx(Vector2i(0, y))] = WALL
		kind[idx(Vector2i(temple_w - 1, y))] = WALL

	for def in ROOM_DEFS:
		var r: Rect2i = def["rect"]
		rooms[def["id"]] = def.duplicate(true)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var t := Vector2i(x, y)
				var edge := x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
				kind[idx(t)] = WALL if edge else FLOOR
				room_ids[idx(t)] = def["id"]
		for d in def["doors"]:
			kind[idx(d)] = FLOOR

	# Hall of the Great Buddha
	_solid("statue", [Vector2i(21, 2), Vector2i(22, 2)])
	_solid("altar", [Vector2i(21, 3), Vector2i(22, 3)])
	for y in [5, 7]:
		for x in range(17, 27):
			var c := Vector2i(x, y)
			cushions.append(c)
			objects[c] = "cushion"

	# Dormitories: eight beds each, a chest at the foot of every bed.
	for t in [Vector2i(2, 2), Vector2i(2, 4), Vector2i(2, 6), Vector2i(2, 8), Vector2i(6, 2), Vector2i(6, 8), Vector2i(9, 2), Vector2i(9, 8)]:
		beds.append({"tile": t, "dorm": "west_dorm"})
		objects[t] = "bed"
	for t in [Vector2i(41, 2), Vector2i(41, 4), Vector2i(41, 6), Vector2i(41, 8), Vector2i(37, 2), Vector2i(37, 8), Vector2i(34, 2), Vector2i(34, 8)]:
		beds.append({"tile": t, "dorm": "east_dorm"})
		objects[t] = "bed"

	# Elders' Court: four cells in a row. The Prior sleeps in a building of their own.
	for x in [2, 4, 6, 8]:
		var et := Vector2i(x, 12)
		elder_beds.append({"tile": et, "dorm": "elders_court"})
		objects[et] = "bed"
	_solid("table", [Vector2i(5, 13)])
	prior_bed = {"tile": Vector2i(36, 12), "dorm": "prior_quarters"}
	objects[prior_bed["tile"]] = "bed"
	_solid("desk", [Vector2i(39, 13)])

	# Refectory: two long tables, benches both sides.
	for x in range(3, 11):
		_solid("table", [Vector2i(x, 20), Vector2i(x, 24)])
		for y in [19, 21, 23, 25]:
			var s := Vector2i(x, y)
			seats.append(s)
			objects[s] = "seat"
		seat_across[Vector2i(x, 19)] = Vector2i(x, 21)
		seat_across[Vector2i(x, 21)] = Vector2i(x, 19)
		seat_across[Vector2i(x, 23)] = Vector2i(x, 25)
		seat_across[Vector2i(x, 25)] = Vector2i(x, 23)
	head_seats = [Vector2i(3, 19), Vector2i(3, 21)]
	_solid("stove", [Vector2i(11, 27), Vector2i(12, 27)])

	# Woodshed
	_solid("woodpile", [Vector2i(40, 22), Vector2i(41, 22), Vector2i(41, 23)])
	_solid("log", [Vector2i(40, 27)])
	_solid("broom_cabinet", [Vector2i(36, 22), Vector2i(37, 22), Vector2i(38, 22)])
	_solid("tool_chest", [Vector2i(36, 27)])

	# Courtyard
	_solid("board", [BOARD])
	_solid("burner", [BURNER])
	_solid("well", [WELL])
	_solid("tree", [Vector2i(13, 13), Vector2i(31, 13), Vector2i(17, 27), Vector2i(28, 27)])
	for y in range(19, 24, 2):
		for x in range(17, 27, 2):
			training_spots.append(Vector2i(x, y))
	labels.append({"text": "Training Yard", "tile": Vector2i(17, 18), "size": 13, "dark": true})


func _build_fallback_medicine_hall() -> void:
	var r := Rect2i(Vector2i(12, 10), TempleLayout.MEDICINE_HALL_SIZE)
	var door := Vector2i(r.end.x - 1, r.get_center().y)
	var garden := Rect2i(14, r.end.y, 7, 1)
	var hall := TempleLayout.medicine_room(r, door, garden)
	rooms["medicine_hall"] = hall
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			var wall := x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
			kind[idx(t)] = WALL if wall and t != door else FLOOR
			room_ids[idx(t)] = "medicine_hall"
			objects.erase(t)
	var fixtures: Dictionary = hall["medicine"]
	for t in fixtures["cots"]:
		objects[t] = "cot"
	_solid("herb_cabinet", [fixtures["cabinet"]])
	_solid("pill_furnace", [fixtures["furnace"]])


func _solid(obj_name: String, tiles: Array) -> void:
	for t in tiles:
		kind[idx(t)] = SOLID
		objects[t] = obj_name


func seed_dust(rng: RandomNumberGenerator) -> void:
	for id in rooms.keys():
		var base := rng.randf_range(0.25, 0.65)
		for i in dust.size():
			if room_ids[i] == id and kind[i] == FLOOR:
				dust[i] = clampf(base + rng.randf_range(-0.1, 0.1), 0.0, 1.0)


# ---------------------------------------------------------------- paths

## Returns the tiles to walk through (start excluded). Empty if already there or unreachable.
func find_path(from: Vector2i, to: Vector2i) -> Array:
	var out: Array = []
	if from == to or not walkable(to) or not walkable(from):
		return out
	var p: Array[Vector2i] = astar.get_id_path(from, to)
	for v in p:
		out.append(v)
	if not out.is_empty():
		out.remove_at(0)
	return out


func random_courtyard_tile(rng: RandomNumberGenerator) -> Vector2i:
	var open: Array = reachable_courtyard()
	if open.is_empty():
		return BOARD_FRONT
	return open[rng.randi_range(0, open.size() - 1)]


var _reach_cache: Array = []
var _reach_for := -1

## Courtyard tiles you can actually walk to from the gate (some layouts leave walled-in pockets).
func reachable_courtyard() -> Array:
	if _reach_for == courtyard_tiles.size() and not _reach_cache.is_empty():
		return _reach_cache
	var seen := {GATE_INSIDE: true}
	var q: Array = [GATE_INSIDE]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if not seen.has(n) and walkable(n):
				seen[n] = true
				q.append(n)
	_reach_cache = courtyard_tiles.filter(func(t): return seen.has(t))
	if _reach_cache.is_empty():
		_reach_cache = courtyard_tiles.duplicate()
	_reach_for = courtyard_tiles.size()
	return _reach_cache


# ---------------------------------------------------------------- seats

func seat_neighbors(s: Vector2i) -> Array:
	var out: Array = []
	for off in [Vector2i(-1, 0), Vector2i(1, 0)]:
		var n: Vector2i = s + off
		if objects.get(n, "") == "seat":
			out.append(n)
	if seat_across.has(s):
		out.append(seat_across[s])
	return out


func is_head_seat(s: Vector2i) -> bool:
	return head_seats.has(s)


# ---------------------------------------------------------------- dust and footprints

func add_dust(minutes: float) -> void:
	var amt := DUST_PER_MINUTE * minutes
	for i in dust.size():
		if kind[i] == FLOOR and room_ids[i] != "courtyard":
			dust[i] = minf(1.0, dust[i] + amt)


func room_avg_dust(id: String) -> float:
	var total := 0.0
	var count := 0
	for i in dust.size():
		if room_ids[i] == id and kind[i] == FLOOR:
			total += dust[i]
			count += 1
	return total / maxf(1.0, float(count))


## The dustiest floor tile in a room, nudged per duster so two people spread out.
func dustiest_tile(id: String, duster_id: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := -1.0
	for i in dust.size():
		if room_ids[i] != id or kind[i] != FLOOR:
			continue
		var noise := fposmod(sin(float(i) * 7.13 + float(duster_id) * 3.71) * 9973.0, 1.0) * 0.08
		var s := dust[i] + noise
		if s > best_score:
			best_score = s
			best = Vector2i(i % W, i / W)
	return best


## Dusts a 3x3 patch. Returns how much dust was removed. Clears footprints there.
func dust_area(center: Vector2i, amount: float) -> float:
	var removed := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var t := center + Vector2i(dx, dy)
			if not is_indoor_floor(t):
				continue
			var i := idx(t)
			var r := minf(dust[i], amount)
			dust[i] -= r
			removed += r
			prints.erase(t)
	return removed


func leave_print(t: Vector2i, info: Dictionary) -> void:
	if not is_indoor_floor(t) or dust[idx(t)] < PRINT_DUST:
		return
	var arr: Array = prints.get(t, [])
	arr.append(info)
	if arr.size() > 3:
		arr.remove_at(0)
	prints[t] = arr


func prints_near(center: Vector2i) -> Array:
	var out: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append_array(prints.get(center + Vector2i(dx, dy), []))
	return out


func prints_in_room(id: String) -> Array:
	var out: Array = []
	for t in prints.keys():
		if room_at(t) == id:
			out.append_array(prints[t])
	return out


func forget_old_prints(now: float, max_age: float) -> void:
	for t in prints.keys():
		var arr: Array = prints[t]
		var kept: Array = arr.filter(func(p): return now - float(p["t"]) < max_age)
		if kept.is_empty():
			prints.erase(t)
		else:
			prints[t] = kept


# ---------------------------------------------------------------- drawing (placeholder art)

func _wall_building(t: Vector2i) -> String:
	var id: String = room_ids[idx(t)]
	return rooms.get(id, {}).get("shared_roof", id)


func wall_connections(tile: Vector2i) -> int:
	var building := _wall_building(tile)
	var mask := 0
	var offsets := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for i in offsets.size():
		var neighbour: Vector2i = tile + offsets[i]
		if in_bounds(neighbour) and kind[idx(neighbour)] == WALL and _wall_building(neighbour) == building:
			mask |= 1 << i
	return mask


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for y in H:
		for x in W:
			var t := Vector2i(x, y)
			var i := idx(t)
			var r := Rect2(Vector2(x * TILE, y * TILE), Vector2(TILE, TILE))
			var k := kind[i]
			var rid: String = room_ids[i]
			var col: Color
			if k == ROCK:
				col = ROCK_COLOR.lightened(0.04 * float((x * 7 + y * 13) % 3))
			elif k == WATER:
				col = WATER_COLOR.lightened(0.05 * float((x + y) % 2))
			elif k == WALL:
				col = rooms.get(rid, {}).get("floor", COURTYARD_A)
			elif rid == "courtyard":
				col = COURTYARD_A if (x + y) % 2 == 0 else COURTYARD_B
			else:
				col = rooms[rid]["floor"]
			if k != ROCK:   # the mountain outside the walls is drawn by the scenery layer
				draw_rect(r, COURTYARD_A if (k == WATER and _in_pond(t)) else col)
			# Every walkable tile is drawn from its floor type (floor_at), the same tiles the diorama uses.
			var fv := floor_variant(t)
			if bridge_tiles.has(t):
				VectoraithTiles.draw_floor_type(self, r, "water", fv)
			elif k == WATER and _in_pond(t):
				# ground under the corners of the pack's octagonal pond sprite, drawn over it below
				var under := "grass" if theme == "stone" else theme
				VectoraithTiles.draw_floor_type(self, r, under, fv)
			elif k == WATER and VectoraithTiles.draw_floor_type(self, r, "water", fv):
				_draw_pond_rim(t, r)
			elif k != WALL and k != ROCK and k != WATER and not (rid == "" and k == GROUND):
				VectoraithTiles.draw_floor_type(self, r, floor_at(t), fv, floor_tint(t))
			if k == WALL:
				VectoraithTiles.draw_floor_type(self, r, floor_at(t), fv, floor_tint(t))
				if not VectoraithTiles.draw_wall(self, r, wall_connections(t)):
					draw_rect(r, WALL_COLOR)
			if k == FLOOR and rid != "courtyard" and dust[i] > 0.02:
				var dc := DUST_COLOR
				dc.a = dust[i] * 0.55
				draw_rect(r, dc)
			if t in training_spots:
				_draw_training_mark(r)
			if prints.has(t):
				var arr: Array = prints[t]
				for j in arr.size():
					var o := Vector2(8 + j * 7, 10 + (j % 2) * 9)
					draw_circle(r.position + o, 2.5, Color(0.18, 0.12, 0.08, 0.85))
					draw_circle(r.position + o + Vector2(0, 5), 2.0, Color(0.18, 0.12, 0.08, 0.85))

	for pr in ponds:
		var frame: int = int(Time.get_ticks_msec() / 450) % 3
		var variant: int = 0 if (pr.position.x + pr.position.y) % 2 == 0 else 2
		VectoraithTiles.draw_pond(self, Rect2(Vector2(pr.position) * TILE, Vector2(pr.size) * TILE), frame, variant)
	for sp in bridges:
		VectoraithTiles.draw_bridge(self, Rect2(Vector2(sp.position.x * TILE - 4, sp.position.y * TILE + 2), Vector2(sp.size.x * TILE + 8, 28)))
	# Building shadows belong to the ground layer so they never darken a passing sprite.
	for id in rooms.keys():
		if id == "courtyard" or rooms[id].has("shared_roof"):
			continue
		var room: Rect2i = rooms[id]["rect"]
		var foot := Rect2(Vector2(room.position * TILE), Vector2(room.size * TILE))
		draw_rect(Rect2(Vector2(foot.position.x + 6, foot.end.y), Vector2(foot.size.x, 12)), Color(0, 0, 0, 0.17))
		draw_rect(Rect2(Vector2(foot.end.x, foot.position.y), Vector2(6, foot.size.y + 8)), Color(0, 0, 0, 0.12))
	for st in steps:
		if not VectoraithTiles.draw_stone_steps(self, Rect2(Vector2(st * TILE), Vector2(TILE, TILE))):
			for j in 4:
				draw_rect(Rect2(Vector2(st.x * TILE + 2, st.y * TILE + 3 + j * 7), Vector2(TILE - 4, 3)), COURTYARD_A.lightened(0.18))
	for t in objects.keys():
		_draw_object(t, objects[t])

	# Raised thresholds on every door, if the builders cared about spirits.
	if layout.get("thresholds", false):
		for id in rooms.keys():
			for d in rooms[id]["doors"]:
				draw_rect(Rect2(Vector2(d.x * TILE, d.y * TILE + TILE - 6), Vector2(TILE, 5)), Color(0.30, 0.18, 0.10))

	# Gates in the outer wall.
	for g in gates:
		for gt in g["tiles"]:
			draw_rect(Rect2(Vector2(gt.x * TILE, gt.y * TILE), Vector2(TILE, TILE)), ACCENT_COLOR.lightened(0.15))
		var first: Vector2i = g["tiles"][0]
		var gp := Vector2(first.x * TILE - 32, first.y * TILE + 21)
		if g["dir"].x != 0:
			gp = Vector2(first.x * TILE + (8 if g["dir"].x > 0 else -150), first.y * TILE - 6)
		draw_string(font, gp, g["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.7))
		if g.get("main", false) and layout.get("door_guardians", false):
			for gt in g["tiles"]:
				draw_circle(tile_center(gt), 7, Color(0.95, 0.75, 0.2))

	for id in rooms.keys():
		var rr: Rect2i = rooms[id]["rect"]
		draw_set_transform(Vector2(rr.position.x * TILE + 6, rr.position.y * TILE + 21), 0.0, Vector2(1.0, 1.0 / OBLIQUE_Y))   # upright text
		draw_string(font, Vector2.ZERO, rooms[id]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.92, 0.75))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not VectoraithTiles.has_prop("notice_board"):
		draw_string(font, Vector2(BOARD.x * TILE - 30, BOARD.y * TILE - 4), "Notice Board", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 0.85))
	for lb in labels:
		var lt: Vector2i = lb["tile"]
		var lc := Color(0.2, 0.15, 0.1, 0.8) if lb.get("dark", false) else Color(1, 0.92, 0.75)
		draw_string(font, Vector2(lt.x * TILE, lt.y * TILE + 20), lb["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, int(lb.get("size", 13)), lc)


## A wooden dummy: a post man whose arms and leg reach east, toward its practice tile.
func _draw_dummy(p: Vector2) -> void:
	draw_rect(Rect2(p + Vector2(8, 26), Vector2(16, 4)), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(p + Vector2(11, -6), Vector2(10, 33)), Color(0.47, 0.29, 0.16))
	draw_rect(Rect2(p + Vector2(11, -6), Vector2(10, 33)), Color(0.25, 0.15, 0.08), false, 1.0)
	for y in [2.0, 17.0]:
		draw_rect(Rect2(p + Vector2(10, y), Vector2(12, 2)), Color(0.42, 0.08, 0.07))
	var arm := Color(0.66, 0.50, 0.32)
	draw_line(p + Vector2(20, 4), p + Vector2(30, 2), arm, 3.0)
	draw_line(p + Vector2(20, 8), p + Vector2(30, 7), arm, 3.0)
	draw_line(p + Vector2(20, 13), p + Vector2(28, 13), arm, 3.0)
	draw_line(p + Vector2(20, 21), p + Vector2(29, 25), arm, 3.5)


## A brass inlay identifies a practice tile against any of the courtyard ground textures.
func _draw_training_mark(tile_rect: Rect2) -> void:
	var inlay := tile_rect.grow(-3.0)
	draw_rect(inlay, Color(0.46, 0.24, 0.09, 0.43))
	draw_rect(inlay, Color(0.19, 0.10, 0.05, 0.90), false, 3.0)
	draw_rect(inlay, Color(0.91, 0.71, 0.40, 0.95), false, 1.5)


## The temple's holy focus, drawn across the two statue tiles.
func _draw_focus(t: Vector2i, p: Vector2) -> void:
	if objects.get(t - Vector2i(1, 0), "") == "statue":
		return   # drawn once, across both tiles, from the left one
	var r := Rect2(p + Vector2(2, 0), Vector2(60, 32))
	match focus_id:
		"buddha":
			draw_rect(r, Color(0.85, 0.68, 0.22))
			draw_circle(r.get_center() + Vector2(0, -4), 9, Color(0.95, 0.80, 0.35))
		"sword":
			draw_rect(Rect2(p + Vector2(4, 16), Vector2(56, 16)), Color(0.45, 0.42, 0.40))
			draw_rect(Rect2(p + Vector2(29, -10), Vector2(6, 28)), Color(0.85, 0.88, 0.95))
			draw_rect(Rect2(p + Vector2(22, -14), Vector2(20, 4)), Color(0.75, 0.6, 0.2))
		"lamp":
			draw_rect(Rect2(p + Vector2(20, 14), Vector2(24, 16)), Color(0.75, 0.6, 0.25))
			draw_circle(p + Vector2(32, 8), 9, Color(1.0, 0.75, 0.3))
			draw_circle(p + Vector2(32, 8), 14, Color(1.0, 0.75, 0.3, 0.3))
		"pearl":
			draw_rect(Rect2(p + Vector2(14, 18), Vector2(36, 12)), Color(0.35, 0.22, 0.15))
			draw_circle(p + Vector2(32, 10), 11, Color(0.85, 0.95, 0.92))
		"bell":
			draw_colored_polygon(PackedVector2Array([p + Vector2(20, 2), p + Vector2(44, 2), p + Vector2(52, 30), p + Vector2(12, 30)]), Color(0.45, 0.55, 0.40))
		"tree":
			draw_rect(Rect2(p + Vector2(28, 10), Vector2(8, 22)), Color(0.38, 0.25, 0.14))
			draw_circle(p + Vector2(32, 6), 18, Color(0.22, 0.45, 0.24))
			draw_circle(p + Vector2(22, 10), 8, Color(0.85, 0.25, 0.25))
		"star":
			draw_circle(p + Vector2(32, 18), 13, Color(0.20, 0.20, 0.26))
			draw_circle(p + Vector2(32, 18), 18, Color(0.55, 0.65, 1.0, 0.25))
		"body":
			draw_rect(Rect2(p + Vector2(10, 4), Vector2(44, 26)), Color(0.55, 0.12, 0.10))
			draw_circle(p + Vector2(32, 12), 7, Color(0.70, 0.60, 0.45))
			draw_rect(Rect2(p + Vector2(24, 18), Vector2(16, 12)), Color(0.85, 0.65, 0.25))
		"bones":
			for j in 5:
				draw_rect(Rect2(p + Vector2(6 + j * 11, 6 + (j % 2) * 4), Vector2(4, 20)), Color(0.90, 0.88, 0.80))
			draw_circle(p + Vector2(54, 12), 8, Color(0.92, 0.90, 0.82))
		"spring":
			draw_circle(p + Vector2(32, 18), 15, Color(0.45, 0.42, 0.40))
			draw_circle(p + Vector2(32, 18), 11, Color(0.45, 0.75, 0.85))
		"mirror":
			draw_rect(Rect2(p + Vector2(26, 20), Vector2(12, 12)), Color(0.40, 0.25, 0.15))
			draw_circle(p + Vector2(32, 12), 13, Color(0.70, 0.55, 0.25))
			draw_circle(p + Vector2(32, 12), 10, Color(0.80, 0.85, 0.82))


const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")


func _draw_object(t: Vector2i, what: String) -> void:
	if what.begins_with("prop:"):
		return   # tileset props are y-sorted TallProp nodes (scripts/render/tall_prop.gd)
	var p := Vector2(t.x * TILE, t.y * TILE)
	var c := tile_center(t)
	match what:
		"dummy":
			_draw_dummy(p)
			return
		"plum_post":
			draw_circle(c + Vector2(0, 3), 9, Color(0, 0, 0, 0.22))
			draw_circle(c, 9, Color(0.30, 0.18, 0.10))
			draw_circle(c + Vector2(0, -2), 7.5, Color(0.62, 0.46, 0.28))
			draw_arc(c + Vector2(0, -2), 4.5, 0, TAU, 16, Color(0.45, 0.31, 0.17), 1.0)
			return
		"stone_lock":
			draw_rect(Rect2(p + Vector2(19, 14), Vector2(11, 9)), Color(0.58, 0.57, 0.54))
			draw_rect(Rect2(p + Vector2(19, 14), Vector2(11, 9)), Color(0.35, 0.34, 0.33), false, 1.0)
			draw_arc(p + Vector2(24.5, 14), 4, PI, TAU, 8, Color(0.35, 0.34, 0.33), 2.0)
			draw_rect(Rect2(p + Vector2(2, 21), Vector2(8, 7)), Color(0.50, 0.49, 0.47))
			return
		"statue":
			_draw_focus(t, p)
		"altar":
			if not VectoraithTiles.draw_prop(self, "altar_shrine", p):
				draw_rect(Rect2(p + Vector2(1, 6), Vector2(30, 20)), Color(0.55, 0.12, 0.10))
		"cushion":
			draw_circle(c, 9, Color(0.85, 0.52, 0.18))
		"bed", "cot":
			if not VectoraithTiles.draw_cot(self, p, what == "bed"):
				draw_rect(Rect2(p + Vector2(2, 3), Vector2(28, 17)), Color(0.78, 0.72, 0.58))
				draw_rect(Rect2(p + Vector2(4, 5), Vector2(8, 12)), Color(0.95, 0.93, 0.88))
				if what == "bed":
					var coffer := VectoraithTiles.BED_CHEST_RECT
					draw_rect(Rect2(p + coffer.position, coffer.size), Color(0.42, 0.24, 0.12))
		"table":
			# the pack's wooden bench planks, tinted to a darker table
			if not VectoraithTiles.draw_prop(self, "bench_half", p + Vector2(0, 2), Color(0.78, 0.56, 0.38)):
				draw_rect(Rect2(p + Vector2(0, 4), Vector2(32, 24)), Color(0.50, 0.30, 0.16))
		"seat":
			if not VectoraithTiles.draw_prop(self, "bench_half", p):
				draw_rect(Rect2(p + Vector2(4, 10), Vector2(24, 12)), Color(0.36, 0.22, 0.12))
		"stove", "pill_furnace":
			if not VectoraithTiles.draw_stove(self, p):
				draw_rect(Rect2(p + Vector2(1, 4), Vector2(30, 26)), Color(0.30, 0.28, 0.27))
		"woodpile":
			if not VectoraithTiles.draw_prop(self, "logs", p):
				for j in 3:
					draw_rect(Rect2(p + Vector2(2, 4 + j * 9), Vector2(28, 7)), Color(0.48, 0.32, 0.18))
		"log":
			if not VectoraithTiles.draw_prop(self, "branches", p):
				draw_rect(Rect2(p + Vector2(1, 9), Vector2(30, 14)), Color(0.44, 0.29, 0.16))
				draw_circle(p + Vector2(4, 16), 5, Color(0.12, 0.08, 0.05))
		"board":
			if not VectoraithTiles.has_prop("notice_board"):   # otherwise drawn by a y-sorted TallProp
				draw_rect(Rect2(p + Vector2(0, 2), Vector2(32, 26)), Color(0.40, 0.24, 0.12))
				draw_rect(Rect2(p + Vector2(4, 6), Vector2(10, 12)), Color(0.96, 0.93, 0.82))
				draw_rect(Rect2(p + Vector2(17, 8), Vector2(11, 14)), Color(0.96, 0.93, 0.82))
		"burner":
			if not VectoraithTiles.draw_prop(self, "urn", p):
				draw_circle(c, 12, Color(0.55, 0.42, 0.22))
				draw_circle(c, 6, Color(0.25, 0.2, 0.15))
		"well":
			if not VectoraithTiles.draw(self, "well", p):
				draw_circle(c, 14, Color(0.50, 0.50, 0.52))
				draw_circle(c, 8, Color(0.18, 0.32, 0.45))
		"tree":
			if VectoraithTiles.has("tree"):
				pass   # drawn by a y-sorted TallProp so people walk behind the crown
			else:
				draw_circle(c, 15, Color(0.24, 0.42, 0.22))
				draw_circle(c + Vector2(-4, -4), 8, Color(0.32, 0.52, 0.28))
		"lantern":
			if VectoraithTiles.has("lantern"):
				pass
			else:
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(28, 28)), _prop_colour(what))
		"spirit_wall":
			draw_rect(Rect2(p, Vector2(TILE, TILE)), ACCENT_COLOR)
			draw_rect(Rect2(p + Vector2(0, 2), Vector2(TILE, 4)), Color(0.20, 0.30, 0.25))
		"bridge":
			draw_rect(Rect2(p, Vector2(TILE, TILE)), Color(0.55, 0.38, 0.22))
			draw_rect(Rect2(p + Vector2(0, 14), Vector2(TILE, 3)), Color(0.42, 0.28, 0.16))
		"secret_door":
			draw_rect(Rect2(p + Vector2(4, 2), Vector2(24, 28)), WALL_COLOR.lightened(0.08))
		"screen":
			if not VectoraithTiles.draw_facade_piece(self, "window", Rect2(p + Vector2(2, 0), Vector2(28, 30))):
				draw_rect(Rect2(p + Vector2(3, 3), Vector2(26, 26)), _prop_colour(what))
		"paving":
			if not VectoraithTiles.draw_floor(self, Rect2(p, Vector2(TILE, TILE)), 0):
				draw_rect(Rect2(p, Vector2(TILE, TILE)), _prop_colour(what))
		"stage":
			if not VectoraithTiles.draw_terrain(self, Rect2(p, Vector2(TILE, TILE)), "planks", 0):
				draw_rect(Rect2(p, Vector2(TILE, TILE)), _prop_colour(what))
		_:
			if PROP_ART.has(what) and VectoraithTiles.draw_prop(self, PROP_ART[what], p):
				return
			if PROP_COLOURS.has(what):
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(28, 28)), _prop_colour(what))
				draw_string(ThemeDB.fallback_font, p + Vector2(9, 22), PROP_COLOURS[what][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))


## Which of the pack's pieces stands in for each piece of building furniture.
const PROP_ART := {
	"shelf": "crates", "desk": "chest", "herb_shelf": "crates", "cane_rack": "fence", "bench": "bench_half", "weapon_rack": "fence", "sword_stand": "fence",
	"coal": "jar", "forge": "urn", "anvil": "jar", "jar_shelf": "crates", "furnace": "urn", "tablet": "stele", "bone_niche": "stele",
	"ledger_shelf": "crates", "tub": "barrel", "bucket": "barrel", "rice_sack": "jar", "great_bell": "urn", "great_drum": "barrel",
	"lumber": "logs", "tool_rack": "fence", "small_altar": "urn", "grave": "stele", "armillary": "urn", "watch_post": "lantern_post",
	"lantern": "lantern_post", "rock": "bush", "chest": "chest", "herb": "herb_bed", "cabbage": "cabbage_head",
	"broom_cabinet": "crates", "tool_chest": "chest",
	"herb_cabinet": "chest", "railing": "fence", "relic_pagoda": "pagoda",
}


## Placeholder looks for the generated buildings' furniture: colour and a one-letter glyph.
const PROP_COLOURS := {
	"shelf": [Color(0.36, 0.22, 0.12), "S"], "desk": [Color(0.50, 0.32, 0.18), "D"], "herb_shelf": [Color(0.30, 0.42, 0.22), "H"],
	"cane_rack": [Color(0.40, 0.26, 0.14), "C"], "bench": [Color(0.42, 0.28, 0.16), "b"], "weapon_rack": [Color(0.45, 0.45, 0.50), "W"],
	"sword_stand": [Color(0.55, 0.20, 0.14), "/"],
	"coal": [Color(0.12, 0.12, 0.12), "c"], "forge": [Color(0.65, 0.25, 0.10), "F"], "anvil": [Color(0.25, 0.25, 0.28), "A"],
	"jar_shelf": [Color(0.48, 0.40, 0.30), "J"], "furnace": [Color(0.60, 0.42, 0.15), "F"], "tablet": [Color(0.15, 0.10, 0.08), "T"],
	"bone_niche": [Color(0.80, 0.78, 0.70), "o"], "ledger_shelf": [Color(0.36, 0.22, 0.12), "L"], "tub": [Color(0.35, 0.55, 0.60), "~"],
	"bucket": [Color(0.40, 0.30, 0.20), "u"], "rice_sack": [Color(0.85, 0.80, 0.65), "R"], "great_bell": [Color(0.45, 0.55, 0.40), "B"],
	"great_drum": [Color(0.60, 0.18, 0.12), "D"], "lumber": [Color(0.55, 0.40, 0.22), "="], "tool_rack": [Color(0.40, 0.40, 0.42), "t"],
	"small_altar": [Color(0.55, 0.12, 0.10), "a"], "grave": [Color(0.55, 0.55, 0.55), "+"], "armillary": [Color(0.70, 0.55, 0.25), "*"],
	"watch_post": [Color(0.35, 0.22, 0.14), "^"], "lantern": [Color(0.85, 0.35, 0.15), "l"], "rock": [Color(0.42, 0.42, 0.40), ""],
	"cot": [Color(0.80, 0.78, 0.70), ""], "chest": [Color(0.42, 0.24, 0.12), ""], "screen": [Color(0.75, 0.68, 0.55), ""],
	"paving": [Color(0.62, 0.60, 0.56), ""], "garden_pavilion": [Color(0.55, 0.20, 0.16), "p"], "stage": [Color(0.55, 0.30, 0.20), ""], "herb": [Color(0.35, 0.55, 0.28), ""],
	"cabbage": [Color(0.45, 0.62, 0.35), ""], "broom_cabinet": [Color(0.40, 0.26, 0.14), "B"],
	"tool_chest": [Color(0.42, 0.24, 0.12), "T"],
	"cave_rock": [Color(0.24, 0.23, 0.22), ""], "cave_mouth": [Color(0.08, 0.07, 0.07), "a"],
	"waterfall": [Color(0.55, 0.72, 0.85), "~"], "railing": [Color(0.55, 0.54, 0.50), ""], "relic_pagoda": [Color(0.70, 0.30, 0.18), "P"],
}


func _prop_colour(what: String) -> Color:
	return PROP_COLOURS.get(what, [Color(0.5, 0.5, 0.5), ""])[0]
