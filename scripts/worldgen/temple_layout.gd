extends RefCounted
## Temple layout generator (systems-map.md §22, §30e; pantheon.md §4).
##
## Builds the temple grounds by rules, not noise: a central axis from the Mountain Gate up to
## the main hall, halls placed symmetrically off the axis, utility buildings tucked to the
## sides and front, the Scripture Pavilion and Abbot's quarters highest and most private.
## The god's domains decide which extra buildings exist; wealth and the god's taste decide how
## well the temple is protected from spirits (spirit wall, zigzag bridge, thresholds, door
## guardians), and a straight-line spirit analysis reports which rooms are exposed.
##
## generate(rng, opts) -> layout Dictionary that TempleMap.new(layout) builds from.
##   opts: {"weights": Pantheon.temple_weights(god), "wealth": 0..1, "god": god (optional)}
##
## The slice's simulation needs a few rooms and spots to exist, so every layout always has:
##   rooms buddha_hall, west_dorm, east_dorm (8 beds each, west first), refectory, woodshed,
##         prior_quarters (the Prior's own building, one bed -> prior_bed),
##         elders_court (a courtyard of cells for the other Elders, 4 beds -> elder_beds)
##   spots BOARD, BOARD_FRONT, BURNER, WELL, WELL_SIDE, PRIOR_SPOT, INCENSE_SPOT, COOK_SPOT,
##         REFECTORY_ENTRY, HIDE_SPOT, NAP_SPOT, GATE_INSIDE, DUEL_SPOT_A, DUEL_SPOT_B
## Extra rooms and outdoor areas are additions the rest of the game can pick up as it grows.

## Must match temple_map.gd.
const GROUND := 0
const FLOOR := 1
const WALL := 2
const SOLID := 3
const WATER := 4
const ROCK := 5   # the mountain outside the walls

const GRID_W := 60
const GRID_H := 60

## Extra buildings the god's domains can ask for. "outdoor" ones are areas without walls.
## wall: solid props placed along the inside walls. floor: walkable props scattered inside.
## centre: one solid prop in the middle.
const BUILDINGS := {
	"scripture_pavilion": {"name": "Scripture Pavilion", "floor": Color(0.42, 0.34, 0.30), "wall": ["shelf"], "centre": "desk", "high": true},
	"prior_quarters": {"name": "Prior's Quarters", "floor": Color(0.47, 0.33, 0.24), "wall": ["screen"], "centre": "desk", "high": true},
	"elders_court": {"name": "Elders' Court", "floor": Color(0.45, 0.34, 0.26), "high": true},
	"healing_hall": {"name": "Hall of Healing", "floor": Color(0.44, 0.40, 0.31), "wall": ["herb_shelf"], "floor_props": ["cot", "cot", "cot"], "pair": "discipline_hall"},
	"discipline_hall": {"name": "Hall of Discipline", "floor": Color(0.38, 0.28, 0.24), "wall": ["cane_rack", "bench"], "centre": "desk", "pair": "healing_hall"},
	"armoury": {"name": "Armoury", "floor": Color(0.36, 0.33, 0.31), "wall": ["weapon_rack"], "pair": "forge_court"},
	"forge_court": {"name": "Forge Court", "floor": Color(0.33, 0.29, 0.27), "wall": ["coal"], "centre": "forge", "floor_props": ["anvil"], "pair": "armoury"},
	"alchemy_chamber": {"name": "Alchemy Chamber", "floor": Color(0.38, 0.30, 0.34), "wall": ["jar_shelf"], "centre": "furnace"},
	"ancestor_hall": {"name": "Ancestor Hall", "floor": Color(0.32, 0.24, 0.22), "wall": ["tablet"], "floor_props": ["cushion"], "pair": "ossuary"},
	"ossuary": {"name": "Ossuary", "floor": Color(0.36, 0.35, 0.33), "wall": ["bone_niche"], "pair": "ancestor_hall"},
	"meditation_cells": {"name": "Meditation Cells", "floor": Color(0.40, 0.37, 0.33), "wall": ["screen"], "floor_props": ["cushion", "cushion", "cushion", "cushion"]},
	"guest_house": {"name": "Pilgrims' Guest House", "floor": Color(0.45, 0.36, 0.26), "floor_props": ["bed", "bed", "bed", "bed"], "wall": ["chest"], "pair": "gate_office"},
	"gate_office": {"name": "Gate Office", "floor": Color(0.43, 0.34, 0.26), "wall": ["ledger_shelf"], "centre": "desk", "pair": "guest_house"},
	"bathhouse": {"name": "Bathhouse", "floor": Color(0.40, 0.45, 0.45), "centre": "tub", "wall": ["bucket"]},
	"granary": {"name": "Granary", "floor": Color(0.46, 0.40, 0.28), "wall": ["rice_sack"]},
	"bell_tower": {"name": "Bell Tower", "floor": Color(0.40, 0.36, 0.32), "centre": "great_bell", "pair": "drum_tower", "small": true},
	"drum_tower": {"name": "Drum Tower", "floor": Color(0.40, 0.33, 0.30), "centre": "great_drum", "pair": "bell_tower", "small": true},
	"works_yard": {"name": "Hall of Works", "floor": Color(0.42, 0.36, 0.28), "wall": ["lumber", "tool_rack"]},
	"river_shrine": {"name": "Water Shrine", "floor": Color(0.36, 0.42, 0.42), "centre": "small_altar", "small": true},
	"herb_garden": {"name": "Herb Terraces", "outdoor": true, "floor_props": ["herb"]},
	"vegetable_terraces": {"name": "Vegetable Terraces", "outdoor": true, "floor_props": ["cabbage"]},
	"cemetery": {"name": "Temple Cemetery", "outdoor": true, "solid_props": ["grave"]},
	"grove": {"name": "Old Grove", "outdoor": true, "solid_props": ["tree"]},
	"star_terrace": {"name": "Star-Reading Terrace", "outdoor": true, "centre": "armillary", "floor_props": ["paving"]},
	"performance_terrace": {"name": "Performance Terrace", "outdoor": true, "floor_props": ["stage"]},
}
## Not buildings: these change features of the grounds instead.
const FEATURES := ["pond", "big_training_yard", "watch_post"]
const BASELINE := {"discipline_hall": 0.7, "healing_hall": 0.7, "scripture_pavilion": 0.6, "guest_house": 0.3,
	"herb_garden": 0.35, "grove": 0.3, "granary": 0.2, "meditation_cells": 0.2}

