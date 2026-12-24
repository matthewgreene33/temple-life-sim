extends Node2D
## Environment simulation: fire, smoke and room temperature (systems-map.md §4, §4b),
## plus breakable walls, doors, windows and paper screens that change how rooms connect (§9).
##
## How it fits together:
##   * Every tile has a MATERIAL (what can burn there), FUEL, FIRE intensity, SMOKE density,
##     a WET amount (from bucket lines and rain) and a ROOF flag.
##   * WALL tiles block air. OPENINGS (doors, windows, paper screens) sit in walls or doorways
##     and pass air by how open they are. A broken wall becomes rubble and passes air freely.
##   * ROOMS (regions) are flood-filled from air tiles, split by walls and openings (as in
##     RimWorld, a door is not part of either room). Each room has one temperature.
##     Rooms are only recomputed when a wall breaks or is rebuilt, not when a door swings.
##   * Smoke diffuses tile to tile (slowly through closed doors), pools under roofs and leaves
##     only through unroofed tiles, chimneys, vents and cracks.
##   * Fire spreads between flammable tiles, burns fuel, makes smoke and heat, and burns
##     through timber walls (which then break, merging rooms and letting smoke out).
##   * People standing in smoke, fire or an uncomfortable room get hurt (apply_to_people).
##   * Things that need doing (fight a fire, repair a wall, sweep a chimney, vent a room)
##     are listed in `jobs`, and env_event is emitted for anything worth reacting to.
##
## The map is duck-typed: it needs W, H, TILE, kind, room_ids, objects, rooms, idx(),
## in_bounds(), walkable() and astar (the temple_map.gd API). People are duck-typed too:
## tile, wounds, down, take_hit(), health(), and optionally energy/stamina, mood, traits,
## asleep, activity, clothing, cold_tolerance, heat_tolerance, wet_cloth, crouching.

signal env_event(kind: String, data: Dictionary)

const OUTSIDE := -2      # pseudo-region: beyond the map edge, always at outdoor temperature
const NO_REGION := -1

# ---------------------------------------------------------------- materials

enum { M_NONE, M_STONE, M_EARTH, M_TIMBER, M_PLANK, M_PAPER, M_CLOTH, M_STRAW, M_OIL,
	M_FIREWOOD, M_LACQUER, M_ASH, M_RUBBLE, M_FOLIAGE }

