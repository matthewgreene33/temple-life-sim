extends Node2D
## The temple grounds as a tile grid: rooms, furniture, dust, footprints and paths.
## Placeholder art: everything is drawn with coloured rectangles in _draw().

const TILE := 32
const W := 44
const H := 30

const GROUND := 0   # outdoor courtyard
const FLOOR := 1    # indoor floor (gathers dust)
const WALL := 2
const SOLID := 3    # furniture you can't walk through

const DUST_PER_MINUTE := 0.0007   # about one full layer per game day
const PRINT_DUST := 0.2           # dust needed before footprints show

# Fixed spots that the AI walks to.
const BOARD := Vector2i(21, 14)
const BOARD_FRONT := Vector2i(21, 15)
const BURNER := Vector2i(21, 12)
const WELL := Vector2i(29, 16)
const WELL_SIDE := Vector2i(29, 17)
const PRIOR_SPOT := Vector2i(21, 4)
const INCENSE_SPOT := Vector2i(20, 3)
const COOK_SPOT := Vector2i(11, 26)
const REFECTORY_ENTRY := Vector2i(12, 22)
const HIDE_SPOT := Vector2i(39, 27)
const NAP_SPOT := Vector2i(37, 26)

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
]

const COURTYARD_A := Color(0.56, 0.54, 0.47)
const COURTYARD_B := Color(0.53, 0.51, 0.44)
const WALL_COLOR := Color(0.24, 0.15, 0.12)
const DUST_COLOR := Color(0.70, 0.62, 0.46)

var kind := PackedInt32Array()
var dust := PackedFloat32Array()
var room_ids: Array = []
var objects := {}        # Vector2i -> String
var prints := {}         # Vector2i -> Array of {who, sandal, size, t}
var rooms := {}          # id -> room def
var seats: Array = []    # refectory seats (Vector2i)
var cushions: Array = [] # prayer cushions (Vector2i)
var beds: Array = []     # {tile, dorm}
var training_spots: Array = []
var astar := AStarGrid2D.new()
var focus_id := "buddha"   # what sits on the altar: set by the simulation


func _init() -> void:
	_build()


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


# ---------------------------------------------------------------- building

func _build() -> void:
	var n := W * H
	kind.resize(n)
	dust.resize(n)
	room_ids.resize(n)
	for i in n:
		kind[i] = GROUND
		dust[i] = 0.0
		room_ids[i] = "courtyard"
	for x in W:
		kind[idx(Vector2i(x, 0))] = WALL
		kind[idx(Vector2i(x, H - 1))] = WALL
	for y in H:
		kind[idx(Vector2i(0, y))] = WALL
		kind[idx(Vector2i(W - 1, y))] = WALL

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

	# Refectory: two long tables, benches both sides.
	for x in range(3, 11):
		_solid("table", [Vector2i(x, 20), Vector2i(x, 24)])
		for y in [19, 21, 23, 25]:
			var s := Vector2i(x, y)
			seats.append(s)
			objects[s] = "seat"
	_solid("stove", [Vector2i(11, 27), Vector2i(12, 27)])

	# Woodshed
	_solid("woodpile", [Vector2i(40, 22), Vector2i(41, 22), Vector2i(41, 23)])
	_solid("log", [Vector2i(40, 27)])

	# Courtyard
	_solid("board", [BOARD])
	_solid("burner", [BURNER])
	_solid("well", [WELL])
	_solid("tree", [Vector2i(6, 14), Vector2i(37, 15), Vector2i(17, 27), Vector2i(28, 27)])
	for y in range(19, 24, 2):
		for x in range(17, 27, 2):
			training_spots.append(Vector2i(x, y))

	astar.region = Rect2i(0, 0, W, H)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()
	for y in H:
		for x in W:
			var t := Vector2i(x, y)
			astar.set_point_solid(t, not walkable(t))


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
	for _i in 50:
		var t := Vector2i(rng.randi_range(13, 31), rng.randi_range(11, 27))
		if walkable(t) and room_at(t) == "courtyard":
			return t
	return BOARD_FRONT


# ---------------------------------------------------------------- seats

func seat_neighbors(s: Vector2i) -> Array:
	var out: Array = []
	for off in [Vector2i(-1, 0), Vector2i(1, 0)]:
		var n: Vector2i = s + off
		if objects.get(n, "") == "seat":
			out.append(n)
	# Across the table: rows 19<->21 and 23<->25.
	var across := Vector2i(-1, -1)
	if s.y == 19 or s.y == 23:
		across = s + Vector2i(0, 2)
	elif s.y == 21 or s.y == 25:
		across = s - Vector2i(0, 2)
	if objects.get(across, "") == "seat":
		out.append(across)
	return out