const SITES := {
	"peak": {"name": "a misty peak", "ground": Color(0.55, 0.55, 0.52), "rock": Color(0.30, 0.31, 0.33), "water": "a well cut deep into the rock"},
	"cliff": {"name": "a cliffside ledge", "ground": Color(0.53, 0.50, 0.45), "rock": Color(0.27, 0.25, 0.24), "water": "a spring dripping from the cliff"},
	"valley": {"name": "a green valley floor", "ground": Color(0.52, 0.55, 0.44), "rock": Color(0.24, 0.32, 0.22), "water": "a well"},
	"riverside": {"name": "a riverbank under the mountain", "ground": Color(0.54, 0.53, 0.46), "rock": Color(0.22, 0.30, 0.34), "water": "a stream channelled through the grounds"},
}
const PALETTES := {
	"red": Color(0.48, 0.14, 0.11), "gold": Color(0.50, 0.38, 0.12), "black": Color(0.14, 0.12, 0.12),
	"white": Color(0.62, 0.60, 0.56), "blue-green": Color(0.16, 0.34, 0.32), "jade": Color(0.20, 0.38, 0.26),
	"vermilion": Color(0.58, 0.20, 0.10), "indigo": Color(0.18, 0.18, 0.36), "ochre": Color(0.45, 0.32, 0.16),
	"silver": Color(0.42, 0.43, 0.46), "violet": Color(0.30, 0.18, 0.34), "grey": Color(0.30, 0.30, 0.30),
}


# ---------------------------------------------------------------- public

static func generate(rng: RandomNumberGenerator, opts: Dictionary = {}) -> Dictionary:
	for attempt in 6:
		var L := _try_generate(rng, opts)
		var problems := validate(L)
		if problems.is_empty():
			L["attempts"] = attempt + 1
			return L
		push_warning("temple layout attempt %d rejected: %s" % [attempt + 1, str(problems.slice(0, 3))])
	return {}   # caller falls back to the hand-made layout


## Every spot, door, bed, seat and cushion must be reachable from inside the gate.
static func validate(L: Dictionary) -> Array:
	var problems: Array = []
	var start: Vector2i = L["spots"]["GATE_INSIDE"]
	var seen := _flood(L, start)
	var must: Array = []
	for k in L["spots"].keys():
		if _kind(L, L["spots"][k]) != SOLID:   # the burner, board and well are things, not places
			must.append([k, L["spots"][k]])
	for id in L["rooms"].keys():
		for d in L["rooms"][id]["doors"]:
			must.append(["door of " + id, d])
	for b in L["beds"]:
		must.append(["bed", b["tile"]])
	for b in L["elder_beds"]:
		must.append(["elder bed", b["tile"]])
	if not L["prior_bed"].is_empty():
		must.append(["prior bed", L["prior_bed"]["tile"]])
	for s in L["seats"]:
		must.append(["seat", s])
	for c in L["cushions"]:
		must.append(["cushion", c])
	for t in L["training_spots"]:
		must.append(["training spot", t])
	for m in must:
		if not seen.has(m[1]):
			problems.append("%s at %s unreachable" % [m[0], str(m[1])])
	if L["beds"].size() < 16:
		problems.append("only %d beds" % L["beds"].size())
	if L["elder_beds"].size() < 4 or L["prior_bed"].is_empty():
		problems.append("Elders have no quarters")
	return problems


# ---------------------------------------------------------------- generation