## flam: how readily it catches (0..1). fuel: minutes of full burning.
## smoke: smoke per minute at full fire. wall_hp: toughness as a wall.
## leak: heat conductance as a wall (higher = draughtier). air: air passing through it as a wall.
const MATS := {
	M_NONE: {"name": "bare ground", "flam": 0.0, "fuel": 0.0, "smoke": 0.0, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_STONE: {"name": "stone", "flam": 0.0, "fuel": 0.0, "smoke": 0.0, "wall_hp": 12.0, "leak": 0.03, "air": 0.0},
	M_EARTH: {"name": "rammed earth", "flam": 0.0, "fuel": 0.0, "smoke": 0.0, "wall_hp": 8.0, "leak": 0.025, "air": 0.0},
	M_TIMBER: {"name": "timber", "flam": 0.35, "fuel": 90.0, "smoke": 0.10, "wall_hp": 5.0, "leak": 0.05, "air": 0.004},
	M_PLANK: {"name": "planking", "flam": 0.5, "fuel": 45.0, "smoke": 0.12, "wall_hp": 3.0, "leak": 0.08, "air": 0.01},
	M_PAPER: {"name": "paper screen", "flam": 0.95, "fuel": 4.0, "smoke": 0.08, "wall_hp": 0.6, "leak": 0.18, "air": 0.10},
	M_CLOTH: {"name": "cloth", "flam": 0.8, "fuel": 15.0, "smoke": 0.15, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_STRAW: {"name": "straw", "flam": 0.95, "fuel": 8.0, "smoke": 0.22, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_OIL: {"name": "lamp oil", "flam": 1.0, "fuel": 12.0, "smoke": 0.45, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_FIREWOOD: {"name": "firewood", "flam": 0.6, "fuel": 160.0, "smoke": 0.14, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_LACQUER: {"name": "lacquered wood", "flam": 0.45, "fuel": 60.0, "smoke": 0.2, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_ASH: {"name": "ash", "flam": 0.0, "fuel": 0.0, "smoke": 0.0, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_RUBBLE: {"name": "rubble", "flam": 0.0, "fuel": 0.0, "smoke": 0.0, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
	M_FOLIAGE: {"name": "a tree", "flam": 0.12, "fuel": 70.0, "smoke": 0.12, "wall_hp": 0.0, "leak": 0.0, "air": 1.0},
}

## What each map object is made of (temple_map.gd object names).
const OBJECT_MATS := {
	"bed": M_STRAW, "cushion": M_CLOTH, "table": M_PLANK, "seat": M_PLANK, "woodpile": M_FIREWOOD, "broom_cabinet": M_PLANK, "tool_chest": M_PLANK,
	"log": M_FIREWOOD, "board": M_PLANK, "statue": M_LACQUER, "altar": M_LACQUER, "tree": M_FOLIAGE,
	"stove": M_STONE, "well": M_STONE, "burner": M_STONE, "brazier": M_STONE, "furnace": M_STONE,
	"shelf": M_PLANK, "chest": M_PLANK, "scroll_rack": M_PAPER, "lamp": M_OIL, "curtain": M_CLOTH,
}

## Wall material for each room id; anything unknown is timber. The outer temple wall is stone.
const ROOM_WALLS := {"buddha_hall": M_TIMBER, "west_dorm": M_TIMBER, "east_dorm": M_TIMBER,
	"refectory": M_EARTH, "woodshed": M_PLANK, "courtyard": M_STONE}

# ---------------------------------------------------------------- openings

## air: [closed, open]. heat: heat conductance [closed, open] between the rooms either side.
const OPENING_TYPES := {
	"door": {"air": [0.04, 1.0], "heat": [0.12, 1.6], "hp": 4.0, "mat": M_PLANK},
	"window": {"air": [0.03, 0.8], "heat": [0.10, 1.2], "hp": 1.5, "mat": M_PAPER},
	"screen": {"air": [0.12, 1.0], "heat": [0.25, 1.6], "hp": 0.6, "mat": M_PAPER},
	"gate": {"air": [0.05, 1.0], "heat": [0.1, 2.0], "hp": 10.0, "mat": M_TIMBER},
}

# ---------------------------------------------------------------- heat sources

## heat: room heat units per minute when lit (a closed 3x3 cell gains ~15°C from a brazier).
## smoke: smoke per minute into its tile (minus what a working flue carries away).
const SOURCE_TYPES := {
	"stove": {"heat": 12.0, "smoke": 0.12, "name": "kitchen stove"},
	"brazier": {"heat": 9.0, "smoke": 0.1, "name": "brazier"},
	"furnace": {"heat": 25.0, "smoke": 0.2, "name": "alchemy furnace"},
	"kang": {"heat": 6.0, "smoke": 0.0, "name": "heated brick bed"},
	"incense": {"heat": 0.2, "smoke": 0.006, "name": "incense burner"},
	"lamp": {"heat": 0.5, "smoke": 0.004, "name": "oil lamp"},
	"ice": {"heat": -10.0, "smoke": 0.0, "name": "ice store"},
}

# ---------------------------------------------------------------- tuning

const DORM_VENT_RATE := 0.15
const GONG_TILES := 6             # burning tiles before the alarm gong calls the whole temple
const SMOKE_HAZE := 0.12
const SMOKE_THICK := 0.4
const SMOKE_CHOKING := 0.75
const SMOKE_MAX := 1.5
const SMOKE_DIFFUSE := 0.2          # per minute, between fully open tiles
const SMOKE_OUTDOOR_CLEAR := 0.35   # per minute on unroofed tiles at no wind
const SMOKE_CRACK_LEAK := 0.0015    # per minute under a sound roof
const ROOF_HEAT_LEAK := 0.008       # per roofed tile
const HOLE_HEAT_LEAK := 0.5         # per roof hole tile
const ROOM_HEAT_CAPACITY := 2.0     # per tile
const BODY_HEAT := 0.6              # per person in a room
const FIRE_HEAT := 6.0              # per fully burning tile
const FIRE_GROW := 0.25             # per minute
const FIRE_SPREAD := 0.09           # base chance per minute per neighbour
const SOOT_PER_MINUTE := 0.0004     # chimney soot while its source burns (~2 days of cooking)
const COMFORT := [10.0, 27.0]       # default comfortable range in °C
const STAGE_NAMES := ["", "Uncomfortable", "Bad", "Dangerous", "Deadly"]
const STAGE_STEPS := [0.0, 5.0, 12.0, 20.0]   # degrees beyond the comfortable range

# ---------------------------------------------------------------- state

var sim                    # main.gd (optional: for clock, weather, cast)
var map
var rng := RandomNumberGenerator.new()
var W := 0
var H := 0

var mat := PackedInt32Array()
var fuel := PackedFloat32Array()
var fire := PackedFloat32Array()
var smoke := PackedFloat32Array()
var wet := PackedFloat32Array()
var roof := PackedByteArray()
var wall := PackedByteArray()          # 1 = intact wall that blocks air
var wall_hp := PackedFloat32Array()
var wall_mat := PackedInt32Array()
var charred := PackedByteArray()       # 1 = burnt once (drawn black)
var region := PackedInt32Array()       # region id, NO_REGION for walls and openings
var air := PackedFloat32Array()        # 0..1 air conductance (cached)

var openings := {}       # Vector2i -> {type, open, propped_until, hp, broken, sides}
var sources: Array = []  # {id, tile, type, lit, heat, smoke, flue, auto, lit_until, name}
var chimneys: Array = [] # {id, tile, source, soot, blocked, warned}
var vents: Array = []    # {tile, rate} smoke holes in the roof
var regions: Array = []  # {id, tiles, roofed, holes, outdoor, temp, name, room_id, heat_in, people, links}
var heat_links: Array = []   # {a, b, k} fixed wall conductances between regions
var jobs: Array = []     # {id, type, tile, stand, room, priority, text, claimed_by, target}
var status := {}         # person id -> {smoke, temp, stage, cold, hot, on_fire, text}
var rooms_dirty := true

# Outdoor conditions, used when no weather system is present.
var climate := {"base": 6.0, "swing": 6.0}
var weather := "clear"
const WEATHER_OFFSETS := {"clear": 0.0, "cloudy": -1.5, "rain": -3.0, "wind": -2.0,
	"snowstorm": -12.0, "heat_wave": 12.0, "fog": -1.0}
var wind_strength := 0.2
var wind_dir := Vector2i(1, 0)
var raining := false
var minute_of_day := 300.0
var total_minutes := 0.0

var show_temps := false
var _job_seq := 0
var _event_cooldown := {}
var _redraw := 0.0
var _active_fire := 0
var fire_alerted := {} # actual witnesses and people warned within earshot
var _fire_alarm_announced := false
var _gong_rung := false
var _smoke_total := 0.0
var _smoke_layer: Node2D
var last_cause := ""          # what started the most recent fire
var last_culprit = null       # who, if anyone (a person object)
var ruin_called := false
var _wet_any := false
var _mark := PackedByteArray()
var _jobs_timer := 0.0


# ================================================================ setup

func setup(the_map, the_sim = null, seed_value: int = 0) -> void:
	map = the_map
	sim = the_sim
	rng.seed = seed_value if seed_value != 0 else randi()
	W = map.W
	H = map.H
	var n := W * H
	mat.resize(n); region.resize(n); wall_mat.resize(n)
	fuel.resize(n); fire.resize(n); smoke.resize(n); wet.resize(n); wall_hp.resize(n); air.resize(n)
	roof.resize(n); wall.resize(n); charred.resize(n)
	for i in n:
		var t := Vector2i(i % W, i / W)
		var rid: String = map.room_ids[i]
		var k: int = map.kind[i]
		roof[i] = 1 if rid != "courtyard" else 0
		fire[i] = 0.0
		smoke[i] = 0.0
		wet[i] = 0.0
		charred[i] = 0
		if k == map.WALL:
			wall[i] = 1
			var wm: int = ROOM_WALLS.get(rid, M_TIMBER)
			if t.x == 0 or t.y == 0 or t.x == W - 1 or t.y == H - 1:
				wm = M_STONE
			wall_mat[i] = wm
			wall_hp[i] = MATS[wm]["wall_hp"]
			mat[i] = wm
		else:
			wall[i] = 0
			wall_mat[i] = M_NONE
			wall_hp[i] = 0.0
			# Indoor floors are timber boards (slow to catch); the courtyard is flagstones.
			mat[i] = M_PLANK if rid != "courtyard" else M_NONE
		fuel[i] = MATS[mat[i]]["fuel"]
	# Indoor floor boards burn, but reluctantly.
	for t in map.objects.keys():
		var om: int = OBJECT_MATS.get(map.objects[t], -1)
		if om >= 0:
			var i: int = map.idx(t)
			mat[i] = om
			fuel[i] = MATS[om]["fuel"]
	_setup_openings()
	_setup_sources()
	rebuild_rooms()
	var t_out := outdoor_temp()
	for r in regions:
		r["temp"] = t_out + (3.0 if not r["outdoor"] else 0.0)
	_smoke_layer = SmokeLayer.new()
	_smoke_layer.env = self
	_smoke_layer.z_index = 5
	add_child(_smoke_layer)


func _setup_openings() -> void:
	openings.clear()
	for id in map.rooms.keys():
		var def: Dictionary = map.rooms[id]
		for d in def.get("doors", []):
			add_opening(d, "door")
		# Windows: every few tiles along walls that face the courtyard.
		var r: Rect2i = def["rect"]
		var count := 0
		for x in range(r.position.x + 2, r.end.x - 2, 4):
			for y in [r.position.y, r.end.y - 1]:
				count += _maybe_window(Vector2i(x, y))
		for y in range(r.position.y + 2, r.end.y - 2, 4):
			for x in [r.position.x, r.end.x - 1]:
				count += _maybe_window(Vector2i(x, y))
	# The Mountain Gate (two tiles in the south wall) is open by day.
	for gx in [21, 22]:
		var g := Vector2i(gx, H - 1)
		if map.in_bounds(g) and wall[map.idx(g)] == 1:
			add_opening(g, "gate", true)


func _maybe_window(t: Vector2i) -> int:
	if not map.in_bounds(t) or wall[map.idx(t)] != 1 or openings.has(t):
		return 0
	# Only on walls with an indoor floor on one side and the courtyard on the other.
	var sides := _air_neighbours(t)
	var indoor := false
	var outdoor := false
	for s in sides:
		if map.room_ids[map.idx(s)] == "courtyard":
			outdoor = true
		else:
			indoor = true
	if indoor and outdoor:
		add_opening(t, "window")
		return 1
	return 0


func _setup_sources() -> void:
	sources.clear()
	chimneys.clear()
	vents.clear()
	for t in map.objects.keys():
		match map.objects[t]:
			"stove":
				# Two stove tiles share one fire box: only add one source per stove.
				if map.objects.get(t - Vector2i(1, 0), "") == "stove":
					continue
				var s := add_source(t, "stove", false)
				add_chimney(s)
			"burner":
				add_source(t, "incense", true)
			"brazier", "furnace", "kang", "lamp", "ice":
				add_source(t, map.objects[t], false)
	# Winter braziers in the dormitories: no flue, so they smoke the room (§4b trade-off).
	for id in ["west_dorm", "east_dorm"]:
		if map.rooms.has(id):
			var r: Rect2i = map.rooms[id]["rect"]
			var c := r.get_center()
			for off in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				var t: Vector2i = c + off
				if map.walkable(t) and not map.objects.has(t):
					var s := add_source(t, "brazier", false)
					s["auto"] = "night_cold"
					break
	# A smoke hole in the refectory roof over the cooking corner, and one in the Buddha hall.
	for id in ["refectory", "buddha_hall"]:
		if map.rooms.has(id):
			var r: Rect2i = map.rooms[id]["rect"]
			vents.append({"tile": Vector2i(r.end.x - 3, r.end.y - 3) if id == "refectory" else r.get_center(), "rate": 0.05, "open": true})
	# And one over each dormitory, or the unflued braziers fill it every cold night.
	if bool(_prop(sim, "fire_buckets_enabled", false)):
		for id in ["west_dorm", "east_dorm"]:
			if map.rooms.has(id):
				vents.append({"tile": map.rooms[id]["rect"].get_center(), "rate": DORM_VENT_RATE, "open": true})


# ---------------------------------------------------------------- public builders

func add_opening(t: Vector2i, type: String, is_open := false) -> Dictionary:
	var spec: Dictionary = OPENING_TYPES[type]
	var o := {"tile": t, "type": type, "open": is_open, "propped_until": -1.0, "hp": spec["hp"],
		"broken": false, "sides": [], "open_until": -1.0}
	openings[t] = o
	var i: int = map.idx(t)
	mat[i] = spec["mat"]
	fuel[i] = MATS[spec["mat"]]["fuel"]
	rooms_dirty = true
	return o


func add_source(t: Vector2i, type: String, lit := false) -> Dictionary:
	var spec: Dictionary = SOURCE_TYPES[type]
	var s := {"id": sources.size(), "tile": t, "type": type, "lit": lit, "heat": spec["heat"],
		"smoke": spec["smoke"], "flue": -1, "auto": "", "lit_until": -1.0, "name": spec["name"]}
	sources.append(s)
	return s


## A chimney on the nearest wall tile to a source.
func add_chimney(src: Dictionary) -> Dictionary:
	var best := Vector2i(-1, -1)
	var best_d := 999
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var t: Vector2i = src["tile"] + Vector2i(dx, dy)
			if map.in_bounds(t) and wall[map.idx(t)] == 1 and not openings.has(t):
				var d := absi(dx) + absi(dy)
				if d < best_d:
					best_d = d
					best = t
	var c := {"id": chimneys.size(), "tile": best if best.x >= 0 else src["tile"], "source": src["id"],
		"soot": rng.randf_range(0.1, 0.45), "blocked": "", "warned": false}
	chimneys.append(c)
	src["flue"] = c["id"]
	return c


# ================================================================ rooms

## Flood-fill air tiles into regions. Walls and openings belong to no region.
func rebuild_rooms() -> void:
	var old_temps := {}
	var old_region := region.duplicate()
	for r in regions:
		old_temps[r["id"]] = r["temp"]
	_sync_with_map()
	var n := W * H
	for i in n:
		region[i] = NO_REGION
	regions.clear()
	for i in n:
		if region[i] != NO_REGION or not _is_room_air(i):
			continue
		var rid := regions.size()
		var tiles: Array = []
		var stack: Array = [i]
		region[i] = rid
		while not stack.is_empty():
			var c: int = stack.pop_back()
			tiles.append(c)
			var cx := c % W
			var cy := c / W
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = cx + off.x
				var ny: int = cy + off.y
				if nx < 0 or ny < 0 or nx >= W or ny >= H:
					continue
				var j := ny * W + nx
				if region[j] == NO_REGION and _is_room_air(j):
					region[j] = rid
					stack.append(j)
		var roofed := 0
		var names := {}
		var t_sum := 0.0
		var t_count := 0
		for c in tiles:
			roofed += roof[c]
			var nm: String = map.room_ids[c]
			names[nm] = int(names.get(nm, 0)) + 1
			var orid: int = old_region[c] if c < old_region.size() else NO_REGION
			if old_temps.has(orid):
				t_sum += float(old_temps[orid])
				t_count += 1
		var room_id := ""
		var best := -1
		for nm in names.keys():
			if int(names[nm]) > best:
				best = int(names[nm])
				room_id = nm
		var outdoor := float(roofed) < float(tiles.size()) * 0.7 or room_id == "courtyard"
		regions.append({"id": rid, "tiles": tiles, "count": tiles.size(), "roofed": roofed,
			"holes": tiles.size() - roofed, "outdoor": outdoor, "room_id": room_id,
			"temp": (t_sum / t_count) if t_count > 0 else outdoor_temp(), "heat_in": 0.0, "people": 0,
			"wall_leak": 0.0, "smoke_avg": 0.0, "fire_tiles": 0})
	_compute_links()
	_refresh_air()
	rooms_dirty = false
	emit_signal("env_event", "rooms_changed", {"count": regions.size()})


func _is_room_air(i: int) -> bool:
	return wall[i] == 0 and not openings.has(Vector2i(i % W, i / W))


## Pick up map changes made by other systems (a carved room, a new wall).
func _sync_with_map() -> void:
	for i in W * H:
		var k: int = map.kind[i]
		if k == map.WALL and wall[i] == 0 and mat[i] != M_RUBBLE:
			wall[i] = 1
			var wm: int = ROOM_WALLS.get(map.room_ids[i], M_TIMBER)
			wall_mat[i] = wm
			wall_hp[i] = MATS[wm]["wall_hp"]
			mat[i] = wm
			fuel[i] = MATS[wm]["fuel"]
		elif k != map.WALL and wall[i] == 1:
			wall[i] = 0
			if not openings.has(Vector2i(i % W, i / W)):
				mat[i] = M_PLANK if map.room_ids[i] != "courtyard" else M_NONE
				fuel[i] = MATS[mat[i]]["fuel"]
		if map.room_ids[i] != "courtyard" and mat[i] != M_RUBBLE:
			roof[i] = 1 if roof[i] == 1 or map.room_ids[i] != "courtyard" else 0


func _air_neighbours(t: Vector2i) -> Array:
	var out: Array = []
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = t + off
		if map.in_bounds(n) and wall[map.idx(n)] == 0 and not openings.has(n):
			out.append(n)
	return out


## Regions on the far sides of a wall or opening tile (OUTSIDE if it is on the map edge).
func _sides_of(t: Vector2i) -> Array:
	var out: Array = []
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = t + off
		var r := OUTSIDE
		if map.in_bounds(n):
			var j: int = map.idx(n)
			r = region[j]
			if r == NO_REGION:
				continue
		if not out.has(r):
			out.append(r)
	return out


func _compute_links() -> void:
	var acc := {}
	for i in W * H:
		if wall[i] != 1:
			continue
		var t := Vector2i(i % W, i / W)
		if openings.has(t):
			continue
		var sides := _sides_of(t)
		var k: float = MATS[wall_mat[i]]["leak"]
		for a in range(sides.size()):
			for b in range(a + 1, sides.size()):
				var key := "%d:%d" % [mini(sides[a], sides[b]), maxi(sides[a], sides[b])]
				acc[key] = float(acc.get(key, 0.0)) + k
	heat_links.clear()
	for key in acc.keys():
		var parts: PackedStringArray = key.split(":")
		heat_links.append({"a": int(parts[0]), "b": int(parts[1]), "k": float(acc[key])})
	for o in openings.values():
		o["sides"] = _sides_of(o["tile"])


func _refresh_air() -> void:
	for i in W * H:
		if wall[i] == 1 and not openings.has(Vector2i(i % W, i / W)):
			air[i] = MATS[wall_mat[i]]["air"] if wall_hp[i] > 0.0 else 1.0
		else:
			air[i] = 1.0
	for o in openings.values():
		air[map.idx(o["tile"])] = opening_air(o)


func opening_air(o: Dictionary) -> float:
	if o["broken"]:
		return 1.0
	var spec: Dictionary = OPENING_TYPES[o["type"]]
	return spec["air"][1] if is_open(o) else spec["air"][0]


func opening_heat(o: Dictionary) -> float:
	var spec: Dictionary = OPENING_TYPES[o["type"]]
	if o["broken"]:
		return spec["heat"][1] * 1.2
	return spec["heat"][1] if is_open(o) else spec["heat"][0]


func is_open(o: Dictionary) -> bool:
	return o["open"] or o["broken"] or total_minutes < float(o["propped_until"]) or total_minutes < float(o["open_until"])


func region_at(t: Vector2i) -> Dictionary:
	if not map.in_bounds(t):
		return {}
	var r := region[map.idx(t)]
	if r < 0:
		# Walls and doorways: use any neighbouring room.
		for s in _sides_of(t):
			if s >= 0:
				return regions[s]
		return {}
	return regions[r]


# ================================================================ openings and walls (public)

## Open or close a door, window or screen. `minutes` > 0 props it open for that long.
func set_open(t: Vector2i, want_open: bool, minutes := 0.0) -> void:
	if not openings.has(t):
		return
	var o: Dictionary = openings[t]
	if minutes > 0.0 and want_open:
		o["propped_until"] = total_minutes + minutes
	else:
		o["open"] = want_open
		if not want_open:
			o["propped_until"] = -1.0
	air[map.idx(t)] = opening_air(o)


## Someone walked through: a door swings open for a minute (call from on_step).
func on_step(_who, t: Vector2i) -> void:
	if openings.has(t):
		var o: Dictionary = openings[t]
		o["open_until"] = total_minutes + 1.0
		air[map.idx(t)] = opening_air(o)


## Open every door and window of a room to let smoke out (and heat, and air for any fire).
func vent_room(rid: int, minutes := 60.0) -> int:
	var n := 0
	for o in openings.values():
		if (o["sides"] as Array).has(rid):
			set_open(o["tile"], true, minutes)
			n += 1
	return n


func tear(t: Vector2i, cause := "torn") -> void:
	if openings.has(t):
		damage_wall(t, 999.0, cause)


func is_breach(t: Vector2i) -> bool:
	if openings.has(t):
		return openings[t]["broken"]
	return map.in_bounds(t) and mat[map.idx(t)] == M_RUBBLE


func _structures():
	if sim == null:
		return null
	var s = sim.get("structures")
	return s if s is Object else null


## Damage a wall, door, window or paper screen. Returns true if it broke.
## When the construction system (sim.structures) exists it owns wall HP; we only
## follow its result so smoke, heat and rooms update.
func damage_wall(t: Vector2i, amount: float, cause := "") -> bool:
	if not map.in_bounds(t):
		return false
	var i: int = map.idx(t)
	var st = _structures()
	if st != null and st.has_method("damage_tile"):
		var broke := false
		if cause == "fire" and st.has_method("burn_tile"):
			broke = bool(st.burn_tile(t, amount * 10.0))   # their HP scale is ~10x ours
		else:
			broke = bool(st.damage_tile(t, amount, cause))
		if broke:
			_mark_breach(t, cause)
		return broke
	if openings.has(t):
		var o: Dictionary = openings[t]
		if o["broken"]:
			return false
		o["hp"] = float(o["hp"]) - amount
		if float(o["hp"]) <= 0.0:
			o["broken"] = true
			o["hp"] = 0.0
			air[i] = 1.0
			if map.kind[i] == map.WALL:
				_set_map_passable(t, true)
			_emit("wall_broken", {"tile": t, "what": o["type"], "cause": cause}, "")
			_add_job("repair", t, 0.5, "Mend the broken %s" % o["type"])
			rooms_dirty = true
			return true
		return false
	if wall[i] != 1:
		return false
	wall_hp[i] -= amount
	if wall_hp[i] <= 0.0:
		var what: String = MATS[wall_mat[i]]["name"]
		wall[i] = 0
		wall_hp[i] = 0.0
		mat[i] = M_RUBBLE
		fuel[i] = 0.0
		fire[i] = 0.0
		roof[i] = 0   # the roof over a broken wall comes down with it
		_set_map_passable(t, true)
		_emit("wall_broken", {"tile": t, "what": what + " wall", "cause": cause}, "")
		_add_job("repair", t, 0.55, "Rebuild the broken %s wall" % what)
		rooms_dirty = true
		return true
	return false


## Our side of a wall breaking in sim.structures: air, roof and rooms follow.
func _mark_breach(t: Vector2i, cause: String) -> void:
	var i: int = map.idx(t)
	if openings.has(t):
		openings[t]["broken"] = true
		air[i] = 1.0
	elif wall[i] == 1:
		wall[i] = 0
		mat[i] = M_RUBBLE
		fuel[i] = 0.0
		fire[i] = 0.0
		roof[i] = 0
	_emit("wall_broken", {"tile": t, "what": "wall", "cause": cause}, "")
	rooms_dirty = true


## Mend a wall or opening. Returns true when it is whole again.
func repair_wall(t: Vector2i, amount: float, by = null) -> bool:
	if not map.in_bounds(t):
		return false
	var i: int = map.idx(t)
	var st = _structures()
	if st != null and st.has_method("repair_tile"):
		var done := bool(st.repair_tile(t, amount, by))
		if done:
			if openings.has(t):
				openings[t]["broken"] = false
				air[i] = opening_air(openings[t])
			elif mat[i] == M_RUBBLE:
				mat[i] = wall_mat[i] if wall_mat[i] != M_NONE else M_TIMBER
				fuel[i] = MATS[mat[i]]["fuel"]
				roof[i] = 1 if map.room_ids[i] != "courtyard" else 0
			charred[i] = 0
			_finish_jobs_at(t, "repair")
			rooms_dirty = true
		return done
	if openings.has(t):
		var o: Dictionary = openings[t]
		var max_hp: float = OPENING_TYPES[o["type"]]["hp"]
		o["hp"] = minf(max_hp, float(o["hp"]) + amount * max_hp)
		if float(o["hp"]) >= max_hp and o["broken"]:
			o["broken"] = false
			o["open"] = false
			var om: int = OPENING_TYPES[o["type"]]["mat"]
			mat[i] = om
			fuel[i] = MATS[om]["fuel"]
			charred[i] = 0
			if o["type"] == "window":
				_set_map_passable(t, false)
			air[i] = opening_air(o)
			_finish_jobs_at(t, "repair")
			_emit("wall_repaired", {"tile": t, "what": o["type"]}, "")
			rooms_dirty = true
			return true
		return not o["broken"]
	if mat[i] != M_RUBBLE and wall[i] == 1:
		var wm: int = wall_mat[i]
		wall_hp[i] = minf(MATS[wm]["wall_hp"], wall_hp[i] + amount * MATS[wm]["wall_hp"])
		return wall_hp[i] >= MATS[wm]["wall_hp"]
	if mat[i] != M_RUBBLE:
		return true
	# Rebuilding rubble: progress is stored in wall_hp until it reaches the full value.
	var wm2: int = wall_mat[i] if wall_mat[i] != M_NONE else M_TIMBER
	wall_hp[i] += amount * MATS[wm2]["wall_hp"]
	if wall_hp[i] < MATS[wm2]["wall_hp"]:
		return false
	wall[i] = 1
	wall_hp[i] = MATS[wm2]["wall_hp"]
	mat[i] = wm2
	fuel[i] = MATS[wm2]["fuel"]
	smoke[i] = 0.0
	charred[i] = 0
	roof[i] = 1 if map.room_ids[i] != "courtyard" else 0
	_set_map_passable(t, false)
	_finish_jobs_at(t, "repair")
	_emit("wall_repaired", {"tile": t, "what": MATS[wm2]["name"] + " wall"}, "")
	rooms_dirty = true
	return true


## Pull tiles off the roof (emergency venting) or patch a roof hole.
func set_roof(t: Vector2i, has_roof: bool) -> void:
	if map.in_bounds(t):
		roof[map.idx(t)] = 1 if has_roof else 0
		rooms_dirty = true


func _set_map_passable(t: Vector2i, passable: bool) -> void:
	var i: int = map.idx(t)
	map.kind[i] = map.FLOOR if passable else map.WALL
	if map.astar != null and map.astar.is_in_boundsv(t):
		map.astar.set_point_solid(t, not passable)


# ================================================================ fire (public)

## Set a tile alight. oil = a knocked-over lamp (adds fuel and thick black smoke).
func ignite(t: Vector2i, cause := "", oil := false, culprit = null) -> bool:
	if not map.in_bounds(t):
		return false
	var i: int = map.idx(t)
	if oil:
		mat[i] = M_OIL
		fuel[i] = maxf(fuel[i], MATS[M_OIL]["fuel"])
	if fuel[i] <= 0.0 or MATS[mat[i]]["flam"] <= 0.0:
		return false
	if fire[i] > 0.0:
		return true
	fire[i] = 0.15
	wet[i] = 0.0
	_active_fire += 1
	last_cause = cause
	last_culprit = culprit
	_emit("fire_started", {"tile": t, "cause": cause, "room": _room_label(t), "material": MATS[mat[i]]["name"]}, "fire_started:%d" % region[i])
	return true


## Throw water on a tile (a bucket is about 0.5). Puts out fire and wets nearby tiles.
func douse(t: Vector2i, water := 0.5) -> float:
	var put_out := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := t + Vector2i(dx, dy)
			if not map.in_bounds(n):
				continue
			var i: int = map.idx(n)
			var w := water if (dx == 0 and dy == 0) else water * 0.35
			var before := fire[i]
			fire[i] = maxf(0.0, fire[i] - w * 1.4)
			wet[i] = minf(1.0, wet[i] + w)
			_wet_any = true
			put_out += before - fire[i]
			if before > 0.0 and fire[i] <= 0.0:
				smoke[i] = minf(SMOKE_MAX, smoke[i] + 0.15)   # a hiss of steam and smoke
	return put_out


## Cut a firebreak: remove the fuel from a tile (furniture dragged away, boards pulled up).
func clear_fuel(t: Vector2i) -> void:
	if map.in_bounds(t):
		var i: int = map.idx(t)
		if wall[i] == 0:
			fuel[i] = 0.0
			mat[i] = M_NONE


func burning_tiles() -> Array:
	var out: Array = []
	if _active_fire <= 0:
		return out
	for i in W * H:
		if fire[i] > 0.0:
			out.append(Vector2i(i % W, i / W))
	return out


func is_burning(t: Vector2i) -> bool:
	return map.in_bounds(t) and fire[map.idx(t)] > 0.0


func fire_count() -> int:
	return _active_fire


# ================================================================ heat sources and chimneys (public)

func set_lit(src: Dictionary, lit: bool, minutes := 0.0) -> void:
	src["lit"] = lit
	src["lit_until"] = total_minutes + minutes if (lit and minutes > 0.0) else -1.0


func source_near(t: Vector2i, type := "", radius := 2) -> Dictionary:
	for s in sources:
		var st: Vector2i = s["tile"]
		if (type == "" or s["type"] == type) and absi(st.x - t.x) <= radius and absi(st.y - t.y) <= radius:
			return s
	return {}


## How well a flue draws, 0..1 (negative = smoke pushed back down by a gale).
func flue_draw(c: Dictionary) -> float:
	if c["blocked"] != "":
		return 0.0
	var d := clampf(1.0 - float(c["soot"]) * 1.1, 0.0, 1.0)
	var w := wind()
	if w > 0.75:
		d -= (w - 0.75) * 2.5
	return d


func block_chimney(id: int, why: String) -> void:
	var c: Dictionary = chimneys[id]
	if c["blocked"] != "":
		return
	c["blocked"] = why
	_emit("chimney_blocked", {"chimney": id, "tile": c["tile"], "why": why, "room": _room_label(c["tile"])}, "")


## Sweep a chimney (chore). amount 1.0 = a full sweep. Clears blockages too.
func sweep_chimney(id: int, amount := 1.0) -> void:
	var c: Dictionary = chimneys[id]
	c["soot"] = maxf(0.0, float(c["soot"]) - amount)
	if amount >= 0.5:
		c["blocked"] = ""
	c["warned"] = false
	_finish_jobs_at(c["tile"], "sweep_chimney")
	_emit("chimney_swept", {"chimney": id, "tile": c["tile"]}, "")


func chimneys_needing_sweep() -> Array:
	return chimneys.filter(func(c): return float(c["soot"]) > 0.6 or c["blocked"] != "")


# ================================================================ outdoors

func _weather_node():
	if sim == null:
		return null
	var o = sim.get("outdoors")
	if o == null:
		return null
	if o is Object and o.get("weather") != null:
		return o.get("weather")
	if o is Object and o.has_method("outdoor_temp_c"):
		return o
	return null


func outdoor_temp() -> float:
	var w = _weather_node()
	if w != null and w.has_method("outdoor_temp_c"):
		return float(w.outdoor_temp_c())
	var day_curve := sin((minute_of_day - 540.0) / 1440.0 * TAU)
	return float(climate["base"]) + float(climate["swing"]) * day_curve + float(WEATHER_OFFSETS.get(weather, 0.0))


func wind() -> float:
	var w = _weather_node()
	if w != null and w.has_method("wind"):
		return float(w.wind())
	return wind_strength


func wind_vector() -> Vector2i:
	var w = _weather_node()
	if w != null and w.has_method("wind_dir"):
		return w.wind_dir()
	return wind_dir


func is_raining() -> bool:
	var w = _weather_node()
	if w != null and w.has_method("is_raining"):
		return bool(w.is_raining())
	return raining or weather == "rain"


func is_snowing() -> bool:
	var w = _weather_node()
	if w != null and w.has_method("is_snowing"):
		return bool(w.is_snowing())
	return weather == "snowstorm"


## Daily roll of the fallback weather, and chimney mishaps (nests, snow, fallen tiles).
func new_day() -> void:
	if _weather_node() == null:
		var r := rng.randf()
		var base: float = float(climate["base"])
		if r < 0.45:
			weather = "clear"
		elif r < 0.65:
			weather = "cloudy"
		elif r < 0.8:
			weather = "rain"
		elif r < 0.9:
			weather = "wind"
		elif base < 10.0:
			weather = "snowstorm"
		else:
			weather = "heat_wave"
		raining = weather == "rain"
		wind_strength = clampf(rng.randf_range(0.0, 0.5) + (0.45 if weather == "wind" or weather == "snowstorm" else 0.0), 0.0, 1.0)
		wind_dir = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi_range(0, 3)]
	for c in chimneys:
		if c["blocked"] != "":
			continue
		var roll := rng.randf()
		if is_snowing() and roll < 0.25:
			block_chimney(c["id"], "snow")
		elif roll < 0.03:
			block_chimney(c["id"], "a bird's nest")
		elif roll < 0.045:
			block_chimney(c["id"], "a fallen roof tile")


# ================================================================ main step

## Advance the environment by m game minutes.
func step(m: float, people: Array = []) -> void:
	if sim != null:
		var mod = sim.call("minute_of_day") if sim.has_method("minute_of_day") else null
		if mod != null:
			minute_of_day = float(mod)
		var tm = sim.get("total_minutes")
		if tm != null:
			total_minutes = float(tm)
		else:
			total_minutes += m
	else:
		total_minutes += m
		minute_of_day = fposmod(minute_of_day + m, 1440.0)
	if rooms_dirty:
		rebuild_rooms()
	var left := m
	while left > 0.0:
		var dt := minf(left, 1.0)
		_tend_sources(dt, people)
		_step_fire(dt)
		_step_smoke(dt)
		_step_temperature(dt, people)
		if rooms_dirty:
			rebuild_rooms()
		left -= dt
	_jobs_timer -= m
	if _jobs_timer <= 0.0 or _active_fire > 0:
		_jobs_timer = 5.0
		_update_jobs()
	if sim != null and not people.is_empty():
		_update_fire_alarm(people)
	if not people.is_empty():
		apply_to_people(people, m)


func _process(delta: float) -> void:
	_redraw -= delta
	if _redraw <= 0.0 and not FlatView.hidden:
		_redraw = 0.25
		queue_redraw()
		if _smoke_layer != null:
			_smoke_layer.queue_redraw()


# ---------------------------------------------------------------- sources

func _tend_sources(m: float, people: Array) -> void:
	var t_out := outdoor_temp()
	var night := minute_of_day >= 1230.0 or minute_of_day < 330.0
	for s in sources:
		var t: Vector2i = s["tile"]
		# The stove burns while someone cooks at it, then dies down.
		if s["type"] == "stove":
			for p in people:
				var act = p.get("activity")
				var pt = p.get("tile")
				if act == "cook" and pt is Vector2i and (pt - t).length_squared() <= 9:
					set_lit(s, true, 30.0)
					break
		if s["auto"] == "night_cold":
			var r := region_at(t)
			var cold: bool = not r.is_empty() and float(r["temp"]) < 13.0 and t_out < 14.0
			if night and cold and not s["lit"]:
				set_lit(s, true)
				_emit("brazier_lit", {"tile": t, "room": _room_label(t)}, "brazier:%d" % s["id"])
			elif not night and s["lit"] and (not bool(_prop(sim, "temple_resilience_enabled", false)) or float(s["lit_until"]) < 0.0):
				set_lit(s, false)
		if s["lit"] and float(s["lit_until"]) >= 0.0 and total_minutes > float(s["lit_until"]):
			s["lit"] = false
		if not s["lit"]:
			continue
		var i: int = map.idx(t)
		var sm: float = s["smoke"]
		if int(s["flue"]) >= 0:
			var c: Dictionary = chimneys[s["flue"]]
			c["soot"] = minf(1.0, float(c["soot"]) + SOOT_PER_MINUTE * m)
			var draw := flue_draw(c)
			sm *= clampf(1.0 - draw, 0.0, 1.6)   # a backdraught can push extra smoke in
			if float(c["soot"]) > 0.6 and not c["warned"]:
				c["warned"] = true
				_emit("chimney_dirty", {"chimney": c["id"], "tile": c["tile"], "room": _room_label(t)}, "")
			# Soot fire in the flue: it catches the wall or roof next to it.
			if float(c["soot"]) > 0.85 and rng.randf() < 0.002 * m:
				c["soot"] = 0.2
				_emit("chimney_fire", {"chimney": c["id"], "tile": c["tile"], "room": _room_label(t)}, "")
				ignite(c["tile"], "a soot fire in the chimney")
		smoke[i] = minf(SMOKE_MAX, smoke[i] + sm * m)


# ---------------------------------------------------------------- fire

const N8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

func _step_fire(m: float) -> void:
	# Dry out.
	if _wet_any:
		_wet_any = false
		for i in W * H:
			if wet[i] > 0.0:
				wet[i] = maxf(0.0, wet[i] - 0.004 * m)
				_wet_any = true
	if _active_fire <= 0:
		return
	var rain := is_raining()
	var wv := wind_vector()
	var ws := wind()
	var ignite_list: Array = []
	var count := 0
	for i in W * H:
		var f := fire[i]
		if f <= 0.0:
			continue
		count += 1
		var t := Vector2i(i % W, i / W)
		var m_spec: Dictionary = MATS[mat[i]]
		# Oxygen: a sealed smoky room smothers a fire; outdoors and broken walls feed it.
		var oxygen := clampf(1.0 - maxf(0.0, smoke[i] - 0.6) * 0.8, 0.35, 1.0)
		if roof[i] == 0:
			oxygen = 1.0 + ws * 0.4
		var grow := FIRE_GROW * oxygen - wet[i] * 0.6
		if rain and roof[i] == 0:
			grow -= 0.25
		if fuel[i] > 0.0:
			f = clampf(f + grow * m, 0.0, 1.0)
			fuel[i] = maxf(0.0, fuel[i] - f * m)
		else:
			f = maxf(0.0, f - 0.3 * m)
		smoke[i] = minf(SMOKE_MAX, smoke[i] + f * float(m_spec["smoke"]) * m)
		# Walls and openings burn through.
		if wall[i] == 1 or openings.has(t):
			damage_wall(t, f * 0.08 * m, "fire")
		if f <= 0.0:
			fire[i] = 0.0
			charred[i] = 1
			if fuel[i] <= 0.0 and wall[i] == 0 and mat[i] != M_RUBBLE:
				var was: String = map.objects.get(t, "")
				mat[i] = M_ASH
				if was != "":
					_emit("object_burned", {"tile": t, "object": was, "room": _room_label(t)}, "")
			continue
		fire[i] = f
		if f < 0.3:
			continue
		# Spread to neighbours; wind pushes it downwind outdoors.
		for off in N8:
			var n: Vector2i = t + off
			if not map.in_bounds(n):
				continue
			var j: int = map.idx(n)
			if fire[j] > 0.0 or fuel[j] <= 0.0:
				continue
			var flam: float = MATS[mat[j]]["flam"]
			if flam <= 0.0:
				continue
			var p := FIRE_SPREAD * f * flam * (1.0 - wet[j]) * m
			if off.x != 0 and off.y != 0:
				p *= 0.5
			if roof[i] == 0 or roof[j] == 0:
				var along := float(off.x * wv.x + off.y * wv.y)
				p *= 1.0 + ws * along * 1.5
			if rain and roof[j] == 0:
				p *= 0.3
			if rng.randf() < p:
				ignite_list.append(n)
		# Sparks jump downwind outdoors in a strong wind.
		if roof[i] == 0 and ws > 0.5 and rng.randf() < 0.01 * ws * m:
			ignite_list.append(t + wv * rng.randi_range(2, 3))
	_active_fire = count
	for n in ignite_list:
		if map.in_bounds(n) and fire[map.idx(n)] <= 0.0 and fuel[map.idx(n)] > 0.0 and MATS[mat[map.idx(n)]]["flam"] > 0.0:
			fire[map.idx(n)] = 0.12
			_active_fire += 1
			_emit("fire_spread", {"tile": n, "room": _room_label(n)}, "spread:%d" % region[map.idx(n)] if region[map.idx(n)] >= 0 else "spread:wall")
	if count > 0 and _active_fire <= 0:
		_emit("fire_out", {}, "")
	if count > 0:
		_check_ruin()


## A burned-down main hall (or most of the temple) ends the Season in Ruin (§1).
func _check_ruin() -> void:
	if ruin_called or rng.randf() > 0.1:
		return
	var hall_total := 0
	var hall_burnt := 0
	var all_total := 0
	var all_burnt := 0
	for i in W * H:
		var rid: String = map.room_ids[i]
		if rid == "courtyard" or wall[i] == 1:
			continue
		all_total += 1
		var burnt := charred[i] == 1 or fire[i] > 0.5
		if burnt:
			all_burnt += 1
		if rid == "buddha_hall":
			hall_total += 1
			if burnt:
				hall_burnt += 1
	var hall_gone := hall_total > 0 and float(hall_burnt) > float(hall_total) * 0.5
	var temple_gone := all_total > 0 and float(all_burnt) > float(all_total) * 0.4
	if not (hall_gone or temple_gone):
		return
	ruin_called = true
	var what := ("the " + _room_name("buddha_hall")) if hall_gone else "most of the temple"
	var cause_text := "Fire destroyed %s%s." % [what, (" (" + last_cause + ")") if last_cause != "" else ""]
	var blame := ""
	if last_culprit is Object and last_culprit.has_method("short_name"):
		blame = last_culprit.short_name()
	_emit("ruin", {"cause": cause_text, "blame": blame}, "")
	if sim != null and sim.has_method("end_season"):
		sim.log_event("[b]%s[/b]" % cause_text, true)
		sim.end_season("ruin", "fire", blame)   # the RUINS key, so the fire ending and scorched ruins follow


func _room_name(rid: String) -> String:
	return map.room_name(rid) if map.has_method("room_name") else rid


# ---------------------------------------------------------------- smoke

var _smoke_next := PackedFloat32Array()

func _step_smoke(m: float) -> void:
	var n := W * H
	if smoke.count(0.0) == n:
		_smoke_total = 0.0
		return
	if _smoke_next.size() != n:
		_smoke_next.resize(n)
	# Only simulate tiles that have smoke and their open neighbours.
	if _mark.size() != n:
		_mark.resize(n)
	_mark.fill(0)
	var act := PackedInt32Array()
	var total := 0.0
	for i in n:
		var sv := smoke[i]
		if sv <= 0.0:
			continue
		total += sv
		if _mark[i] == 0:
			_mark[i] = 1
			act.append(i)
		var j := i - 1
		if j >= 0 and _mark[j] == 0 and air[j] > 0.0:
			_mark[j] = 1
			act.append(j)
		j = i + 1
		if j < n and _mark[j] == 0 and air[j] > 0.0:
			_mark[j] = 1
			act.append(j)
		j = i - W
		if j >= 0 and _mark[j] == 0 and air[j] > 0.0:
			_mark[j] = 1
			act.append(j)
		j = i + W
		if j < n and _mark[j] == 0 and air[j] > 0.0:
			_mark[j] = 1
			act.append(j)
	_smoke_total = total
	if total < 0.0005:
		if total > 0.0:
			smoke.fill(0.0)
		return
	var ws := wind()
	# Venting capacity of each region: chimneys draw, smoke holes vent, roof holes clear.
	var vent_rate := {}
	for v in vents:
		if v.get("open", true):
			var r := region[map.idx(v["tile"])]
			if r >= 0:
				vent_rate[r] = float(vent_rate.get(r, 0.0)) + float(v["rate"])
	for c in chimneys:
		var s: Dictionary = sources[c["source"]]
		var r2 := region[map.idx(s["tile"])]
		if r2 >= 0:
			vent_rate[r2] = float(vent_rate.get(r2, 0.0)) + 0.04 * maxf(0.0, flue_draw(c))
	# Cross-draught: an open door or window to the outdoors pulls smoke out of the whole room.
	for o in openings.values():
		if not is_open(o):
			continue
		var sides: Array = o["sides"]
		var to_out := false
		for sd in sides:
			if sd == OUTSIDE or (sd >= 0 and regions[sd]["outdoor"]):
				to_out = true
		if to_out:
			for sd in sides:
				if sd >= 0 and not regions[sd]["outdoor"]:
					vent_rate[sd] = float(vent_rate.get(sd, 0.0)) + 0.06 * opening_air(o)
	var k := SMOKE_DIFFUSE * minf(m, 1.0)
	var out_clear := exp(-SMOKE_OUTDOOR_CLEAR * (0.5 + ws) * m)
	var keep := PackedFloat32Array()
	keep.resize(regions.size())
	for r4 in regions:
		var vr4: float = SMOKE_CRACK_LEAK + float(vent_rate.get(r4["id"], 0.0)) / maxf(1.0, float(r4["count"])) * 6.0
		keep[r4["id"]] = exp(-vr4 * m)
	var crack_keep := exp(-SMOKE_CRACK_LEAK * m)
	for i in act:
		var s0 := smoke[i]
		var ai := air[i]
		var x := i % W
		var flow := 0.0
		if x > 0:
			flow += minf(ai, air[i - 1]) * (smoke[i - 1] - s0)
		if x < W - 1:
			flow += minf(ai, air[i + 1]) * (smoke[i + 1] - s0)
		if i >= W:
			flow += minf(ai, air[i - W]) * (smoke[i - W] - s0)
		if i < n - W:
			flow += minf(ai, air[i + W]) * (smoke[i + W] - s0)
		var s1 := s0 + k * flow
		if s1 > 0.003:
			if roof[i] == 0:
				s1 *= out_clear
			else:
				var r3 := region[i]
				s1 *= keep[r3] if r3 >= 0 else crack_keep
			_smoke_next[i] = minf(s1, SMOKE_MAX)
		else:
			_smoke_next[i] = 0.0
	for i in act:
		smoke[i] = _smoke_next[i]


# ---------------------------------------------------------------- temperature

func _step_temperature(m: float, people: Array) -> void:
	var t_out := outdoor_temp()
	for r in regions:
		r["heat_in"] = 0.0
		r["people"] = 0
		r["fire_tiles"] = 0
	for s in sources:
		if s["lit"]:
			var r := region[map.idx(s["tile"])]
			if r >= 0:
				regions[r]["heat_in"] = float(regions[r]["heat_in"]) + float(s["heat"])
	if _active_fire > 0:
		for i in W * H:
			if fire[i] > 0.0:
				var reg := region[i]
				if reg < 0:
					for sd in _sides_of(Vector2i(i % W, i / W)):
						if sd >= 0:
							reg = sd
							break
				if reg >= 0:
					# The open air carries a fire's heat away: only those close to the flames feel it
					# (temp_at). Warming the whole courtyard cooked people at the far end of the temple.
					if not (regions[reg]["outdoor"] and bool(_prop(sim, "fire_buckets_enabled", false))):
						regions[reg]["heat_in"] = float(regions[reg]["heat_in"]) + FIRE_HEAT * fire[i]
					regions[reg]["fire_tiles"] = int(regions[reg]["fire_tiles"]) + 1
	for p in people:
		var pt = p.get("tile")
		if pt is Vector2i and map.in_bounds(pt):
			var r := region[map.idx(pt)]
			if r >= 0:
				regions[r]["people"] = int(regions[r]["people"]) + 1
				regions[r]["heat_in"] = float(regions[r]["heat_in"]) + BODY_HEAT
	# Heat flow: Q into each room from links (walls, openings), roof and its own sources.
	var dq := {}
	for r in regions:
		var rid: int = r["id"]
		if r["outdoor"]:
			continue
		var q: float = r["heat_in"]
		q -= (float(r["roofed"]) * ROOF_HEAT_LEAK + float(r["holes"]) * HOLE_HEAT_LEAK) * (float(r["temp"]) - t_out)
		dq[rid] = float(dq.get(rid, 0.0)) + q
	for l in heat_links:
		_exchange(dq, l["a"], l["b"], l["k"], t_out)
	for o in openings.values():
		var sides: Array = o["sides"]
		if sides.size() >= 2:
			_exchange(dq, sides[0], sides[1], opening_heat(o), t_out)
	for r in regions:
		if r["outdoor"]:
			# Outdoors follows the weather, a little warmed by a big fire.
			r["temp"] = t_out + minf(15.0, float(r["heat_in"]) / maxf(1.0, float(r["count"])) * 30.0)
			continue
		var cap := float(r["count"]) * ROOM_HEAT_CAPACITY
		var d: float = float(dq.get(r["id"], 0.0)) / cap * m
		r["temp"] = clampf(float(r["temp"]) + clampf(d, -20.0, 20.0), -40.0, 400.0)


func _region_temp(rid: int, t_out: float) -> float:
	if rid < 0:
		return t_out
	return float(regions[rid]["temp"])


func _exchange(dq: Dictionary, a: int, b: int, k: float, t_out: float) -> void:
	var ta := _region_temp(a, t_out)
	var tb := _region_temp(b, t_out)
	var flow := k * (tb - ta)
	if a >= 0 and not regions[a]["outdoor"]:
		dq[a] = float(dq.get(a, 0.0)) + flow
	if b >= 0 and not regions[b]["outdoor"]:
		dq[b] = float(dq.get(b, 0.0)) - flow


func temp_at(t: Vector2i) -> float:
	var r := region_at(t)
	if r.is_empty():
		return outdoor_temp()
	var base: float = r["temp"]
	# Standing in or beside flames is far hotter than the room.
	if map.in_bounds(t):
		var near := 0.0
		for off in N8:
			var n: Vector2i = t + off
			if map.in_bounds(n):
				near = maxf(near, fire[map.idx(n)] * 0.5)
		near = maxf(near, fire[map.idx(t)])
		base += near * 60.0
	return base


func smoke_at(t: Vector2i) -> float:
	return smoke[map.idx(t)] if map.in_bounds(t) else 0.0


func smoke_level(s: float) -> String:
	if s >= SMOKE_CHOKING:
		return "choking"
	if s >= SMOKE_THICK:
		return "thick"
	if s >= SMOKE_HAZE:
		return "haze"
	return ""


# ================================================================ people

func _prop(o, name: String, default = null):
	if o == null:
		return default
	var v = o.get(name)
	return default if v == null else v


const CLOTHING := {
	"summer_robe": [3.0, 3.0], "robe": [-4.0, 0.0], "padded_robe": [-8.0, -4.0],
	"rain_cape": [-2.0, -1.0], "fur_vest": [-10.0, -3.0], "straw_hat": [0.0, 3.0],
}

## Comfortable temperature range for a person, shifted by clothing, traits and cultivation.
func comfort_range(p) -> Array:
	var lo: float = COMFORT[0]
	var hi: float = COMFORT[1]
	var cl = _prop(p, "clothing", "robe")
	if CLOTHING.has(cl):
		lo += CLOTHING[cl][0]
		hi += CLOTHING[cl][1]
	lo -= float(_prop(p, "cold_tolerance", 0.0))
	hi += float(_prop(p, "heat_tolerance", 0.0))
	var w := float(_prop(p, "warmth", 0.0))   # ginger soup, hot tea, wine: temporary
	lo -= w
	return [lo, hi]


func _stage(beyond: float) -> int:
	var s := 0
	for j in STAGE_STEPS.size():
		if beyond > STAGE_STEPS[j]:
			s = j + 1
	return s


func _hurt(p, kind: String, amount: float, cause: String) -> void:
	if amount <= 0.0 or not ("wounds" in p):
		return
	var w: Dictionary = p.wounds
	w[kind] = float(w.get(kind, 0.0)) + amount
	if p.has_method("health") and p.health() <= 0.0 and not bool(_prop(p, "down", false)):
		if p.has_method("take_hit"):
			p.take_hit(kind, 0.0)
		_emit("person_overcome", {"person": p, "cause": cause, "tile": p.get("tile")}, "")


## Smoke, fire and temperature effects on people (call once per sim step).
func apply_to_people(people: Array, m: float) -> void:
	for p in people:
		var t = p.get("tile")
		if not (t is Vector2i) or not map.in_bounds(t):
			continue
		var pid = p.get("id")
		var st := {"smoke": "", "temp": 0.0, "stage": 0, "cold": false, "hot": false, "on_fire": false, "text": ""}
		var down := bool(_prop(p, "down", false))
		# --- smoke: it pools from the ceiling down, so crouching and wet cloth help.
		var s := smoke[map.idx(t)]
		if bool(_prop(p, "crouching", false)) or down:
			s = maxf(0.0, s - 0.3) * (1.2 if s > SMOKE_CHOKING else 1.0)
		if bool(_prop(p, "wet_cloth", false)):
			s *= 0.35
		var lvl := smoke_level(s)
		st["smoke"] = lvl
		match lvl:
			"haze":
				_mood(p, -0.0006 * m)
			"thick":
				_mood(p, -0.0015 * m)
				_tire(p, 0.004 * m)
				_hurt(p, "internal", 0.003 * m, "smoke")
			"choking":
				_mood(p, -0.003 * m)
				_tire(p, 0.01 * m)
				_hurt(p, "internal", 0.022 * m, "smoke")
		# --- fire
		var f := fire[map.idx(t)]
		if f > 0.0:
			st["on_fire"] = true
			_hurt(p, "burn", 0.06 * f * m, "fire")
		else:
			var near := 0.0
			for off in N8:
				var n: Vector2i = t + off
				if map.in_bounds(n):
					near = maxf(near, fire[map.idx(n)])
			if near > 0.6:
				_hurt(p, "burn", 0.008 * near * m, "fire")
		# --- temperature
		var temp := temp_at(t)
		st["temp"] = temp
		var cr := comfort_range(p)
		var beyond := 0.0
		if temp < float(cr[0]):
			beyond = float(cr[0]) - temp
			st["cold"] = true
		elif temp > float(cr[1]):
			beyond = temp - float(cr[1])
			st["hot"] = true
		var stage := _stage(beyond) if beyond > 0.0 else 0
		st["stage"] = stage
		if stage > 0:
			_mood(p, -0.00012 * stage * m)
			if stage >= 2:
				# Ordinary cold slows recovery in bed. Dangerous exposure can still overwhelm it.
				var sheltered_sleep: bool = bool(_prop(sim, "temple_resilience_enabled", false)) \
					and st["cold"] and stage == 2 and bool(_prop(p, "asleep", false)) and roof[map.idx(t)] != 0
				_tire(p, (0.002 if sheltered_sleep else 0.002 * stage) * m)
			if st["cold"]:
				var chill: float = [0.0, 0.0, 0.0004, 0.002, 0.008][stage]   # robed monks shiver for days before they drop
				_hurt(p, "chill", chill * m, "cold")
			else:
				var heat: float = [0.0, 0.0, 0.0, 0.006, 0.025][stage]
				_hurt(p, "internal", heat * m, "heat")
		var bits: Array = []
		if lvl != "":
			bits.append({"haze": "Hazy air", "thick": "Thick smoke", "choking": "Choking smoke"}[lvl])
		if st["on_fire"]:
			bits.append("In the flames!")
		if stage > 0:
			bits.append("%s %s" % [STAGE_NAMES[stage], "cold" if st["cold"] else "heat"])
		st["text"] = ", ".join(PackedStringArray(bits))
		if pid != null:
			status[pid] = st


func _mood(p, delta: float) -> void:
	if "mood" in p:
		p.mood = clampf(float(p.mood) + delta, -1.0, 1.0)


func _tire(p, amount: float) -> void:
	if "stamina" in p:
		p.stamina = maxf(0.0, float(p.stamina) - amount)
	elif "energy" in p:
		p.energy = maxf(0.0, float(p.energy) - amount)


func seeks_warmth(p) -> bool:
	if sim.combat.beast_active():
		return false
	if p.goal_key == "warm_up" and _safe_rest_tile(p.tile):
		if p.activity == "nap":
			return p.energy < 0.6
		if p.activity != "" or not p.path.is_empty() or not p.plan.is_empty():
			return true
	var cold: float = float(comfort_range(p)[0]) - temp_at(p.tile)
	if cold <= 5.0 or (p.energy > 0.25 and cold <= 12.0):
		return false
	if _can_warm_up_in_padding(p):
		return true
	for src in sources:
		if _warming_source(p, src):
			return true
	return false


func _safe_rest_tile(t: Vector2i) -> bool:
	return smoke_at(t) < SMOKE_HAZE and not _fire_within(t, 2)


func _warming_source(p, src: Dictionary) -> bool:
	var t: Vector2i = src["tile"]
	if not _safe_rest_tile(t):
		return false
	if src["lit"]:
		return src["heat"] > 0.0 and temp_at(t) >= temp_at(p.tile) + 3.0
	return src["type"] == "brazier" and map.room_at(t) == p.dorm \
		and sim.kitchen.split_wood >= 1.0 and temp_at(t) < float(comfort_range(p)[0])


## Worth walking to bed for: a padded robe that can actually be put on. Without this check a dirty
## spare sent cold people to their chest every two minutes, day and night, so they never slept.
func _can_warm_up_in_padding(p) -> bool:
	if p.clothing != "robe" or not map.walkable(p.bed_tile) or not _safe_rest_tile(p.bed_tile):
		return false
	return not sim.calmer_season_enabled or sim.wardrobe.has_clean(p, "padded_robe")


func warming_plan(p) -> Array:
	if _can_warm_up_in_padding(p):
		if p.tile == p.bed_tile or not map.find_path(p.tile, p.bed_tile).is_empty():
			return [{"walk": p.bed_tile, "text": "Fetching a padded robe"},
				{"act": "change_robe", "mins": 2.0, "text": "Putting on a padded robe", "done": p.change_robe.bind(true)}]
	var nearest := 10000
	var best := {}
	var stand := Vector2i(-1, -1)
	for src in sources:
		if not _warming_source(p, src):
			continue
		var t: Vector2i = stand_tile_for(src["tile"])
		if t.x < 0 or not _safe_rest_tile(t):
			continue
		if src["lit"] and temp_at(t) < temp_at(p.tile) + 3.0:
			continue
		var route: Array = map.find_path(p.tile, t)
		if (p.tile != t and route.is_empty()) or route.size() >= nearest:
			continue
		nearest = route.size()
		best = src
		stand = t
	if best.is_empty():
		return []
	var plan: Array = [{"walk": stand, "text": "Looking for a warmer spot"}]
	if not best["lit"]:
		plan.append({"act": "tend_brazier", "mins": 2.0, "text": "Lighting the dormitory brazier",
			"done": tend_brazier.bind(p, best)})
	plan.append({"act": "nap", "mins": 30.0, "text": "Resting near the heat"})
	return plan


func tend_brazier(p, src: Dictionary) -> bool:
	if not bool(_prop(sim, "temple_resilience_enabled", false)) or src.is_empty() or src["type"] != "brazier" or src["lit"]:
		return false
	var t: Vector2i = src["tile"]
	if (p.tile - t).length_squared() > 4 or not _safe_rest_tile(p.tile) or not _safe_rest_tile(t):
		return false
	if sim.kitchen.split_wood < 1.0:
		return false
	sim.kitchen.take_firewood(1.0)
	set_lit(src, true, 90.0)
	sim.log_event("%s lights the brazier in the %s." % [sim.link(p), _room_label(t)], true)
	return true


func status_text(p) -> String:
	var pid = p.get("id")
	if pid == null or not status.has(pid):
		return ""
	var st: Dictionary = status[pid]
	var s := "%d°C" % int(round(float(st["temp"])))
	if st["text"] != "":
		s += ", " + st["text"]
	return s


# ================================================================ jobs and reactions

func _add_job(type: String, t: Vector2i, priority: float, text: String, extra := {}) -> Dictionary:
	if type == "repair" and _structures() != null:
		return {}   # builders' repair jobs belong to the construction system
	for j in jobs:
		if j["type"] == type and j["tile"] == t:
			j["priority"] = priority
			return j
	_job_seq += 1
	var job := {"id": _job_seq, "type": type, "tile": t, "stand": stand_tile_for(t), "priority": priority,
		"text": text, "claimed_by": -1, "room": _room_label(t)}
	job.merge(extra)
	jobs.append(job)
	return job


func _finish_jobs_at(t: Vector2i, type: String) -> void:
	jobs = jobs.filter(func(j): return not (j["tile"] == t and j["type"] == type))


func job_by_id(id: int) -> Dictionary:
	for j in jobs:
		if j["id"] == id:
			return j
	return {}


## A walkable tile next to t (not burning), for someone to stand on while working on it.
func stand_tile_for(t: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_s := INF
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := t + Vector2i(dx, dy)
				if not map.walkable(n):
					continue
				var s := fire[map.idx(n)] * 10.0 + smoke[map.idx(n)] + absi(dx) + absi(dy)
				if s < best_s:
					best_s = s
					best = n
		if best.x >= 0:
			return best
	return best


func _update_jobs() -> void:
	# Fire: one job per burning tile cluster (the burning tile nearest someone's reach).
	jobs = jobs.filter(func(j): return j["type"] != "fight_fire" or is_burning(j["tile"]))
	if _active_fire > 0:
		var per_region := {}
		for i in W * H:
			if fire[i] <= 0.0:
				continue
			var t := Vector2i(i % W, i / W)
			var key := region[i]
			if per_region.has(key) and int(per_region[key]) >= 3:
				continue
			per_region[key] = int(per_region.get(key, 0)) + 1
			var j := _add_job("fight_fire", t, 1.0 + fire[i] * 0.2, "Put out the fire in the %s" % _room_label(t))
			j["stand"] = stand_tile_for(t)
	# Smoky rooms with no fire: someone should open the windows.
	jobs = jobs.filter(func(j): return j["type"] != "vent_room" or float(regions[j["region"]]["smoke_avg"]) > SMOKE_HAZE if j.has("region") and j["region"] < regions.size() else j["type"] != "vent_room")
	for r in regions:
		if r["outdoor"]:
			continue
		var sum := 0.0
		for i in r["tiles"]:
			sum += smoke[i]
		r["smoke_avg"] = sum / maxf(1.0, float(r["count"]))
		if float(r["smoke_avg"]) > SMOKE_THICK * 0.6:
			var t2 := Vector2i(int(r["tiles"][0]) % W, int(r["tiles"][0]) / W)
			var doors: Array = openings.values().filter(func(o): return (o["sides"] as Array).has(r["id"]))
			if not doors.is_empty():
				t2 = doors[0]["tile"]
			_add_job("vent_room", t2, 0.85, "Open up the smoky %s" % _room_label(t2), {"region": r["id"]})
			_emit("smoke_thick", {"room": _room_label(t2), "region": r["id"], "density": r["smoke_avg"]}, "smoke:%d" % r["id"])
	for c in chimneys_needing_sweep():
		_add_job("sweep_chimney", c["tile"], 0.6 if c["blocked"] == "" else 0.8,
			"Sweep the %s chimney" % _room_label(c["tile"]), {"chimney": c["id"]})


## The most fitting environment job for a person, scored for a utility AI:
## {key, score, job} or {} if none. The brave fight fire; builders repair;
## diligent people sweep and vent; everyone near a fire or in thick smoke flees.
func suggest_for(p) -> Dictionary:
	var t = p.get("tile")
	if not (t is Vector2i):
		return {}
	var traits = _prop(p, "traits", {})
	var courage := float(traits.get("courage", 0.5)) if traits is Dictionary else 0.5
	var diligence := float(traits.get("diligence", 0.5)) if traits is Dictionary else 0.5
	var hp := float(p.health()) if p.has_method("health") else 1.0
	var role := str(_prop(p, "role", ""))
	var hall := str(_prop(p, "hall", ""))
	var builder := role in ["builder", "works", "carpenter"] or hall.find("Works") >= 0
	var asleep := bool(_prop(p, "asleep", false))
	var here := smoke[map.idx(t)]
	var best := {}
	# Danger first: smoke or fire where you are.
	var danger := here >= SMOKE_THICK or _fire_within(t, 2)
	if danger:
		# Sleepers may not notice: the quiet killer of a blocked flue (§4).
		if not asleep or rng.randf() < (0.6 if here >= SMOKE_CHOKING else 0.3):
			best = {"key": "env_flee", "score": 1.25, "job": {}}
	for j in jobs:
		if int(j["claimed_by"]) >= 0 and j["claimed_by"] != p.get("id"):
			if j["type"] != "fight_fire":   # many hands for a bucket line
				continue
		var jt: Vector2i = j["tile"]
		var dist := absi(jt.x - t.x) + absi(jt.y - t.y)
		var near := clampf(1.0 - float(dist) / 60.0, 0.0, 1.0) * 0.1
		var score := -1.0
		match j["type"]:
			"fight_fire":
				var brave := 0.6 * courage + 0.25 * hp + (0.2 if role == "prior" else 0.0) + (0.15 if builder else 0.0)
				if brave >= 0.5 and hp > 0.4 and not asleep and (sim == null or fire_alerted.has(p.get("id"))) and (sim == null or fire_stand(p,j).x >= 0):
					score = 1.1 + near + (brave - 0.5) * 0.2
			"repair":
				if (builder or diligence > 0.75) and _active_fire == 0 and not asleep:
					score = 0.5 + (0.3 if builder else 0.0) + near
			"sweep_chimney":
				if (builder or role == "incense" or role == "cook" or diligence > 0.8) and not asleep:
					score = 0.45 + (0.25 if builder else 0.0) + near
			"vent_room":
				if not asleep and hp > 0.3 and _active_fire == 0:
					score = 0.9 + 0.1 * courage + near
		if score > float(best.get("score", -1.0)):
			best = {"key": "env:%d" % j["id"], "score": score, "job": j}
	return best


## Fire awareness travels from witnesses to nearby people, not from the global job list.
func _update_fire_alarm(people: Array) -> void:
	if _active_fire <= 0:
		fire_alerted.clear()
		_fire_alarm_announced = false
		_gong_rung = false
		return
	# A fire past a few tiles is more than word of mouth can keep up with: the gong rouses everyone.
	if not _gong_rung and _active_fire >= GONG_TILES and _fire_alarm_announced \
			and bool(_prop(sim, "fire_buckets_enabled", false)):
		_gong_rung = true
		sim.log_event("[color=#ff9050][b]The alarm gong sounds![/b][/color] Fire! Everyone up!",true)
		for p in people:
			if p.dead or p.gone or p.down:
				continue
			fire_alerted[p.id] = true
			if p.asleep:
				p.asleep = false
				p.activity_left = 0.0
			p.think_timer = 0.0
	for p in people:
		if p.dead or p.gone or p.down or p.asleep or fire_alerted.has(p.id):
			continue
		# The job list samples burning tiles per region. Witnesses see actual
		# flames, including a new front that has no assigned job yet.
		var seen := Vector2i(-1,-1)
		for y in range(maxi(0,p.tile.y-7),mini(H,p.tile.y+8)):
			for x in range(maxi(0,p.tile.x-7),mini(W,p.tile.x+8)):
				if fire[y*W+x] <= 0.0:
					continue
				var t := Vector2i(x,y)
				if p.tile.distance_squared_to(t) <= 49 and map.in_view(p.tile,t):
					seen = t
					break
			if seen.x >= 0:
				break
		if seen.x >= 0:
			fire_alerted[p.id] = true
			p.think_timer = 0.0
			if not _fire_alarm_announced:
				_fire_alarm_announced = true
				p.say("Fire! Tell everyone!")
				sim.log_event("%s raises the alarm: fire in the %s." % [sim.link(p),_room_label(seen)],true)
	var warned := []
	for p in people:
		if p.dead or p.gone or p.down or fire_alerted.has(p.id):
			continue
		for q in people:
			if q.dead or q.gone or q.down or not fire_alerted.has(q.id):
				continue
			if p.tile.distance_to(q.tile) <= 6.0 and map.in_view(p.tile,q.tile):
				warned.append(p)
				break
	for p in warned:
		fire_alerted[p.id] = true
		if p.asleep:
			p.asleep = false
			p.activity_left = 0.0
		p.think_timer = 0.0


func reachable_clear(from: Vector2i, to: Vector2i) -> bool:
	if to.x < 0 or not map.walkable(to) or is_burning(to):
		return false
	if from == to:
		return true
	var path: Array = map.find_path(from,to)
	return not path.is_empty() and not path.any(func(t): return is_burning(t))


## Steps to pick up a bucket. A nearer one that is behind the flames does not count.
func fetch_bucket(p) -> Array:
	if not bool(_prop(sim, "fire_buckets_enabled", false)):
		return sim.gear.plan_fetch(p,"bucket")
	return sim.gear.plan_fetch(p,"bucket",func(t): return reachable_clear(p.tile,t) and reachable_clear(t,map.WELL_SIDE))


## The tile to throw at: the one intended if it can still be hit from here, else the closest flame that can.
func flame_near(p, target: Vector2i) -> Vector2i:
	if not bool(_prop(sim, "fire_buckets_enabled", false)) or (is_burning(target) and in_throw(p.tile,target)):
		return target
	var best := target
	var best_d := INF
	for t in burning_tiles():
		var d2: float = p.tile.distance_squared_to(t)
		if d2 < best_d and in_throw(p.tile,t):
			best_d = d2
			best = t
	return best


## The closest flame a carrier can get a throw at, or (-1, -1).
func flame_for(p) -> Vector2i:
	var flames: Array = burning_tiles()
	flames.sort_custom(func(a,b): return p.tile.distance_squared_to(a) < p.tile.distance_squared_to(b))
	for t in flames.slice(0,16):
		if throw_spot(p.tile,t).x >= 0:
			return t
	return Vector2i(-1,-1)


func in_throw(from: Vector2i, target: Vector2i) -> bool:
	return from.distance_to(target) <= 4 and map.in_view(from,target)


# Resolve access to water once per responder decision, independent of the
# number of fire jobs. Never cache paths across minutes or map changes.
func _water_origin(p) -> Vector2i:
	var invalid := Vector2i(-1,-1)
	var well: Vector2i = map.WELL_SIDE
	if sim == null or sim.get("gear") == null:
		return well if reachable_clear(p.tile,well) else invalid
	var gear = sim.gear
	if gear.holding(p,"bucket"):
		if gear.hand_of(p).get("garden_water",0)>0:
			return p.tile
		return well if reachable_clear(p.tile,well) else invalid
	if gear.hand_of(p) != null or gear.offhand_of(p) != null:
		return invalid
	var fetch: Array = fetch_bucket(p)
	if fetch.is_empty():
		return invalid
	var tile: Vector2i = fetch[0].walk
	return well if reachable_clear(p.tile,tile) and reachable_clear(tile,well) else invalid


func throw_spot(from: Vector2i, target: Vector2i) -> Vector2i:
	if from.x<0 or not is_burning(target):
		return Vector2i(-1,-1)
	if from.distance_to(target)<=4 and not is_burning(from) and smoke_at(from)<SMOKE_THICK and map.in_view(from,target):
		return from
	# A generic repair spot can be across the fire or on the wrong side of a
	# wall. Try safe throwing positions from the carrier's side first.
	var options: Array[Vector2i] = []
	for y in range(target.y-4,target.y+5):
		for x in range(target.x-4,target.x+5):
			var spot := Vector2i(x,y)
			if spot.distance_squared_to(target)>16 or not map.walkable(spot) or is_burning(spot):
				continue
			if smoke_at(spot)<SMOKE_THICK and map.in_view(spot,target):
				options.append(spot)
	options.sort_custom(func(a,b): return from.distance_squared_to(a)<from.distance_squared_to(b))
	for spot in options:
		if reachable_clear(from,spot):
			return spot
	return Vector2i(-1,-1)


func fire_stand(p, job: Dictionary) -> Vector2i:
	return throw_spot(_water_origin(p),job.tile)


func pour_bucket(p, target: Vector2i, uid: int) -> bool:
	if p.dead or p.gone or p.is_down() or p.asleep or p.fight!=null or not is_burning(target):
		return false
	var h = sim.gear.hand_of(p)
	if h == null or h.kind!="bucket" or h.uid!=uid or h.get("garden_water",0)<=0:
		return false
	if p.tile.distance_to(target)>4 or not map.in_view(p.tile,target):
		return false
	var water: float = minf(3.0,h.garden_water)*0.2
	h.garden_water = 0
	douse(target,water)
	if not is_burning(target):
		_finish_jobs_at(target,"fight_fire")
	sim.gear._changed()
	sim.log_event("%s throws water on the fire in the %s." % [sim.link(p),_room_label(target)],true)
	return true


func emergency_goal(p) -> String:
	if _active_fire <= 0 or p.dead or p.gone or p.down:
		return ""
	# Somebody brave enough pulls a person who cannot walk away from the flames before running.
	if not is_burning(p.tile) and smoke_at(p.tile) < SMOKE_CHOKING:
		var pull: String = sim.outdoors.evacuation_goal(p)
		if pull != "":
			return pull
	var carries_water: bool = p.goal_key.begins_with("env:") and sim.gear.holding(p,"bucket") and sim.gear.hand_of(p).get("garden_water",0)>0
	if smoke_at(p.tile) >= SMOKE_THICK or is_burning(p.tile) or (_fire_within(p.tile,2) and not carries_water):
		return "env_flee"
	if not fire_alerted.has(p.id):
		return ""
	# A full bucket already on its way is never put down because one tile went out.
	if carries_water and not p.plan.is_empty() and bool(_prop(sim, "fire_buckets_enabled", false)):
		return p.goal_key
	# A responder already executing a safe water trip should finish it.
	if p.goal_key.begins_with("env:") and (p.activity != "" or not p.plan.is_empty() or not p.path.is_empty()):
		var current := job_by_id(int(p.goal_key.substr(4)))
		if current.get("type","") == "fight_fire":
			return p.goal_key
	var best: Dictionary = {}
	var best_dist := INF
	var brave: float = 0.6*p.tv("courage") + 0.25*p.health() + (0.2 if p.role == "prior" else 0.0) + (0.15 if "Works" in p.hall else 0.0)
	if brave >= 0.5 and p.health() > 0.4:
		var from := _water_origin(p)
		if from.x<0:
			return "env_wait_fire"
		for job in jobs:
			if job.type != "fight_fire" or not is_burning(job.tile):
				continue
			var distance: float = p.tile.distance_to(job.tile)
			if distance < best_dist and throw_spot(from,job.tile).x>=0:
				best_dist = distance
				best = job
	if not best.is_empty():
		return "env:%d" % best.id
	return "env_wait_fire"


func _fire_within(t: Vector2i, r: int) -> bool:
	if _active_fire <= 0:
		return false
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var n := t + Vector2i(dx, dy)
			if map.in_bounds(n) and fire[map.idx(n)] > 0.2:
				return true
	return false


## A nearby tile that is outdoors (or at least clear), away from fire, to flee to.
func safe_tile_near(t: Vector2i, through_fire := false) -> Vector2i:
	# Increasing Manhattan rings give a lower bound on the score of every
	# unvisited tile. Keep the old row-major tie break and outdoor preference.
	var best := Vector2i(-1,-1)
	var best_s := INF
	for radius in range(W+H):
		if radius>best_s:
			break
		for dy in range(-radius,radius+1):
			var span := radius-absi(dy)
			for dx in ([0] if span==0 else [-span,span]):
				var n := t + Vector2i(dx,dy)
				if not map.in_bounds(n) or not map.walkable(n):
					continue
				var i: int = map.idx(n)
				var score := float(radius) + (0.0 if roof[i]==0 else 8.0)
				if score>best_s or (score==best_s and i>=map.idx(best)):
					continue
				if smoke[i]<=SMOKE_HAZE and not _fire_within(n,3) \
						and (reachable_clear(t,n) if not through_fire else not map.find_path(t,n).is_empty()):
					best_s = score
					best = n
	return best


func claim_job(job_id: int, who_id: int) -> void:
	var j := job_by_id(job_id)
	if not j.is_empty():
		j["claimed_by"] = who_id


func release_job(job_id: int, who_id: int) -> void:
	var j := job_by_id(job_id)
	if not j.is_empty() and j["claimed_by"] == who_id:
		j["claimed_by"] = -1


## Do one unit of work on a job (called when an NPC's work step finishes).
## Returns true if the job is finished.
func work_job(job_id: int, who = null) -> bool:
	var j := job_by_id(job_id)
	if j.is_empty():
		return true
	var t: Vector2i = j["tile"]
	match j["type"]:
		"fight_fire":
			if sim != null and sim.get("gear") != null:
				if who==null or not sim.gear.holding(who,"bucket"):
					return false
				return pour_bucket(who,t,sim.gear.hand_of(who).uid) and not is_burning(t)
			douse(t, 0.6)
			if not is_burning(t):
				_finish_jobs_at(t, "fight_fire")
				return true
		"repair":
			if repair_wall(t, 0.35, who):
				return true
		"sweep_chimney":
			sweep_chimney(int(j["chimney"]), 1.0)
			return true
		"vent_room":
			vent_room(int(j["region"]), 90.0)
			_finish_jobs_at(t, "vent_room")
			_emit("room_vented", {"room": _room_label(t), "by": who}, "")
			return true
	return false


# ================================================================ events and labels

func _emit(kind: String, data: Dictionary, cooldown_key: String, cooldown := 30.0) -> void:
	if cooldown_key != "":
		if total_minutes < float(_event_cooldown.get(cooldown_key, -INF)):
			return
		_event_cooldown[cooldown_key] = total_minutes + cooldown
	emit_signal("env_event", kind, data)


func _room_label(t: Vector2i) -> String:
	if not map.in_bounds(t):
		return "temple"
	var rid: String = map.room_ids[map.idx(t)]
	if map.has_method("room_name"):
		return map.room_name(rid)
	return rid


## Inspect-panel text for a tile.
func describe_tile(t: Vector2i) -> String:
	if not map.in_bounds(t):
		return ""
	var i: int = map.idx(t)
	var bits: Array = []
	var r := region_at(t)
	if not r.is_empty():
		bits.append("Air %d°C%s" % [int(round(float(r["temp"]))), " (outdoors)" if r["outdoor"] else ""])
	if smoke[i] > 0.02:
		bits.append("Smoke %d%%%s" % [int(smoke[i] * 100.0), (" (" + smoke_level(smoke[i]) + ")") if smoke_level(smoke[i]) != "" else ""])
	if fire[i] > 0.0:
		bits.append("[color=orange]ON FIRE[/color] (%s, %d%%)" % [MATS[mat[i]]["name"], int(fire[i] * 100.0)])
	elif MATS[mat[i]]["flam"] > 0.0:
		bits.append("Burns: %s" % MATS[mat[i]]["name"])
	if wet[i] > 0.05:
		bits.append("Wet")
	if openings.has(t):
		var o: Dictionary = openings[t]
		bits.append("%s, %s" % [o["type"].capitalize(), "broken" if o["broken"] else ("open" if is_open(o) else "closed")])
	elif wall[i] == 1:
		bits.append("%s wall (%d%%)" % [MATS[wall_mat[i]]["name"].capitalize(), int(100.0 * wall_hp[i] / maxf(0.01, MATS[wall_mat[i]]["wall_hp"]))])
	elif mat[i] == M_RUBBLE:
		bits.append("Rubble of a broken wall")
	for c in chimneys:
		if c["tile"] == t:
			bits.append("Chimney: soot %d%%%s" % [int(float(c["soot"]) * 100.0), (", blocked by " + c["blocked"]) if c["blocked"] != "" else ""])
	for s in sources:
		if s["tile"] == t:
			bits.append("%s (%s)" % [s["name"].capitalize(), "lit" if s["lit"] else "cold"])
	return "\n".join(PackedStringArray(bits))


func weather_text() -> String:
	return "%d°C %s" % [int(round(outdoor_temp())), weather.replace("_", " ") if _weather_node() == null else ""]


# ================================================================ drawing (placeholder art)

func _draw() -> void:
	if map == null:
		return
	var ts: float = map.TILE
	var flick := float(Time.get_ticks_msec() % 600) / 600.0
	for i in W * H:
		var c := charred[i]
		var f := fire[i]
		var mt := mat[i]
		if c == 0 and f <= 0.0 and mt != M_RUBBLE and wet[i] < 0.2:
			continue
		var p := Vector2(i % W, i / W) * ts
		var r := Rect2(p, Vector2(ts, ts))
		if mt == M_RUBBLE:
			draw_rect(r, Color(0.35, 0.3, 0.27))
			for k in 4:
				draw_circle(p + Vector2(6 + (k * 7) % 22, 8 + (k * 11) % 18), 3.5, Color(0.22, 0.17, 0.14))
		elif c == 1:
			draw_rect(r, Color(0.08, 0.06, 0.05, 0.6))
		if wet[i] >= 0.2 and f <= 0.0:
			draw_rect(r, Color(0.3, 0.45, 0.7, wet[i] * 0.25))
		if f > 0.0:
			var h := 0.5 + f * 0.5
			draw_rect(r, Color(1.0, 0.35, 0.05, 0.25 + f * 0.3))
			draw_circle(p + Vector2(ts * 0.5, ts * 0.62), ts * 0.32 * h, Color(1.0, 0.45, 0.08, 0.9))
			draw_circle(p + Vector2(ts * (0.4 + flick * 0.2), ts * 0.45), ts * 0.2 * h, Color(1.0, 0.8, 0.2, 0.9))
	# Openings: doors and windows that are open show as a gap; broken ones as splinters.
	for o in openings.values():
		var p2 := Vector2(o["tile"]) * ts
		var col := Color(0.62, 0.42, 0.22)
		if o["type"] == "window" or o["type"] == "screen":
			col = Color(0.92, 0.88, 0.75)
		if o["broken"]:
			draw_line(p2 + Vector2(4, 4), p2 + Vector2(ts - 4, ts - 4), Color(0.25, 0.15, 0.1), 3.0)
			draw_line(p2 + Vector2(ts - 4, 6), p2 + Vector2(8, ts - 6), Color(0.25, 0.15, 0.1), 3.0)
		elif o["type"] == "window" and map.kind[map.idx(o["tile"])] == map.WALL:
			draw_rect(Rect2(p2 + Vector2(6, 6), Vector2(ts - 12, ts - 12)), col if not is_open(o) else Color(0.15, 0.2, 0.3))
		elif o["type"] == "door" and not is_open(o):
			draw_rect(Rect2(p2 + Vector2(2, 2), Vector2(ts - 4, ts - 4)), Color(col, 0.55))
	for c2 in chimneys:
		var p3 := Vector2(c2["tile"]) * ts
		var sc := Color(0.4, 0.38, 0.36).lerp(Color(0.05, 0.05, 0.05), float(c2["soot"]))
		draw_rect(Rect2(p3 + Vector2(8, -6), Vector2(16, 14)), sc)
		if c2["blocked"] != "":
			draw_string(ThemeDB.fallback_font, p3 + Vector2(4, -8), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.3, 0.2))
	for s in sources:
		if s["lit"] and s["type"] == "brazier":
			var c3: Vector2 = Vector2(s["tile"]) * ts + Vector2(ts * 0.5, ts * 0.5)
			draw_circle(c3, 9, Color(0.3, 0.28, 0.26))
			draw_circle(c3, 5, Color(1.0, 0.5, 0.15, 0.6 + flick * 0.3))
		elif s["type"] == "brazier":
			draw_circle(Vector2(s["tile"]) * ts + Vector2(ts * 0.5, ts * 0.5), 9, Color(0.3, 0.28, 0.26))
	var show: bool = show_temps or (sim != null and bool(sim.get("all_seeing")))
	if show:
		var font := ThemeDB.fallback_font
		for r2 in regions:
			if r2["outdoor"] or int(r2["count"]) < 4:
				continue
			var first: int = r2["tiles"][int(r2["count"]) / 2]
			var pp := Vector2(first % W, first / W) * ts
			var tc: float = r2["temp"]
			var col2 := Color(0.6, 0.8, 1.0) if tc < 12.0 else (Color(1.0, 0.6, 0.4) if tc > 27.0 else Color(1, 1, 0.9))
			draw_string(font, pp, "%d°C" % int(round(tc)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col2)


## Smoke is drawn above people (it hides them: thieves love it).
class SmokeLayer extends Node2D:
	var env

	func _draw() -> void:
		if env == null or env._smoke_total < 0.0005:
			return
		var ts: float = env.map.TILE
		for i in env.W * env.H:
			var s: float = env.smoke[i]
			if s < 0.03:
				continue
			var p := Vector2(i % env.W, i / env.W) * ts
			var dark := clampf(s, 0.0, 1.0)
			var col := Color(0.55, 0.53, 0.5).lerp(Color(0.12, 0.11, 0.1), dark)
			col.a = clampf(s * 0.75, 0.05, 0.82)
			draw_rect(Rect2(p, Vector2(ts, ts)), col)