func is_head_seat(s: Vector2i) -> bool:
	return s.x == 3 and (s.y == 19 or s.y == 21)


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
			if k == WALL:
				col = WALL_COLOR
			elif rid == "courtyard":
				col = COURTYARD_A if (x + y) % 2 == 0 else COURTYARD_B
			else:
				col = rooms[rid]["floor"]
			draw_rect(r, col)
			if k == FLOOR and rid != "courtyard" and dust[i] > 0.02:
				var dc := DUST_COLOR
				dc.a = dust[i] * 0.55
				draw_rect(r, dc)
			if prints.has(t):
				var arr: Array = prints[t]
				for j in arr.size():
					var o := Vector2(8 + j * 7, 10 + (j % 2) * 9)
					draw_circle(r.position + o, 2.5, Color(0.18, 0.12, 0.08, 0.85))
					draw_circle(r.position + o + Vector2(0, 5), 2.0, Color(0.18, 0.12, 0.08, 0.85))

	for t in objects.keys():
		_draw_object(t, objects[t])

	# Mountain gate in the south wall.
	for gx in [21, 22]:
		draw_rect(Rect2(Vector2(gx * TILE, (H - 1) * TILE), Vector2(TILE, TILE)), Color(0.66, 0.16, 0.14))
	draw_string(font, Vector2(19 * TILE + 8, (H - 1) * TILE + 21), "Mountain Gate", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.7))

	for id in rooms.keys():
		var rr: Rect2i = rooms[id]["rect"]
		draw_string(font, Vector2(rr.position.x * TILE + 6, rr.position.y * TILE + 21), rooms[id]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.92, 0.75))
	draw_string(font, Vector2(BOARD.x * TILE - 30, BOARD.y * TILE - 4), "Notice Board", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 0.85))
	draw_string(font, Vector2(17 * TILE, 18 * TILE + 20), "Training Yard", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.2, 0.15, 0.1, 0.8))


## The temple's holy focus, drawn across the two statue tiles.
func _draw_focus(t: Vector2i, p: Vector2) -> void:
	if t.x != 21:
		return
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


func _draw_object(t: Vector2i, what: String) -> void:
	var p := Vector2(t.x * TILE, t.y * TILE)
	var c := tile_center(t)
	match what:
		"statue":
			_draw_focus(t, p)
		"altar":
			draw_rect(Rect2(p + Vector2(1, 6), Vector2(30, 20)), Color(0.55, 0.12, 0.10))
		"cushion":
			draw_circle(c, 9, Color(0.85, 0.52, 0.18))
		"bed":
			draw_rect(Rect2(p + Vector2(3, 3), Vector2(26, 26)), Color(0.78, 0.72, 0.58))
			draw_rect(Rect2(p + Vector2(5, 4), Vector2(22, 7)), Color(0.95, 0.93, 0.88))
			# chest at the foot of the bed
			draw_rect(Rect2(p + Vector2(9, 22), Vector2(14, 8)), Color(0.42, 0.24, 0.12))
		"table":
			draw_rect(Rect2(p + Vector2(0, 4), Vector2(32, 24)), Color(0.50, 0.30, 0.16))
			draw_circle(c, 4, Color(0.92, 0.90, 0.84))
		"seat":
			draw_rect(Rect2(p + Vector2(4, 10), Vector2(24, 12)), Color(0.36, 0.22, 0.12))
		"stove":
			draw_rect(Rect2(p + Vector2(1, 4), Vector2(30, 26)), Color(0.30, 0.28, 0.27))
			draw_circle(c + Vector2(0, 4), 6, Color(0.95, 0.45, 0.12))
		"woodpile":
			for j in 3:
				draw_rect(Rect2(p + Vector2(2, 4 + j * 9), Vector2(28, 7)), Color(0.48, 0.32, 0.18))
		"log":
			draw_rect(Rect2(p + Vector2(1, 9), Vector2(30, 14)), Color(0.44, 0.29, 0.16))
			draw_circle(p + Vector2(4, 16), 5, Color(0.12, 0.08, 0.05))
		"board":
			draw_rect(Rect2(p + Vector2(0, 2), Vector2(32, 26)), Color(0.40, 0.24, 0.12))
			draw_rect(Rect2(p + Vector2(4, 6), Vector2(10, 12)), Color(0.96, 0.93, 0.82))
			draw_rect(Rect2(p + Vector2(17, 8), Vector2(11, 14)), Color(0.96, 0.93, 0.82))
		"burner":
			draw_circle(c, 12, Color(0.55, 0.42, 0.22))
			draw_circle(c, 6, Color(0.25, 0.2, 0.15))
		"well":
			draw_circle(c, 14, Color(0.50, 0.50, 0.52))
			draw_circle(c, 8, Color(0.18, 0.32, 0.45))
		"tree":
			draw_circle(c, 15, Color(0.24, 0.42, 0.22))
			draw_circle(c + Vector2(-4, -4), 8, Color(0.32, 0.52, 0.28))