static func _try_generate(rng: RandomNumberGenerator, opts: Dictionary) -> Dictionary:
	var weights: Dictionary = opts.get("weights", {})
	var wealth: float = opts.get("wealth", rng.randf())
	var build_w: Dictionary = BASELINE.duplicate()
	for k in weights.get("build", {}).keys():
		build_w[k] = float(build_w.get(k, 0.0)) + float(weights["build"][k]) * 1.5
	var w := 50 + 2 * rng.randi_range(0, 3)
	var n_mid := 1
	var demand := 0.0
	for k in build_w.keys():
		if BUILDINGS.has(k):
			demand += build_w[k]
	if demand > 6.0 or rng.randf() < 0.35:
		n_mid = 2
	var hb := 10 if rng.randf() < 0.6 else 11
	var y_main := 9
	var y_gap := y_main + hb
	var y_mid0 := y_gap + 1
	var mid_h := rng.randi_range(12, 13) if n_mid == 1 else 12
	var y_mid: Array = []
	for k in n_mid:
		y_mid.append(y_mid0 + k * mid_h + (0 if k == 0 else 1))
	var y_front := y_mid0 + n_mid * mid_h
	var h := y_front + 13
	var margin := rng.randi_range(2, 3)        # how far the side buildings sit from the outer wall
	var side_w := rng.randi_range(11, 13)          # width of the side buildings
	# The outline: each band of the grounds sits a few tiles in from the outer wall, so the
	# compound steps in and out along the mountain (funnel, bulge, zigzag...) instead of a box.
	var ins := {"back": 0, "main": 0, "mid": 0, "front": 0}
	if rng.randf() < 0.8:
		ins["back"] = rng.randi_range(0, maxi(0, mini(6, w / 2 - 7 - margin - side_w)))
		ins["main"] = rng.randi_range(0, 3)
		ins["mid"] = rng.randi_range(0, mini(3, side_w - 9))
		ins["front"] = rng.randi_range(0, 3)
	var ib: int = ins["back"]
	var im: int = ins["main"]
	var imid: int = ins["mid"]
	var i_front: int = ins["front"]
	var cx := w / 2
	var ax0 := cx - 1
	var ax1 := cx

	var site: String = _pick(rng, weights.get("site", {}), ["peak", "cliff", "valley", "riverside"][rng.randi_range(0, 3)])
	var colour: String = _pick(rng, weights.get("colour", {}), "red")

	# Feng shui protection level: wealth, a builder god, and luck.
	var protect := clampf(0.55 * wealth + float(weights.get("feng_shui", 0.0)) + rng.randf_range(-0.2, 0.25), 0.0, 1.0)
	var has_pond: bool = float(weights.get("build", {}).get("pond", 0.0)) > 0.0 or rng.randf() < 0.3
	var has_spirit_wall := protect >= 0.4
	var zigzag := protect >= 0.3
	var thresholds := protect >= 0.6
	var door_guardians := protect >= 0.72
	var dorm_doors_south := protect < 0.3
	var side_gate := protect < 0.3 and rng.randf() < 0.6
	var big_yard: bool = float(weights.get("build", {}).get("big_training_yard", 0.0)) > 0.0
	var watch_posts: bool = float(weights.get("build", {}).get("watch_post", 0.0)) > 0.0

	var L := {
		"w": w, "h": h, "cx": cx,
		"site": site, "site_name": SITES[site]["name"], "water_source": SITES[site]["water"],
		"wealth": wealth, "protection": protect,
		"kind": PackedInt32Array(), "room_ids": [], "objects": {},
		"rooms": {}, "areas": [], "labels": [],
		"beds": [], "seats": [], "seat_across": {}, "head_seats": [], "cushions": [], "training_spots": [],
		"spots": {}, "gates": [], "spirit_wall": [], "thresholds": thresholds, "door_guardians": door_guardians,
		"bridge": [], "bridge_kind": "", "secret_door": Vector2i(-1, -1), "array_nodes": [],
		"elder_beds": [], "prior_bed": {}, "paths": {}, "steps": [], "terraces": [],
		"palette": {
			"wall": PALETTES.get(colour, PALETTES["red"]).lerp(Color(0.24, 0.15, 0.12), 0.45),
			"accent": PALETTES.get(colour, PALETTES["red"]),
			"ground": SITES[site]["ground"],
			"rock": SITES[site]["rock"],
		},
		"colour": colour,
		"notes": [],
	}
	var n := GRID_W * GRID_H
	L["kind"].resize(n)
	L["room_ids"].resize(n)
	for i in n:
		var x := i % GRID_W
		var y := i / GRID_W
		L["kind"][i] = GROUND if x < w and y < h else ROCK
		L["room_ids"][i] = "courtyard" if x < w and y < h else "outside"
	for x in w:
		_put(L, Vector2i(x, 0), WALL)
		_put(L, Vector2i(x, h - 1), WALL)
	for y in h:
		_put(L, Vector2i(0, y), WALL)
		_put(L, Vector2i(w - 1, y), WALL)

	# ---- main band: the god's hall on the axis, dormitories either side.
	var hw := 14 if rng.randf() < 0.6 else 16
	var hall := Rect2i(cx - hw / 2, y_main, hw, hb)
	var hall_doors := [Vector2i(ax0, hall.end.y - 1), Vector2i(ax1, hall.end.y - 1)]
	_room(L, "buddha_hall", "Hall of the Great Buddha", hall, hall_doors, Color(0.46, 0.31, 0.22), {"building": "main_hall"})
	_solid(L, "statue", [Vector2i(ax0, y_main + 1), Vector2i(ax1, y_main + 1)])
	_solid(L, "altar", [Vector2i(ax0, y_main + 2), Vector2i(ax1, y_main + 2)])
	L["spots"]["PRIOR_SPOT"] = Vector2i(ax0, y_main + 3)
	L["spots"]["INCENSE_SPOT"] = Vector2i(ax0 - 1, y_main + 2)
	var cushion_rows := [y_main + 4, y_main + 6]
	if hb >= 11:
		cushion_rows.append(y_main + 8)
	for cy in cushion_rows:
		for x in range(hall.position.x + 2, hall.end.x - 2):
			if cy == y_main + 8 and (x == ax0 or x == ax1):
				continue
			var c := Vector2i(x, cy)
			L["cushions"].append(c)
			L["objects"][c] = "cushion"
	if rng.randf() < 0.25 + float(weights.get("event", {}).get("secret_passage", 0.0)) * 0.3:
		var sd := Vector2i(ax1, y_main)
		_put(L, sd, FLOOR)
		L["room_ids"][_i(sd)] = "buddha_hall"
		L["objects"][sd] = "secret_door"
		L["secret_door"] = sd
		L["notes"].append("A loose panel behind the statue opens onto the back terrace. Almost nobody knows.")

	_dorm(L, "west_dorm", "West Dormitory", Rect2i(1 + im, y_main, 11, hb), false, dorm_doors_south)
	_dorm(L, "east_dorm", "East Dormitory", Rect2i(w - 12 - im, y_main, 11, hb), true, dorm_doors_south)

	# ---- choose the extra buildings for the slots.
	var slots: Array = []
	slots.append({"id": "HC", "rect": Rect2i(cx - 6, 1, 12, 7), "door": "S", "high": true})
	slots.append({"id": "HL", "rect": Rect2i(margin + 1 + ib, 1, side_w - 1, 7), "door": "S", "high": true, "pair_with": "HR"})
	slots.append({"id": "HR", "rect": Rect2i(w - margin - side_w - ib, 1, side_w - 1, 7), "door": "S", "high": true, "pair_with": "HL"})
	for k in n_mid:
		var ym: int = y_mid[k]
		slots.append({"id": "ML%d" % k, "rect": Rect2i(margin + imid, ym, side_w - imid, 9), "door": "E", "pair_with": "MR%d" % k})
		slots.append({"id": "MR%d" % k, "rect": Rect2i(w - margin - side_w, ym, side_w - imid, 9), "door": "W", "pair_with": "ML%d" % k})
	var assign := _assign_buildings(rng, slots, build_w)
	var ruined_slot := ""
	if wealth < 0.35 and not assign.is_empty():
		var keys := assign.keys().filter(func(k): return assign[k] != "prior_quarters" and assign[k] != "elders_court")
		if not keys.is_empty():
			ruined_slot = keys[rng.randi_range(0, keys.size() - 1)]
	for s in slots:
		if not assign.has(s["id"]):
			_fill_empty_slot(L, rng, s)
			continue
		_place_building(L, rng, assign[s["id"]], s, s["id"] == ruined_slot)

	# ---- first courtyard: incense burner and notice board on the axis, the training yard below.
	var ym0 := y_mid0
	L["spots"]["BURNER"] = Vector2i(ax0, ym0 + 1)
	L["spots"]["BOARD"] = Vector2i(ax0, ym0 + 3)
	L["spots"]["BOARD_FRONT"] = Vector2i(ax0, ym0 + 4)
	_solid(L, "burner", [L["spots"]["BURNER"]])
	_solid(L, "board", [L["spots"]["BOARD"]])
	var tx0 := cx - (7 if big_yard else 5)
	var tx1 := cx + (5 if big_yard else 3)
	for ty in [ym0 + 6, ym0 + 8, ym0 + 10]:
		for tx in range(tx0, tx1 + 1, 2):
			L["training_spots"].append(Vector2i(tx, ty))
	L["spots"]["DUEL_SPOT_A"] = Vector2i(ax0, ym0 + 8)
	L["spots"]["DUEL_SPOT_B"] = Vector2i(ax1, ym0 + 8)
	L["labels"].append({"text": "Great Training Yard" if big_yard else "Training Yard", "tile": Vector2i(tx0, ym0 + 5), "size": 13, "dark": true})
	var well := Vector2i(cx + 7, ym0 + 2)
	L["spots"]["WELL"] = well
	L["spots"]["WELL_SIDE"] = well + Vector2i(0, 1)
	_solid(L, "well", [well])
	_solid(L, "tree", [Vector2i(cx - 8, ym0 + 1), Vector2i(cx + 8, ym0 + 9)])

	# Second courtyard (bigger temples): a garden or a pond around the axis.
	if n_mid > 1:
		var y2: int = y_mid[1]
		for p in [Vector2i(cx - 5, y2 + 2), Vector2i(cx + 4, y2 + 2), Vector2i(cx - 5, y2 + 7), Vector2i(cx + 4, y2 + 7)]:
			_solid(L, "tree" if rng.randf() < 0.5 else "lantern", [p])
		L["labels"].append({"text": "Inner Courtyard", "tile": Vector2i(cx - 4, y2 + 4), "size": 12, "dark": true})

	# ---- front band: refectory on one side, woodshed on the other.
	var ref_west := rng.randf() < 0.7
	_refectory(L, Rect2i(1 + i_front if ref_west else w - 14 - i_front, y_front, 13, 12), not ref_west)
	_woodshed(L, Rect2i(w - 9 - i_front if ref_west else 1 + i_front, y_front + 4, 8, 8), not ref_west)

	# Mountain Gate, spirit wall, pond and bridge.
	var gate_tiles := [Vector2i(ax0, h - 1), Vector2i(ax1, h - 1)]
	L["gates"].append({"name": "Mountain Gate", "tiles": gate_tiles, "dir": Vector2i(0, -1), "main": true})
	L["spots"]["GATE_INSIDE"] = Vector2i(ax0, h - 2)
	if has_spirit_wall:
		var sw: Array = []
		for x in range(cx - 3, cx + 3):
			sw.append(Vector2i(x, h - 4))
		for t in sw:
			_put(L, t, WALL)
			L["objects"][t] = "spirit_wall"
		L["spirit_wall"] = sw
	if has_pond:
		_pond(L, Rect2i(cx - 4, y_front + 1, 8, 5), zigzag)
	if side_gate:
		var west_side := rng.randf() < 0.5
		var gx := im if west_side else w - 1 - im
		L["gates"].append({"name": "Woodcutters' Gate", "tiles": [Vector2i(gx, y_gap)], "dir": Vector2i(1 if west_side else -1, 0), "main": false})
		L["notes"].append("A woodcutters' gate was knocked through the %s wall in a hurry, in a straight line with the dormitory doors." % ("west" if west_side else "east"))
	if watch_posts:
		_solid(L, "watch_post", [Vector2i(cx - 7, h - 2), Vector2i(cx + 6, h - 2)])
	for t in [Vector2i(cx - 9, h - 3), Vector2i(cx + 8, h - 3)]:
		if _kind(L, t) == GROUND and L["room_ids"][_i(t)] == "courtyard":
			_solid(L, "tree", [t])

	# ---- the shape of the grounds: an irregular outline, terraces climbing the slope, worn paths.
	_carve_outline(L, ins, y_main, y_gap, y_front)
	_notches(L, rng)
	var rows: Array = [y_gap, y_front - 1]
	if n_mid > 1:
		rows.append(y_mid[1] - 1)
	_terraces(L, rng, rows, margin + side_w, 0.8 if site == "peak" or site == "cliff" else 0.4)
	_paths(L)
	_place_array_nodes(L, rng)
	L["feng_shui"] = analyse_feng_shui(L)
	return L


static func _assign_buildings(rng: RandomNumberGenerator, slots: Array, build_w: Dictionary) -> Dictionary:
	var pool := {}
	for k in build_w.keys():
		if BUILDINGS.has(k) and float(build_w[k]) > 0.0:
			pool[k] = float(build_w[k])
	var assign := {}
	# The highest, most private spot on the axis is always the Prior's own building. The Elders get
	# a walled court of their own on one side of it; the Scripture Pavilion may take the other.
	var scholarly := float(pool.get("scripture_pavilion", 0.0)) > 1.0
	assign["HC"] = "prior_quarters"
	var elder_side := "HL" if rng.randf() < 0.5 else "HR"
	assign[elder_side] = "elders_court"
	if scholarly or rng.randf() < 0.75:
		assign["HR" if elder_side == "HL" else "HL"] = "scripture_pavilion"
	pool.erase("scripture_pavilion")
	for s in slots:
		if assign.has(s["id"]) or pool.is_empty():
			continue
		if s.get("high", false) and rng.randf() < 0.4:
			continue   # leave some of the back terrace open
		var b: String = _pick(rng, pool, "")
		if b == "":
			continue
		assign[s["id"]] = b
		pool.erase(b)
		# Symmetry: a building's natural partner faces it across the axis.
		var partner: String = BUILDINGS[b].get("pair", "")
		var other: String = s.get("pair_with", "")
		if partner != "" and other != "" and not assign.has(other) and pool.has(partner):
			assign[other] = partner
			pool.erase(partner)
	return assign


static func _place_building(L: Dictionary, rng: RandomNumberGenerator, b: String, slot: Dictionary, ruined: bool) -> void:
	var def: Dictionary = BUILDINGS[b]
	var r: Rect2i = slot["rect"]
	if def.get("small", false):
		r = Rect2i(r.position + Vector2i(2, 1), Vector2i(maxi(7, r.size.x - 4), maxi(6, r.size.y - 2)))
	elif rng.randf() < 0.4 and b != "prior_quarters" and b != "elders_court":
		r = Rect2i(r.position + Vector2i(1, 0), Vector2i(r.size.x - 2, r.size.y))   # some variation in size
	var name: String = def["name"]
	if def.get("outdoor", false):
		_area(L, rng, b, name, r)
		return
	var door: Vector2i
	match slot["door"]:
		"S":
			door = Vector2i(r.position.x + r.size.x / 2, r.end.y - 1)
		"E":
			door = Vector2i(r.end.x - 1, r.position.y + r.size.y / 2)
		_:
			door = Vector2i(r.position.x, r.position.y + r.size.y / 2)
	var floor_col: Color = def["floor"]
	if ruined:
		name += " (ruined wing)"
		floor_col = floor_col.darkened(0.3)
		L["notes"].append("The %s burned in a fire years ago and was never properly rebuilt." % def["name"])
	_room(L, b, name, r, [door], floor_col, {"building": b, "ruined": ruined})
	if b == "elders_court":
		_elders_court(L, r)
		return
	_furnish(L, rng, b, def, r, [door])
	if b == "prior_quarters":
		var bed := r.position + Vector2i(2, 2)
		L["objects"][bed] = "bed"
		L["prior_bed"] = {"tile": bed, "dorm": b}


static func _furnish(L: Dictionary, rng: RandomNumberGenerator, id: String, def: Dictionary, r: Rect2i, doors: Array) -> void:
	var inner := Rect2i(r.position + Vector2i(1, 1), r.size - Vector2i(2, 2))
	var near_door := func(t: Vector2i) -> bool:
		for d in doors:
			if absi(d.x - t.x) <= 1 and absi(d.y - t.y) <= 1:
				return true
		return false
	var wall_props: Array = def.get("wall", [])
	if not wall_props.is_empty():
		var j := 0
		for y in range(inner.position.y, inner.end.y):
			for x in range(inner.position.x, inner.end.x):
				var edge := x == inner.position.x or y == inner.position.y or x == inner.end.x - 1 or y == inner.end.y - 1
				var t := Vector2i(x, y)
				if not edge or near_door.call(t) or (x + y) % 2 == 1:
					continue
				_solid(L, wall_props[j % wall_props.size()], [t])
				j += 1
	if def.has("centre"):
		_solid(L, def["centre"], [inner.get_center()])
	var floor_props: Array = def.get("floor_props", [])
	var placed := 0
	for _k in 40:
		if placed >= floor_props.size():
			break
		var t := Vector2i(rng.randi_range(inner.position.x + 1, inner.end.x - 2), rng.randi_range(inner.position.y + 1, inner.end.y - 2))
		if L["objects"].has(t) or near_door.call(t) or _kind(L, t) != FLOOR:
			continue
		L["objects"][t] = floor_props[placed]
		placed += 1


## Outdoor areas have no walls: herb beds, graves, a grove. They stay part of the courtyard.
static func _area(L: Dictionary, rng: RandomNumberGenerator, b: String, name: String, r: Rect2i) -> void:
	var def: Dictionary = BUILDINGS[b]
	L["areas"].append({"id": b, "name": name, "rect": r})
	L["labels"].append({"text": name, "tile": r.position, "size": 12, "dark": true})
	var inner := Rect2i(r.position + Vector2i(1, 1), r.size - Vector2i(2, 2))
	for y in range(inner.position.y, inner.end.y):
		for x in range(inner.position.x, inner.end.x):
			var t := Vector2i(x, y)
			if _kind(L, t) != GROUND:
				continue
			if def.has("solid_props") and x % 2 == 1 and y % 2 == 1 and rng.randf() < 0.8:
				_solid(L, def["solid_props"][0], [t])
			elif def.has("floor_props") and (x + y) % 2 == 0:
				L["objects"][t] = def["floor_props"][0]
	if def.has("centre"):
		_solid(L, def["centre"], [inner.get_center()])


static func _fill_empty_slot(L: Dictionary, rng: RandomNumberGenerator, slot: Dictionary) -> void:
	var r: Rect2i = slot["rect"]
	for _k in 3:
		var t := Vector2i(rng.randi_range(r.position.x + 1, r.end.x - 2), rng.randi_range(r.position.y + 1, r.end.y - 2))
		if _kind(L, t) == GROUND and not L["objects"].has(t):
			_solid(L, "tree" if rng.randf() < 0.7 else "rock", [t])


static func _dorm(L: Dictionary, id: String, name: String, r: Rect2i, mirror: bool, door_south: bool) -> void:
	var door: Vector2i
	if door_south:
		door = Vector2i(r.position.x + 5, r.end.y - 1)
	else:
		door = Vector2i(r.position.x if mirror else r.end.x - 1, r.position.y + 4)
	_room(L, id, name, r, [door], Color(0.43, 0.36, 0.27), {"building": "dormitory"})
	for rel in [Vector2i(1, 1), Vector2i(1, 3), Vector2i(1, 5), Vector2i(1, 7), Vector2i(5, 1), Vector2i(5, 7), Vector2i(8, 1), Vector2i(8, 7)]:
		var x: int = (r.size.x - 1 - rel.x) if mirror else rel.x
		var t := r.position + Vector2i(x, rel.y)
		L["beds"].append({"tile": t, "dorm": id})
		L["objects"][t] = "bed"


## The Elders' Court: four cells in a row under the north wall and a tea table, all of it
## walled off from the dormitories. One bed each for up to three Elders (and a spare).
static func _elders_court(L: Dictionary, r: Rect2i) -> void:
	var inner := Rect2i(r.position + Vector2i(1, 1), r.size - Vector2i(2, 2))
	for off in [0, 2, 4, 6]:
		var t := inner.position + Vector2i(off, 0)
		L["objects"][t] = "bed"
		L["elder_beds"].append({"tile": t, "dorm": "elders_court"})
	_solid(L, "table", [inner.get_center() + Vector2i(0, 1)])
	L["objects"][inner.position + Vector2i(1, 2)] = "chest"
	L["objects"][inner.position + Vector2i(inner.size.x - 2, 2)] = "chest"


static func _refectory(L: Dictionary, r: Rect2i, mirror: bool) -> void:
	var m := func(rel: Vector2i) -> Vector2i:
		return r.position + Vector2i((r.size.x - 1 - rel.x) if mirror else rel.x, rel.y)
	_room(L, "refectory", "Refectory", r, [m.call(Vector2i(12, 4)), m.call(Vector2i(12, 5))], Color(0.40, 0.33, 0.25), {"building": "refectory"})
	for x in range(2, 10):
		_solid(L, "table", [m.call(Vector2i(x, 3)), m.call(Vector2i(x, 7))])
		for y in [2, 4, 6, 8]:
			var s: Vector2i = m.call(Vector2i(x, y))
			L["seats"].append(s)
			L["objects"][s] = "seat"
		L["seat_across"][m.call(Vector2i(x, 2))] = m.call(Vector2i(x, 4))
		L["seat_across"][m.call(Vector2i(x, 4))] = m.call(Vector2i(x, 2))
		L["seat_across"][m.call(Vector2i(x, 6))] = m.call(Vector2i(x, 8))
		L["seat_across"][m.call(Vector2i(x, 8))] = m.call(Vector2i(x, 6))
	L["head_seats"] = [m.call(Vector2i(2, 2)), m.call(Vector2i(2, 4))]
	_solid(L, "stove", [m.call(Vector2i(10, 10)), m.call(Vector2i(11, 10))])
	L["spots"]["COOK_SPOT"] = m.call(Vector2i(10, 9))
	L["spots"]["REFECTORY_ENTRY"] = m.call(Vector2i(11, 5))


static func _woodshed(L: Dictionary, r: Rect2i, mirror: bool) -> void:
	var m := func(rel: Vector2i) -> Vector2i:
		return r.position + Vector2i((r.size.x - 1 - rel.x) if mirror else rel.x, rel.y)
	_room(L, "woodshed", "Woodshed", r, [m.call(Vector2i(0, 3))], Color(0.36, 0.30, 0.22), {"building": "woodshed"})
	_solid(L, "woodpile", [m.call(Vector2i(5, 1)), m.call(Vector2i(6, 1)), m.call(Vector2i(6, 2))])
	_solid(L, "log", [m.call(Vector2i(5, 6))])
	L["spots"]["HIDE_SPOT"] = m.call(Vector2i(4, 6))
	L["spots"]["NAP_SPOT"] = m.call(Vector2i(2, 5))


## Fills the strip outside each band's inset with mountain rock and walls its edge.
static func _carve_outline(L: Dictionary, ins: Dictionary, y_main: int, y_gap: int, y_front: int) -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var cut := false
	for y in h:
		var i: int = ins["back"] if y < y_main else (ins["main"] if y <= y_gap else (ins["mid"] if y < y_front else ins["front"]))
		if i <= 0:
			continue
		cut = true
		for x in range(0, i):
			for xx in [x, w - 1 - x]:
				var t := Vector2i(xx, y)
				_put(L, t, ROCK)
				L["room_ids"][_i(t)] = "outside"
				L["objects"].erase(t)
	# Wall every open tile that touches the rock.
	for y in h:
		for x in w:
			var t := Vector2i(x, y)
			if _kind(L, t) != GROUND:
				continue
			for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				if _kind(L, t + off) == ROCK and L["room_ids"][_i(t + off)] == "outside" and _in_temple(L, t + off):
					_put(L, t, WALL)
					break
	if cut:
		L["notes"].append("The compound steps in as it climbs: the builders walled only what the mountain left them.")


## Cuts the corners off the compound where nothing is built there, so the outline follows the
## mountain instead of a ruled rectangle. Bigger notches are tried first and shrink to fit.
static func _notches(L: Dictionary, rng: RandomNumberGenerator) -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var made := 0
	for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		if rng.randf() > 0.5:
			continue
		var want_w := rng.randi_range(4, 9)
		var want_h := rng.randi_range(3, 7)
		for shrink in 6:
			var nw := maxi(3, want_w - shrink)
			var nh := maxi(2, want_h - shrink)
			var x0 := 0 if corner.x == 0 else w - nw
			var y0 := 0 if corner.y == 0 else h - nh
			var n := Rect2i(x0, y0, nw, nh)
			if _notch_free(L, n, corner):
				_apply_notch(L, n, corner)
				made += 1
				break
	if made > 0:
		L["notes"].append("The walls follow the mountain: %d corner%s of the grounds have been cut away by the rock." % [made, "s" if made > 1 else ""])


static func _notch_free(L: Dictionary, n: Rect2i, corner: Vector2i) -> bool:
	var bx := n.end.x if corner.x == 0 else n.position.x - 1
	var by := n.end.y if corner.y == 0 else n.position.y - 1
	var x_lo := mini(n.position.x, bx)
	var x_hi := maxi(n.end.x - 1, bx)
	var y_lo := mini(n.position.y, by)
	var y_hi := maxi(n.end.y - 1, by)
	for y in range(y_lo, y_hi + 1):
		for x in range(x_lo, x_hi + 1):
			var t := Vector2i(x, y)
			if L["gates"].any(func(g): return g["tiles"].any(func(gt): return (gt - t).abs().x + (gt - t).abs().y <= 2)):
				return false
			var k := _kind(L, t)
			if k != GROUND and k != WALL:
				return false
			if L["room_ids"][_i(t)] != "courtyard" or L["objects"].has(t):
				return false
	return true


static func _apply_notch(L: Dictionary, n: Rect2i, corner: Vector2i) -> void:
	var bx := n.end.x if corner.x == 0 else n.position.x - 1
	var by := n.end.y if corner.y == 0 else n.position.y - 1
	for y in range(n.position.y, n.end.y):
		for x in range(n.position.x, n.end.x):
			var t := Vector2i(x, y)
			_put(L, t, ROCK)
			L["room_ids"][_i(t)] = "outside"
	# New wall along the cut edges.
	for y in range(n.position.y, n.end.y):
		_put(L, Vector2i(bx, y), WALL)
	for x in range(n.position.x, n.end.x):
		_put(L, Vector2i(x, by), WALL)
	_put(L, Vector2i(bx, by), WALL)


## Retaining walls across the grounds with stairs through them: each side of one is a level
## higher than the other. The stairs sit off the axis more often than not, and a wall with no
## stairs on the axis also blocks the straight line spirits like to travel.
static func _terraces(L: Dictionary, rng: RandomNumberGenerator, rows: Array, lane_x: int, chance: float) -> void:
	var w: int = L["w"]
	var cx: int = L["cx"]
	for y in rows:
		if rng.randf() > chance:
			continue
		var snap := _snapshot(L)
		var off: int = [0, 0, -4, 4, -6, 6][rng.randi_range(0, 5)]
		var stair_x: Array = [cx - 1 + off, cx + off]
		if rng.randf() < 0.4:
			stair_x.append_array([cx - 2 + off, cx + 1 + off])
		# Side stairs by the lanes so every building on the level can reach the others.
		stair_x.append_array([lane_x + 1, lane_x + 2, w - lane_x - 3, w - lane_x - 2])
		for d_room in L["rooms"].values():
			for d in d_room["doors"]:
				if d.y == y - 1:
					stair_x.append(d.x)
		for g in L["gates"]:
			for gt in g["tiles"]:
				if gt.y == y:
					stair_x.append(gt.x + (1 if g["dir"].x > 0 else -1))
		var wall_tiles: Array = []
		var steps: Array = []
		for x in range(1, w - 1):
			var t := Vector2i(x, y)
			if _kind(L, t) != GROUND or L["room_ids"][_i(t)] != "courtyard" or L["objects"].has(t):
				continue
			if x in stair_x:
				steps.append(t)
			else:
				wall_tiles.append(t)
		if wall_tiles.size() < 12:
			continue
		for t in wall_tiles:
			_put(L, t, WALL)
		L["steps"].append_array(steps)
		L["terraces"].append({"row": y, "steps": steps})
		if not validate(L).is_empty():
			_restore(L, snap)
			L["steps"] = snap["steps"]
			L["terraces"] = snap["terraces"]
	if not L["terraces"].is_empty():
		var n: int = L["terraces"].size()
		L["notes"].append("The grounds climb the mountain in %d level%s, joined by stairs." % [n + 1, "s" if n + 1 > 1 else ""])


static func _snapshot(L: Dictionary) -> Dictionary:
	return {"kind": L["kind"].duplicate(), "objects": L["objects"].duplicate(), "steps": L["steps"].duplicate(),
		"terraces": L["terraces"].duplicate(true)}


static func _restore(L: Dictionary, snap: Dictionary) -> void:
	L["kind"] = snap["kind"]
	L["objects"] = snap["objects"]


## Worn stone paths from the Mountain Gate to every door and gathering place. Paths prefer long
## straight runs with few turns, and later paths merge into earlier ones.
static func _paths(L: Dictionary) -> void:
	var start: Vector2i = L["spots"]["GATE_INSIDE"]
	var targets: Array = []
	for id in L["rooms"].keys():
		for d in L["rooms"][id]["doors"]:
			for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var o: Vector2i = d + off
				if _kind(L, o) == GROUND and L["room_ids"][_i(o)] == "courtyard":
					targets.append(o)
					break
	for k in ["BOARD_FRONT", "WELL_SIDE"]:
		targets.append(L["spots"][k])
	var paths: Dictionary = L["paths"]
	paths[start] = true
	for tgt in targets:
		for t in _route(L, start, tgt, paths):
			if not L["objects"].has(t):
				paths[t] = true


## A* over open ground with a penalty for turning and a discount for existing path.
static func _route(L: Dictionary, from: Vector2i, to: Vector2i, existing: Dictionary) -> Array:
	var dirs: Array = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	var best := {}      # [tile, dir] -> cost
	var prev := {}
	var open: Array = [[0.0, 0.0, from, -1]]   # [priority, cost, tile, dir]
	var goal_key = null
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if open[i][0] < open[bi][0]:
				bi = i
		var cur: Array = open.pop_at(bi)
		var ck := [cur[2], cur[3]]
		if best.has(ck) and best[ck] < cur[1]:
			continue
		if cur[2] == to:
			goal_key = ck
			break
		for di in 4:
			var n: Vector2i = cur[2] + dirs[di]
			var k := _kind(L, n)
			if k != GROUND or L["room_ids"][_i(n)] != "courtyard":
				continue
			var cost: float = cur[1] + (0.35 if existing.has(n) else 1.0) + (1.2 if cur[3] != -1 and cur[3] != di else 0.0)
			var nk := [n, di]
			if best.has(nk) and best[nk] <= cost:
				continue
			best[nk] = cost
			prev[nk] = ck
			open.append([cost + 0.95 * float(absi(n.x - to.x) + absi(n.y - to.y)), cost, n, di])
	var out: Array = []
	var key = goal_key
	while key != null:
		out.append(key[0])
		key = prev.get(key, null)
	return out


## A pond across the axis. A zigzag bridge shakes off spirits; a straight one invites them.
static func _pond(L: Dictionary, r: Rect2i, zigzag: bool) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_put(L, Vector2i(x, y), WATER)
	var cx: int = L["cx"]
	var bridge: Array = []
	if zigzag:
		var mid := r.position.y + r.size.y / 2
		for y in range(mid, r.end.y):
			bridge.append(Vector2i(cx - 3, y))
		for x in range(cx - 3, cx + 3):
			bridge.append(Vector2i(x, mid))
		for y in range(r.position.y, mid + 1):
			bridge.append(Vector2i(cx + 2, y))
	else:
		for y in range(r.position.y, r.end.y):
			bridge.append(Vector2i(cx - 1, y))
			bridge.append(Vector2i(cx, y))
	for t in bridge:
		_put(L, t, GROUND)
		L["objects"][t] = "bridge"
	L["bridge"] = bridge
	L["bridge_kind"] = "zigzag" if zigzag else "straight"
	L["areas"].append({"id": "pond", "name": "Lotus Pond", "rect": r})
	L["labels"].append({"text": "Lotus Pond", "tile": Vector2i(r.end.x, r.position.y), "size": 12, "dark": true})


## Guardian Array nodes (systems-map.md §5): placed across the grounds, different every Season.
static func _place_array_nodes(L: Dictionary, rng: RandomNumberGenerator) -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var want := 4 + int(float(L["wealth"]) * 4.0)
	for _k in 200:
		if L["array_nodes"].size() >= want:
			break
		var t := Vector2i(rng.randi_range(2, w - 3), rng.randi_range(2, h - 3))
		if _kind(L, t) != GROUND or L["objects"].has(t) or L["room_ids"][_i(t)] != "courtyard":
			continue
		var close := false
		for o in L["array_nodes"]:
			if absi(o.x - t.x) + absi(o.y - t.y) < 8:
				close = true
		if not close:
			L["array_nodes"].append(t)


# ---------------------------------------------------------------- feng shui

## Spirits travel in straight lines (systems-map.md §30e). From every gate, a spirit drifts
## straight inward until a wall or water stops it; furniture doesn't. A room is exposed if
## the line passes through its door (badly) or right past it (a little). Thresholds and door
## guardians soften what gets through. Returns {score, rooms: {id: risk}, paths, notes}.
static func analyse_feng_shui(L: Dictionary) -> Dictionary:
	var risk := {}
	for id in L["rooms"].keys():
		risk[id] = 0.0
	risk["courtyard"] = 0.0
	var paths: Array = []
	var notes: Array = []
	var door_room := {}
	for id in L["rooms"].keys():
		for d in L["rooms"][id]["doors"]:
			door_room[d] = id
	for g in L["gates"]:
		for gt in g["tiles"]:
			var t: Vector2i = gt + g["dir"]
			var path: Array = []
			while _in_temple(L, t):
				var k := _kind(L, t)
				if k == WALL or k == WATER or k == ROCK:
					break
				path.append(t)
				t += g["dir"]
			if path.size() < 2:
				continue
			paths.append(path)
			if path.size() > 6:
				risk["courtyard"] = maxf(risk["courtyard"], 0.2)
			for p in path:
				if door_room.has(p):
					risk[door_room[p]] = maxf(risk[door_room[p]], 0.6)
				for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
					if door_room.has(p + off):
						risk[door_room[p + off]] = maxf(risk[door_room[p + off]], 0.3)
	var soften := 1.0
	if L["thresholds"]:
		soften *= 0.5
	if L["door_guardians"]:
		soften *= 0.7
	var total := 0.0
	for id in risk.keys():
		risk[id] = snappedf(float(risk[id]) * soften, 0.01)
		total += risk[id]
	for id in risk.keys():
		if risk[id] >= 0.2 and id != "courtyard":
			var nm: String = L["rooms"][id]["name"]
			notes.append("The %s lies on a straight spirit path from the gate. Ghosts and bad luck drift in." % nm)
	if not L["spirit_wall"].is_empty():
		notes.append("A spirit wall stands inside the Mountain Gate.")
	else:
		notes.append("There is no spirit wall: the gate looks straight up the axis.")
	if L["bridge_kind"] == "zigzag":
		notes.append("A zigzag bridge crosses the lotus pond, shaking off anything that follows.")
	elif L["bridge_kind"] == "straight":
		notes.append("Someone built the pond bridge dead straight. The old monks shake their heads.")
	if L["thresholds"]:
		notes.append("Every door has a high wooden threshold to trip wandering spirits.")
	if L["door_guardians"]:
		notes.append("Fierce door-guardian images are painted on the Mountain Gate.")
	var score := clampf(1.0 - total / maxf(1.0, float(risk.size()) * 0.25), 0.0, 1.0)
	return {"score": snappedf(score, 0.01), "rooms": risk, "paths": paths, "notes": notes}


# ---------------------------------------------------------------- grid helpers

static func _room(L: Dictionary, id: String, name: String, r: Rect2i, doors: Array, floor_col: Color, extra: Dictionary = {}) -> void:
	var def := {"id": id, "name": name, "rect": r, "doors": doors, "floor": floor_col}
	def.merge(extra)
	L["rooms"][id] = def
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			var edge := x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
			_put(L, t, WALL if edge else FLOOR)
			L["room_ids"][_i(t)] = id
	for d in doors:
		_put(L, d, FLOOR)


static func _solid(L: Dictionary, obj: String, tiles: Array) -> void:
	for t in tiles:
		_put(L, t, SOLID)
		L["objects"][t] = obj


static func _i(t: Vector2i) -> int:
	return t.y * GRID_W + t.x


static func _put(L: Dictionary, t: Vector2i, k: int) -> void:
	if t.x >= 0 and t.y >= 0 and t.x < GRID_W and t.y < GRID_H:
		L["kind"][_i(t)] = k


static func _kind(L: Dictionary, t: Vector2i) -> int:
	if t.x < 0 or t.y < 0 or t.x >= GRID_W or t.y >= GRID_H:
		return ROCK
	return L["kind"][_i(t)]


static func _in_temple(L: Dictionary, t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < int(L["w"]) and t.y < int(L["h"])


static func _flood(L: Dictionary, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var q: Array = [start]
	while not q.is_empty():
		var t: Vector2i = q.pop_back()
		for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var n: Vector2i = t + off
			if seen.has(n):
				continue
			var k := _kind(L, n)
			if k == GROUND or k == FLOOR:
				seen[n] = true
				q.append(n)
	return seen


static func _pick(rng: RandomNumberGenerator, weights: Dictionary, fallback):
	var total := 0.0
	for k in weights.keys():
		total += maxf(0.0, float(weights[k]))
	if total <= 0.0:
		return fallback
	var r := rng.randf() * total
	for k in weights.keys():
		r -= maxf(0.0, float(weights[k]))
		if r <= 0.0:
			return k
	return weights.keys()[0]
