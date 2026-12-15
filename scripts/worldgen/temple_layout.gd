extends RefCounted
## Temple layout generator (systems-map.md §22, §30e; pantheon.md §4).
##
## The grounds are grown from Tetris-like blocks of land dropped one against another, starting
## from the block that holds the Mountain Gate (always in the south wall). The god's domains pick
## a plan (axial, sprawl, cluster, climb, wings) that decides the block shapes, whether they are
## mirrored across the gate's axis and which way the compound grows; the site limits how wide or
## tall it may get; wealth decides how many blocks there are. Once the outline exists, the places
## are fitted into it by rule: the Hall and its training yard deepest from the gate, the Prior and
## Elders near the Hall, the refectory and woodshed near the gate, dormitories between, then the
## god's extra buildings, a pond and gardens. Each building gets its own size, door side, furniture
## arrangement and look. Wealth and the god's taste decide how well the temple is protected from
## spirits (spirit wall, zigzag bridge, thresholds, door guardians), and a straight-line spirit
## analysis reports which rooms are exposed.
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
## Also in the layout: "plan" (plan id), "symmetric", "pieces" ([{shape, rects}] the blocks the
## grounds grew from) and per room "look" ({roof, ridge, pillars, furnish, weathered}).

## Must match temple_map.gd.
const GROUND := 0
const FLOOR := 1
const WALL := 2
const SOLID := 3
const WATER := 4
const ROCK := 5   # the mountain outside the walls

const GRID_W := 72
const GRID_H := 72
const MEDICINE_HALL_SIZE := Vector2i(9, 7)

## Extra buildings the god's domains can ask for. "outdoor" ones are areas without walls.
## wall: solid props placed along the inside walls. floor: walkable props scattered inside.
## centre: one solid prop in the middle.
const BUILDINGS := {
	"scripture_pavilion": {"name": "Scripture Pavilion", "floor": Color(0.42, 0.34, 0.30), "wall": ["shelf"], "centre": "desk", "high": true},
	"prior_quarters": {"name": "Prior's Quarters", "floor": Color(0.47, 0.33, 0.24), "wall": ["screen"], "centre": "desk", "high": true},
	"elders_court": {"name": "Elders' Court", "floor": Color(0.45, 0.34, 0.26), "high": true},
	"healing_hall": {"name": "Hall of Healing", "floor": Color(0.44, 0.40, 0.31), "wall": ["herb_shelf"], "floor_props": ["cot", "cot", "cot"], "pair": "discipline_hall"},
	"discipline_hall": {"name": "Hall of Discipline", "floor": Color(0.38, 0.28, 0.24), "wall": ["cane_rack", "bench"], "centre": "desk", "pair": "healing_hall"},
	"sword_hall": {"name": "Hall of Swords", "floor": Color(0.34, 0.28, 0.26), "wall": ["sword_stand"], "centre": "small_altar", "high": true},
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
	"library_tower": {"name": "Library Tower", "floor": Color(0.40, 0.33, 0.29), "wall": ["shelf"], "centre": "desk", "small": true, "high": true},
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

const TempleTraits = preload("res://scripts/worldgen/temple_traits.gd")

const SITES := {
	"peak": {"name": "a misty peak", "ground": Color(0.55, 0.55, 0.52), "rock": Color(0.30, 0.31, 0.33), "water": "a well cut deep into the rock"},
	"cliff": {"name": "a cliffside ledge", "ground": Color(0.53, 0.50, 0.45), "rock": Color(0.27, 0.25, 0.24), "water": "a spring dripping from the cliff"},
	"valley": {"name": "a green valley floor", "ground": Color(0.52, 0.55, 0.44), "rock": Color(0.24, 0.32, 0.22), "water": "a well"},
	"riverside": {"name": "a riverbank under the mountain", "ground": Color(0.54, 0.53, 0.46), "rock": Color(0.22, 0.30, 0.34), "water": "a stream channelled through the grounds"},
	"forest": {"name": "a clearing in an old forest", "ground": Color(0.47, 0.50, 0.38), "rock": Color(0.20, 0.27, 0.19), "water": "a spring among the roots"},
	"lakeside": {"name": "the shore of a mountain lake", "ground": Color(0.56, 0.55, 0.49), "rock": Color(0.26, 0.31, 0.32), "water": "the lake itself"},
}
const PALETTES := {
	"red": Color(0.48, 0.14, 0.11), "gold": Color(0.50, 0.38, 0.12), "black": Color(0.14, 0.12, 0.12),
	"white": Color(0.62, 0.60, 0.56), "blue-green": Color(0.16, 0.34, 0.32), "jade": Color(0.20, 0.38, 0.26),
	"vermilion": Color(0.58, 0.20, 0.10), "indigo": Color(0.18, 0.18, 0.36), "ochre": Color(0.45, 0.32, 0.16),
	"silver": Color(0.42, 0.43, 0.46), "violet": Color(0.30, 0.18, 0.34), "grey": Color(0.30, 0.30, 0.30),
}


# ---------------------------------------------------------------- public

static func generate(rng: RandomNumberGenerator, opts: Dictionary = {}) -> Dictionary:
	for attempt in 12:
		_attempt = attempt
		var L := _try_generate(rng, opts)
		if L.is_empty():
			push_warning("temple layout attempt %d gave up: %s" % [attempt + 1, last_fail])
			continue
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
	if L.get("require_medicine_hall", false):
		var hall: Dictionary = L["rooms"].get("medicine_hall", {})
		if hall.is_empty():
			problems.append("missing Medicine Hall")
		else:
			var fixtures: Dictionary = hall["medicine"]
			for t in medicine_access_tiles(fixtures):
				must.append(["Medicine Hall station or garden bed", t])
	for m in must:
		if not seen.has(m[1]):
			problems.append("%s at %s unreachable" % [m[0], str(m[1])])
	if L["beds"].size() < 16:
		problems.append("only %d beds" % L["beds"].size())
	if L["elder_beds"].size() < 4 or L["prior_bed"].is_empty():
		problems.append("Elders have no quarters")
	return problems




# ---------------------------------------------------------------- generation
#
# Three steps:
#  1. The footprint. Tetris-like blocks of ground (each square is CELL x CELL tiles) are dropped
#     one by one against the ones already there, starting from the block that holds the
#     Mountain Gate. The god's temperament picks a plan (axial, sprawl, cluster, climb, wings),
#     which decides the block shapes, how they stack, whether they are mirrored; the site trims
#     how wide or tall the grounds may get, and wealth decides how many blocks there are.
#  2. The places. The Hall and its yard go deepest from the gate, the Prior and Elders near it,
#     the refectory and woodshed near the gate, dormitories in between, then the god's extra
#     buildings, a pond and gardens wherever there is room. Nothing may cut a door off.
#  3. Each place is generated on its own: its size, which side its door faces, how its
#     furniture is arranged, and its look (roof form, ridge ornaments, pillar colour).

const CELL := 6
static var _attempt := 0
static var last_fail := ""   # why the last attempt gave up (for tools/layout_stats.gd)
const NC := 12   # GRID_W / CELL: blocks across and down

const PIECES := {
	"I": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)],
	"O": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
	"T": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)],
	"S": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)],
	"Z": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)],
	"L": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)],
	"J": [Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(0, 2)],
	"P": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)],
	"U": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
	"X": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)],
	"B": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
}

## Plans: how the blocks are stacked. sym = chance of mirroring every block across the gate's axis;
## up = pull to grow north (up the mountain); side = pull to grow away from the axis (negative:
## hug it); compact = pull to fill in against existing blocks rather than reach out.
const PLANS := {
	"axial": {"sym": 0.85, "max_w": 12, "max_h": 12, "up": 1.4, "side": -0.3, "compact": 1.2,
		"pieces": {"O": 3, "T": 3, "I": 2, "B": 3, "L": 1, "J": 1, "X": 1},
		"note": "It was laid out by rule: courts climb a straight axis from the gate, mirrored on either side."},
	"sprawl": {"sym": 0.0, "max_w": 12, "max_h": 12, "up": 0.3, "side": 1.0, "compact": 0.3,
		"pieces": {"S": 3, "Z": 3, "L": 2, "J": 2, "I": 2, "U": 2, "T": 1},
		"note": "The grounds wander wherever the land allowed, court after court added with no master plan."},
	"cluster": {"sym": 0.15, "max_w": 10, "max_h": 11, "up": 0.6, "side": -0.6, "compact": 2.6,
		"pieces": {"O": 3, "P": 3, "X": 2, "T": 2, "U": 1, "B": 2},
		"note": "A tight, inward-looking compound of courts within courts, hard to see into from the gate."},
	"climb": {"sym": 0.35, "max_w": 10, "max_h": 12, "up": 2.4, "side": 0.0, "compact": 0.8,
		"pieces": {"I": 3, "L": 2, "J": 2, "O": 1, "T": 1, "P": 1},
		"note": "The temple climbs the slope in a long ladder of courts, each higher than the last."},
	"wings": {"sym": 0.7, "max_w": 12, "max_h": 11, "up": 0.4, "side": 1.8, "compact": 0.6,
		"pieces": {"I": 3, "T": 3, "L": 2, "J": 2, "O": 1, "B": 1},
		"note": "Long wings reach out east and west from the central court like a pair of arms."},
}
const PLAN_DOMAINS := {
	"axial": ["Law", "Judgment of the Dead", "Ancestors", "Scholarship", "Wisdom", "Building", "Protection", "Oaths", "Family", "Sun", "Fate", "Victory"],
	"sprawl": ["Forests", "Animals", "Rivers", "Springs", "Rain", "Clouds", "Wind", "Mischief", "Fertility", "Harvest", "Sea", "Travellers", "Love", "Luck", "Trade", "Hospitality", "Music"],
	"cluster": ["Secrets", "Caves", "Ghosts", "Death", "Graves", "Meditation", "Moon", "Alchemy", "Longevity", "Dreams", "Medicine", "Healing", "Rebirth"],
	"climb": ["Mountains", "Stars", "Thunder", "Snow", "Earthquakes"],
	"wings": ["War", "Swords", "Courage", "Smithing", "Fire", "Vengeance"],
}

## Looks: generated per building (procedural, not a fixed style per room type).
const ROOF_FORMS := ["hip", "gable", "hip_gable", "pavilion", "double_eave"]
const RIDGES := ["plain", "fish", "dragons", "pearl", "phoenix", "gourd"]
const PILLARS := ["red", "black", "natural wood", "green", "ochre"]
const FURNISH := ["perimeter", "rows", "alcoves"]


static func _try_generate(rng: RandomNumberGenerator, opts: Dictionary) -> Dictionary:
	var weights: Dictionary = opts.get("weights", {})
	var wealth: float = opts.get("wealth", rng.randf())
	var god: Dictionary = opts.get("god", {})
	var build_w: Dictionary = BASELINE.duplicate()
	for k in weights.get("build", {}).keys():
		build_w[k] = float(build_w.get(k, 0.0)) + float(weights["build"][k]) * 1.5

	# The god leans the temple toward its kind of land, but any land can come up.
	var site_w: Dictionary = weights.get("site", {}).duplicate()
	for k in TempleTraits.TERRAINS:
		site_w[k] = float(site_w.get(k, 0.0)) + 0.45
	var site: String = _pick(rng, site_w, "valley")
	if opts.has("site"):
		site = opts["site"]
	# The temple's own character, rolled apart from everything else (temple_traits.gd).
	var traits: Dictionary = TempleTraits.roll(rng.seed, site, wealth, opts.get("traits", {}))
	match traits["character"]:
		"gilded":
			wealth = maxf(wealth, 0.8)
		"ruined":
			wealth = minf(wealth, 0.3)
		"humble":
			wealth = minf(wealth, 0.55)
	var colour: String = _pick(rng, weights.get("colour", {}), "red")
	var plan_id := _pick_plan(rng, god, site, opts.get("plan", ""))
	var plan: Dictionary = PLANS[plan_id].duplicate(true)
	if site == "peak" or site == "cliff":
		plan["max_w"] = maxi(6, int(plan["max_w"]) - 2)
		plan["up"] = float(plan["up"]) + 0.6
	elif site == "riverside" or site == "lakeside":
		plan["max_h"] = mini(int(plan["max_h"]), 7)
		plan["max_w"] = NC
		plan["side"] = float(plan["side"]) + 0.6
	var require_medicine: bool = opts.get("require_medicine_hall", true)
	if require_medicine and _attempt >= 6:
		plan["max_w"] = NC
		plan["max_h"] = NC
	# Larger than the buildings alone need, so there is open ground between them.
	var target := int((54 + wealth * 26.0 + rng.randi_range(-3, 3)) * 1.6)
	# Temple size from the New Game screen (game_setup.gd): 1.0 is the ordinary temple.
	var size_scale: float = float(opts.get("size_scale", 1.0))
	if size_scale != 1.0:
		target = int(float(target) * size_scale)
	if require_medicine:
		target += 4 * int(_attempt / 3.0)
	var fill_limit := 0.8 if size_scale <= 1.0 else 0.95
	if require_medicine and _attempt >= 6:
		fill_limit = 0.95
	target = mini(target, int(float(plan["max_w"] * plan["max_h"]) * fill_limit))
	var sym := rng.randf() < float(plan["sym"])
	if traits["order"] == "strict":
		sym = true
	elif traits["order"] == "loose":
		sym = false

	# ---- 1. the footprint
	var fp := _footprint(rng, plan, target, sym)
	var cells: Dictionary = fp["cells"]
	var min_c := Vector2i(NC, NC)
	var max_c := Vector2i(-1, -1)
	for c in cells.keys():
		min_c = Vector2i(mini(min_c.x, c.x), mini(min_c.y, c.y))
		max_c = Vector2i(maxi(max_c.x, c.x), maxi(max_c.y, c.y))
	var w: int = (max_c.x - min_c.x + 1) * CELL
	var h: int = (max_c.y - min_c.y + 1) * CELL
	var inside := {}
	for c in cells.keys():
		inside[c - min_c] = true
	var gc: int = int(fp["gate_cell"]) - min_c.x
	var ax0 := gc * CELL + CELL - 1
	var ax1 := ax0 + 1
	var cx := ax1

	# Feng shui protection level: wealth, a builder god, and luck.
	var protect := clampf(0.55 * wealth + float(weights.get("feng_shui", 0.0)) + rng.randf_range(-0.2, 0.25), 0.0, 1.0)
	var has_pond: bool = float(weights.get("build", {}).get("pond", 0.0)) > 0.0 or rng.randf() < 0.35
	var has_spirit_wall := protect >= 0.4
	var zigzag := protect >= 0.3
	var thresholds := protect >= 0.6
	var door_guardians := protect >= 0.72
	var side_gate := protect < 0.3 and rng.randf() < 0.6
	var specials: Array = traits["specials"]
	var big_yard: bool = float(weights.get("build", {}).get("big_training_yard", 0.0)) > 0.0
	var watch_posts: bool = float(weights.get("build", {}).get("watch_post", 0.0)) > 0.0

	var L := {
		"w": w, "h": h, "cx": cx,
		"site": site, "site_name": SITES[site]["name"], "water_source": SITES[site]["water"],
		"wealth": wealth, "protection": protect, "plan": plan_id, "symmetric": sym, "traits": traits, "danger": [],
		"pieces": [], "kind": PackedInt32Array(), "room_ids": [], "objects": {},
		"rooms": {}, "areas": [], "labels": [], "require_medicine_hall": require_medicine,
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
		"res": PackedInt32Array(),     # placement scratch: 0 free, 1 a building, 2 kept open (yard, gate, pond)
	}
	for p in fp["pieces"]:
		var tiles: Array = []
		for c in p["cells"]:
			tiles.append(Rect2i((c - min_c) * CELL, Vector2i(CELL, CELL)))
		L["pieces"].append({"shape": p["shape"], "rects": tiles})
	var n := GRID_W * GRID_H
	L["kind"].resize(n)
	L["room_ids"].resize(n)
	L["res"].resize(n)
	for i in n:
		var t := Vector2i(i % GRID_W, i / GRID_W)
		var c := Vector2i(t.x / CELL, t.y / CELL)
		if not inside.has(c):
			L["kind"][i] = ROCK
			L["room_ids"][i] = "outside"
			continue
		L["room_ids"][i] = "courtyard"
		var edge := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nt := t + Vector2i(dx, dy)
				if nt.x < 0 or nt.y < 0 or nt.x >= w or nt.y >= h or not inside.has(Vector2i(nt.x / CELL, nt.y / CELL)):
					edge = true
		L["kind"][i] = WALL if edge else GROUND
	L["notes"].append(PLANS[plan_id]["note"])

	# ---- the Mountain Gate (always in the south wall), its forecourt and spirit wall.
	var gate_tiles := [Vector2i(ax0, h - 1), Vector2i(ax1, h - 1)]
	L["gates"].append({"name": "Mountain Gate", "tiles": gate_tiles, "dir": Vector2i(0, -1), "main": true})
	L["spots"]["GATE_INSIDE"] = Vector2i(ax0, h - 2)
	for y in range(h - 6, h - 1):
		for x in range(ax0 - 4, ax1 + 5):
			_reserve(L, Vector2i(x, y), 2)
	var depth := _depth_map(L, L["spots"]["GATE_INSIDE"])
	L["_depth"] = depth
	L["_needs"] = [L["spots"]["GATE_INSIDE"]]
	var mirror_x := func(x: int) -> int: return ax0 + ax1 - x

	# ---- 2. the places. The Hall and its yard first: deepest, ideally the yard right below it.
	var hw := 14 if rng.randf() < 0.6 else 16
	var hb := 10 if rng.randf() < 0.6 else 11
	var yw := 15 if big_yard else 11
	var yh := 11
	var sat := _sat_pair(L)
	var hall_score := func(r: Rect2i, _side: String) -> float:
		var below := Rect2i(r.position.x + hw / 2 - yw / 2, r.end.y + 1, yw, yh)
		var yard_ok := _rect_free(sat["inner"], below)
		var c := r.get_center()
		var s := 3.0 * _d(L, c) - (2.5 if sym else 0.6) * absf(float(c.x - cx)) / float(w) + (5.0 if yard_ok else 0.0)
		return s + rng.randf() * 0.3
	var hall_doors := func(r: Rect2i, _side: String) -> Array:
		return [Vector2i(r.position.x + hw / 2 - 1, r.end.y - 1), Vector2i(r.position.x + hw / 2, r.end.y - 1)]
	var hall_pick := _best_rect(L, sat, Vector2i(hw, hb), ["S"], hall_score, rng, hall_doors)
	if hall_pick.is_empty():
		last_fail = "no room for the Hall of the Great Buddha"
		return {}
	var hall: Rect2i = hall_pick["rect"]
	_build_hall(L, rng, hall, weights)
	var hall_front := Vector2i(hall.position.x + hw / 2 - 1, hall.end.y)
	sat = _sat_pair(L)
	var yard_score := func(r: Rect2i, _side: String) -> float:
		var top := Vector2i(r.position.x + yw / 2 - 1, r.position.y)
		return -float((top - hall_front).length()) / 8.0 - absf(_d(L, r.get_center()) - 0.45) + rng.randf() * 0.2
	var yard_pick := _best_rect(L, sat, Vector2i(yw, yh), [""], yard_score, rng, Callable(), false)
	if yard_pick.is_empty():
		last_fail = "no room for the Hall's yard"
		return {}
	_build_yard(L, rng, yard_pick["rect"], big_yard)

	# ---- the refectory and the woodshed by the gate (the woodshed mirrors the refectory's door side).
	sat = _sat_pair(L)
	var ref_score := func(r: Rect2i, _side: String) -> float:
		return 2.0 * (1.0 - _d(L, r.get_center())) + rng.randf() * 0.6
	var ref_doors := func(r: Rect2i, side: String) -> Array:
		var x := r.end.x - 1 if side == "E" else r.position.x
		return [Vector2i(x, r.position.y + 4), Vector2i(x, r.position.y + 5)]
	var ref_pick := _best_rect(L, sat, Vector2i(13, 12), ["E", "W"], ref_score, rng, ref_doors)
	if ref_pick.is_empty():
		last_fail = "no room for the refectory"
		return {}
	var ref_mirror: bool = ref_pick["side"] == "W"
	_refectory(L, ref_pick["rect"], ref_mirror)
	_mark_room(L, ref_pick["rect"], ref_pick["doors"])
	var rc: Vector2i = (ref_pick["rect"] as Rect2i).get_center()
	sat = _sat_pair(L)
	var shed_score := func(r: Rect2i, _side: String) -> float:
		return (1.0 - _d(L, r.get_center())) - float((r.get_center() - rc).length()) / 14.0 + rng.randf() * 0.4
	var shed_doors := func(r: Rect2i, side: String) -> Array:
		return [Vector2i(r.end.x - 1 if side == "E" else r.position.x, r.position.y + 3)]
	var shed_pick := _best_rect(L, sat, Vector2i(8, 8), ["E" if ref_mirror else "W"], shed_score, rng, shed_doors)
	if shed_pick.is_empty():
		last_fail = "no room for the woodshed"
		return {}
	_woodshed(L, shed_pick["rect"], ref_mirror)
	_mark_room(L, shed_pick["rect"], shed_pick["doors"])

	# ---- the dormitories: midway in, the second facing the first across the axis if it can.
	var dorm_size := Vector2i(rng.randi_range(11, 12), hb)
	var dorm_door := func(r: Rect2i, side: String) -> Array:
		return [_dorm_door(r, side)]
	var picks: Array = []
	for k in 2:
		sat = _sat_pair(L)
		var other: Vector2i = picks[0]["rect"].get_center() if k == 1 else Vector2i(-99, -99)
		var dorm_score := func(r: Rect2i, side: String) -> float:
			var s := -absf(_d(L, r.get_center()) - 0.5) * 3.0 + _side_pref(side) + rng.randf() * 0.6
			if k == 1:
				var m := Vector2i(mirror_x.call(other.x), other.y)
				s -= float((r.get_center() - m).length()) / (10.0 if sym else 30.0)
			return s
		var pk := _best_rect(L, sat, dorm_size, ["S", "E", "W", "N"], dorm_score, rng, dorm_door)
		if pk.is_empty():
			last_fail = "no room for the dormitories"
			return {}
		picks.append(pk)
		_mark_room(L, pk["rect"], pk["doors"])   # held while the other is found; built below
	picks.sort_custom(func(a, b): return a["rect"].position.x < b["rect"].position.x)
	_dorm(L, "west_dorm", "West Dormitory", picks[0]["rect"], picks[0]["side"], rng)
	_dorm(L, "east_dorm", "East Dormitory", picks[1]["rect"], picks[1]["side"], rng)

	# ---- the Prior and the Elders, near the Hall and as deep as can be.
	var hc := hall.get_center()
	var near_hall := func(r: Rect2i, side: String) -> float:
		return 2.0 * _d(L, r.get_center()) - float((r.get_center() - hc).length()) / 18.0 + _side_pref(side) + rng.randf() * 0.4
	var prior_size := Vector2i(rng.randi_range(9, 11), rng.randi_range(6, 7))
	if not _place(L, rng, "prior_quarters", prior_size, ["S", "E", "W"], near_hall, false):
		last_fail = "no room for the Prior's quarters"
		return {}
	var elder_size := Vector2i(rng.randi_range(10, 12), rng.randi_range(7, 8))
	if not _place(L, rng, "elders_court", elder_size, ["S", "E", "W"], near_hall, false):
		last_fail = "no room for the Elders' Court"
		return {}

	# ---- the Medicine Hall and room for herb beds before optional buildings compete for land.
	sat = _sat_pair(L)
	var plot_score := func(r: Rect2i, _s: String) -> float:
		return -absf(_d(L, r.get_center()) - 0.6) + rng.randf() * 0.5
	var plot := _best_rect(L, sat, MEDICINE_HALL_SIZE + Vector2i(2, 2), [""], plot_score, rng, Callable(), false)
	L["spare_plot"] = Rect2i()
	if plot.is_empty() and (require_medicine or _attempt < 8):
		last_fail = "no room for the Medicine Hall" if require_medicine else "no spare plot for a later building"
		return {}
	if not plot.is_empty():
		var pr: Rect2i = plot["rect"]
		for y in range(pr.position.y, pr.end.y):
			for x in range(pr.position.x, pr.end.x):
				_reserve(L, Vector2i(x, y), 2)
		var r := pr.grow(-1)
		if require_medicine:
			_build_medicine_hall(L, r)
		else:
			L["spare_plot"] = r

	# ---- the god's extra buildings, as many as fit.
	var extras := _choose_extras(rng, build_w, wealth)
	# The Hall of Swords: on some temples (decided from the seed without drawing from rng, so other
	# temples are laid out exactly as before), and always when the New Game screen sends a sword there.
	var hall_rng := RandomNumberGenerator.new()
	hall_rng.seed = hash([rng.seed, "sword_hall"])
	if bool(opts.get("sword_hall", false)) or hall_rng.randf() < 0.3:
		extras.push_front("sword_hall")
	if specials.has("library_tower") and not extras.has("library_tower"):
		extras.push_front("library_tower")
	# Fallen-in halls: one on a poor temple, two or three when the temple is half in ruins.
	var ruined_set := {}
	var n_ruined := 0
	if traits["character"] == "ruined":
		n_ruined = 2 + (1 if rng.randf() < 0.5 else 0)
	elif wealth < 0.35 or (traits["character"] == "worn" and rng.randf() < 0.4):
		n_ruined = 1
	var indoor: Array = extras.filter(func(b): return not BUILDINGS[b].get("outdoor", false) and b != "sword_hall")
	while n_ruined > 0 and not indoor.is_empty():
		var pick_b: String = indoor[rng.randi_range(0, indoor.size() - 1)]
		ruined_set[pick_b] = true
		indoor.erase(pick_b)
		n_ruined -= 1
	var outdoor: Array = []
	for b in extras:
		var def: Dictionary = BUILDINGS[b]
		if def.get("outdoor", false):
			outdoor.append(b)
			continue
		var size := Vector2i(rng.randi_range(9, 12), rng.randi_range(7, 9))
		if def.get("small", false):
			size = Vector2i(7, 6)
		var partner: String = def.get("pair", "")
		var pc := Vector2i(-99, -99)
		if L["rooms"].has(partner):
			var prc: Vector2i = L["rooms"][partner]["rect"].get_center()
			pc = Vector2i(mirror_x.call(prc.x), prc.y)
		var high: bool = def.get("high", false) or b == "ancestor_hall"
		var front: bool = b == "guest_house" or b == "gate_office" or b == "bell_tower" or b == "drum_tower"
		var extra_score := func(r: Rect2i, side: String) -> float:
			var d := _d(L, r.get_center())
			var s := (1.6 * d if high else 0.0) + (1.6 * (1.0 - d) if front else 0.0) + _side_pref(side) + rng.randf() * 0.8
			if pc.x > -99:
				s -= float((r.get_center() - pc).length()) / (8.0 if sym else 20.0)
			return s
		if not _place(L, rng, b, size, ["S", "E", "W", "N"], extra_score, ruined_set.has(b)) and not def.get("small", false):
			_place(L, rng, b, Vector2i(8, 7), ["S", "E", "W", "N"], extra_score, ruined_set.has(b))   # a smaller one squeezed in

	# ---- a pond (on the gate's axis if there is room), then gardens, groves and graves.
	if has_pond:
		_place_pond(L, rng, zigzag, ax0, ax1)
	for b in outdoor:
		_place_area(L, rng, b)
	# A temple half in ruins has at least two fallen-in halls among whatever got built.
	if traits["character"] == "ruined":
		var have := 0
		var spare: Array = []
		for id in L["rooms"].keys():
			if L["rooms"][id].get("ruined", false):
				have += 1
			elif BUILDINGS.has(id) and id not in ["prior_quarters", "elders_court", "sword_hall"] and not BUILDINGS[id].get("outdoor", false):
				spare.append(id)
		spare.sort()
		while have < 2 and not spare.is_empty():
			var id: String = spare.pop_at(rng.randi_range(0, spare.size() - 1))
			L["rooms"][id]["ruined"] = true
			L["rooms"][id]["name"] = str(L["rooms"][id]["name"]) + " (ruined wing)"
			have += 1
	# The temple's rare places (temple_traits.gd), each where it belongs.
	for sp in specials:
		if sp != "library_tower":
			_place_special(L, rng, sp, traits)

	# ---- the spirit wall, side gate and watch posts.
	if has_spirit_wall:
		var sw: Array = []
		for x in range(cx - 3, cx + 3):
			sw.append(Vector2i(x, h - 4))
		for t in sw:
			_put(L, t, WALL)
			L["objects"][t] = "spirit_wall"
		L["spirit_wall"] = sw
	if side_gate:
		_side_gate(L, rng)
	elif traits["back_path"]:
		_side_gate(L, rng, "Back Path Gate")
	if watch_posts:
		for t in [Vector2i(cx - 6, h - 2), Vector2i(cx + 5, h - 2)]:
			if _kind(L, t) == GROUND and not L["objects"].has(t):
				_solid(L, "watch_post", [t])
	_annexes(L, rng, traits)
	_garden_pavilions(L, rng, traits)
	_scatter_trees(L, rng)

	# ---- terraces climbing the slope, worn paths, the Guardian Array.
	var chance := 0.75 if site == "peak" or site == "cliff" else 0.35
	if plan_id == "climb":
		chance += 0.2
	_terraces(L, rng, chance)
	_paths(L)
	_place_array_nodes(L, rng)
	L["notes"].append("The grounds were built up from %d blocks of land, %d buildings in all." % [L["pieces"].size(), L["rooms"].size()])
	L.erase("res")
	L.erase("_depth")
	L.erase("_needs")
	L["feng_shui"] = analyse_feng_shui(L)
	_story_spots(L)
	L["notes"].append(TempleTraits.describe(traits))
	return L


## Which plan this god's temple follows: the god's domains, then the site, then luck.
static func _pick_plan(rng: RandomNumberGenerator, god: Dictionary, site: String, forced: String) -> String:
	if PLANS.has(forced):
		return forced
	var pw := {}
	for k in PLANS.keys():
		pw[k] = 0.8
	var doms: Array = god.get("domains", [])
	for i in doms.size():
		for k in PLAN_DOMAINS.keys():
			if doms[i] in PLAN_DOMAINS[k]:
				pw[k] += 2.5 if i == 0 else 1.0
	match site:
		"peak", "cliff":
			pw["climb"] += 1.5
		"riverside", "lakeside":
			pw["sprawl"] += 1.0
			pw["wings"] += 1.0
		"forest":
			pw["sprawl"] += 1.0
			pw["cluster"] += 1.0
		"valley":
			pw["axial"] += 0.5
			pw["sprawl"] += 0.5
	return _pick(rng, pw, "axial")


# ---------------------------------------------------------------- 1. the footprint

static func _footprint(rng: RandomNumberGenerator, plan: Dictionary, target: int, sym: bool) -> Dictionary:
	var cells := {}
	var pieces: Array = []
	var gc := NC / 2 - 1 if sym else rng.randi_range(1, NC - 3)
	# The first block holds the Mountain Gate, in the bottom row.
	var first: Array = [Vector2i(gc, NC - 2), Vector2i(gc + 1, NC - 2), Vector2i(gc, NC - 1), Vector2i(gc + 1, NC - 1)]
	for c in first:
		cells[c] = true
	pieces.append({"shape": "O", "cells": first})
	var gate_x := float(gc) + 0.5
	var guard := 0
	while cells.size() < target and guard < 200:
		guard += 1
		var shape_name: String = _pick(rng, plan["pieces"], "O")
		var shape := _orient(PIECES[shape_name], rng.randi_range(0, 3), rng.randf() < 0.5)
		var frontier := {}
		for c in cells.keys():
			for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var f: Vector2i = c + off
				if not cells.has(f) and f.x >= 0 and f.y >= 0 and f.x < NC and f.y < NC:
					frontier[f] = true
		var best: Array = []
		var best_s := -INF
		for f in frontier.keys():
			for anchor in shape:
				var placed: Array = shape.map(func(p): return p - anchor + f)
				if sym:
					var both := {}
					for p in placed:
						both[p] = true
						both[Vector2i(NC - 1 - p.x, p.y)] = true
					placed = both.keys()
				if not _piece_fits(placed, cells, plan):
					continue
				var s := _piece_score(placed, cells, plan, gate_x) + rng.randf() * 1.2
				if s > best_s:
					best_s = s
					best = placed
		if best.is_empty():
			continue
		for p in best:
			cells[p] = true
		pieces.append({"shape": shape_name, "cells": best})
	# Holes left between blocks become part of the grounds (no rock islands inside the walls).
	var outside := {}
	var q: Array = [Vector2i(-1, -1)]
	outside[Vector2i(-1, -1)] = true
	while not q.is_empty():
		var t: Vector2i = q.pop_back()
		for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var nn: Vector2i = t + off
			if nn.x < -1 or nn.y < -1 or nn.x > NC or nn.y > NC or outside.has(nn) or cells.has(nn):
				continue
			outside[nn] = true
			q.append(nn)
	for y in NC:
		for x in NC:
			var c := Vector2i(x, y)
			if not cells.has(c) and not outside.has(c):
				cells[c] = true
	return {"cells": cells, "pieces": pieces, "gate_cell": gc}


static func _orient(shape: Array, rot: int, flip: bool) -> Array:
	var out: Array = []
	for p in shape:
		var v: Vector2i = p
		if flip:
			v = Vector2i(-v.x, v.y)
		for _r in rot:
			v = Vector2i(-v.y, v.x)
		out.append(v)
	return out


static func _piece_fits(placed: Array, cells: Dictionary, plan: Dictionary) -> bool:
	var lo := Vector2i(NC, NC)
	var hi := Vector2i(-1, -1)
	for c in cells.keys():
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	for p in placed:
		if p.x < 0 or p.y < 0 or p.x >= NC or p.y >= NC or cells.has(p):
			return false
		lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
		hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
	return hi.x - lo.x + 1 <= int(plan["max_w"]) and hi.y - lo.y + 1 <= int(plan["max_h"])


static func _piece_score(placed: Array, cells: Dictionary, plan: Dictionary, gate_x: float) -> float:
	var touching := 0
	var my := 0.0
	var side := 0.0
	for p in placed:
		for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if cells.has(p + off):
				touching += 1
		my += float(p.y)
		side += absf(float(p.x) - gate_x)
	my /= float(placed.size())
	side /= float(placed.size())
	return float(plan["compact"]) * float(touching) / float(placed.size()) * 2.0 \
		+ float(plan["up"]) * (1.0 - my / float(NC - 1)) * 2.0 \
		+ float(plan["side"]) * side / float(NC) * 2.0


# ---------------------------------------------------------------- 2. placing things

static func _reserve(L: Dictionary, t: Vector2i, v: int) -> void:
	if t.x >= 0 and t.y >= 0 and t.x < GRID_W and t.y < GRID_H and _kind(L, t) == GROUND:
		L["res"][_i(t)] = maxi(L["res"][_i(t)], v)


static func _mark_room(L: Dictionary, r: Rect2i, doors: Array) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			L["res"][_i(Vector2i(x, y))] = 1
	for d in doors:
		var f := _door_front(r, d)
		L["_needs"].append(f)


static func _door_front(r: Rect2i, d: Vector2i) -> Vector2i:
	if d.y == r.end.y - 1:
		return d + Vector2i(0, 1)
	if d.y == r.position.y:
		return d + Vector2i(0, -1)
	if d.x == r.end.x - 1:
		return d + Vector2i(1, 0)
	return d + Vector2i(-1, 0)


## Steps from the gate, 0 at the gate and 1 at the deepest corner of the grounds.
static func _depth_map(L: Dictionary, start: Vector2i) -> Dictionary:
	var dist := {start: 0}
	var q: Array = [start]
	var head := 0
	var far := 1
	while head < q.size():
		var t: Vector2i = q[head]
		head += 1
		for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var nn: Vector2i = t + off
			if dist.has(nn) or _kind(L, nn) != GROUND:
				continue
			dist[nn] = dist[t] + 1
			far = maxi(far, dist[nn])
			q.append(nn)
	return {"dist": dist, "far": far}


static func _d(L: Dictionary, t: Vector2i) -> float:
	var dm: Dictionary = L["_depth"]
	return float(dm["dist"].get(t, 0)) / float(dm["far"])


static func _side_pref(side: String) -> float:
	match side:
		"S":
			return 0.35
		"N":
			return -0.35
	return 0.0


## Summed-area tables: "inner" counts tiles a building can't stand on, "ring" counts tiles that
## can't sit right next to one (another building, rock, water, a solid thing).
static func _sat_pair(L: Dictionary) -> Dictionary:
	var inner := PackedInt32Array()
	var ring := PackedInt32Array()   # what a building wants clear space from (not the mountain beyond the wall)
	var W1 := GRID_W + 1
	inner.resize(W1 * (GRID_H + 1))
	ring.resize(W1 * (GRID_H + 1))
	for y in GRID_H:
		var ra := 0
		var rb := 0
		for x in GRID_W:
			var i := y * GRID_W + x
			var k: int = L["kind"][i]
			var rs: int = L["res"][i]
			ra += 1 if (k != GROUND or rs != 0) else 0
			rb += 1 if (k == SOLID or k == WATER or rs == 1 or (k == FLOOR) or (k == WALL and L["room_ids"][i] != "courtyard")) else 0
			inner[(y + 1) * W1 + x + 1] = inner[y * W1 + x + 1] + ra
			ring[(y + 1) * W1 + x + 1] = ring[y * W1 + x + 1] + rb
	return {"inner": inner, "ring": ring}


static func _sat_sum(sat: PackedInt32Array, r: Rect2i) -> int:
	var W1 := GRID_W + 1
	var x0 := clampi(r.position.x, 0, GRID_W)
	var y0 := clampi(r.position.y, 0, GRID_H)
	var x1 := clampi(r.end.x, 0, GRID_W)
	var y1 := clampi(r.end.y, 0, GRID_H)
	return sat[y1 * W1 + x1] - sat[y0 * W1 + x1] - sat[y1 * W1 + x0] + sat[y0 * W1 + x0]


static func _rect_free(sat: PackedInt32Array, r: Rect2i) -> bool:
	if r.position.x < 0 or r.position.y < 0 or r.end.x > GRID_W or r.end.y > GRID_H:
		return false
	return _sat_sum(sat, r) == 0


## Best spot for a rect: free inside, nothing walled-in right around it (unless `ring` is false),
## a clear tile outside each door, and every door already placed still reachable from the gate.
## Returns {rect, side, doors} or {}.
static func _best_rect(L: Dictionary, sat: Dictionary, size: Vector2i, sides: Array, scorer: Callable, rng: RandomNumberGenerator, door_fn: Callable, ring := true, gap := 3) -> Dictionary:
	var w: int = L["w"]
	var h: int = L["h"]
	var cands: Array = []
	for y in range(1, h - size.y):
		for x in range(1, w - size.x):
			var r := Rect2i(x, y, size.x, size.y)
			if not _rect_free(sat["inner"], r):
				continue
			if ring and _sat_sum(sat["ring"], r.grow(gap)) != 0:
				continue
			for side in sides:
				var doors: Array = door_fn.call(r, side) if door_fn.is_valid() else []
				var ok := true
				for d in doors:
					var f := _door_front(r, d)
					var f2 := _door_front(Rect2i(r.position - Vector2i(1, 1), r.size + Vector2i(2, 2)), f)
					if _kind(L, f) != GROUND or L["res"][_i(f)] == 1 or _kind(L, f2) != GROUND or L["res"][_i(f2)] == 1:
						ok = false
				if ok:
					cands.append([scorer.call(r, side), r, side, doors])
	if cands.is_empty() and ring:
		# Nowhere with that much space all round: ask for less, and at the last let it stand
		# wall to wall with a neighbour.
		if gap > 1:
			return _best_rect(L, sat, size, sides, scorer, rng, door_fn, true, gap - 1)
		return _best_rect(L, sat, size, sides, scorer, rng, door_fn, false)
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for k in mini(cands.size(), 10):
		var c: Array = cands[k]
		if _keeps_reach(L, c[1], c[3]):
			return {"rect": c[1], "side": c[2], "doors": c[3]}
	return {}


## Would a building on r (open only at its doors) cut any door or the yard off from the gate?
static func _keeps_reach(L: Dictionary, r: Rect2i, doors: Array) -> bool:
	var start: Vector2i = L["spots"]["GATE_INSIDE"]
	var seen := {start: true}
	var q: Array = [start]
	while not q.is_empty():
		var t: Vector2i = q.pop_back()
		for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var nn: Vector2i = t + off
			if seen.has(nn) or r.has_point(nn):
				continue
			if _kind(L, nn) != GROUND or L["res"][_i(nn)] == 1:
				continue
			seen[nn] = true
			q.append(nn)
	for t in L["_needs"]:
		if not seen.has(t):
			return false
	for d in doors:
		if not seen.has(_door_front(r, d)):
			return false
	return true


static func _std_door(r: Rect2i, side: String) -> Vector2i:
	match side:
		"S":
			return Vector2i(r.position.x + r.size.x / 2, r.end.y - 1)
		"N":
			return Vector2i(r.position.x + r.size.x / 2, r.position.y)
		"E":
			return Vector2i(r.end.x - 1, r.position.y + r.size.y / 2)
	return Vector2i(r.position.x, r.position.y + r.size.y / 2)


## Finds a spot for building b and builds it. Returns false if nowhere fits.
static func _place(L: Dictionary, rng: RandomNumberGenerator, b: String, size: Vector2i, sides: Array, scorer: Callable, ruined: bool) -> bool:
	var sat := _sat_pair(L)
	var pick := _best_rect(L, sat, size, sides, scorer, rng, func(r: Rect2i, side: String) -> Array: return [_std_door(r, side)])
	if pick.is_empty():
		return false
	_place_building(L, rng, b, pick["rect"], pick["doors"], ruined)
	_mark_room(L, pick["rect"], pick["doors"])
	return true


static func _choose_extras(rng: RandomNumberGenerator, build_w: Dictionary, wealth: float) -> Array:
	var pool := {}
	for k in build_w.keys():
		if BUILDINGS.has(k) and float(build_w[k]) > 0.0 and k != "prior_quarters" and k != "elders_court":
			pool[k] = float(build_w[k])
	var out: Array = []
	if float(pool.get("scripture_pavilion", 0.0)) > 1.0 or rng.randf() < 0.75:
		out.append("scripture_pavilion")
	pool.erase("scripture_pavilion")
	var want := 3 + int(wealth * 4.0) + rng.randi_range(0, 2)
	# What the god wants most is built first, so it gets the room.
	var by_weight: Array = []
	while out.size() + by_weight.size() < want and not pool.is_empty():
		var b: String = _pick(rng, pool, "")
		if b == "":
			break
		by_weight.append([float(pool[b]), b])
		pool.erase(b)
		var partner: String = BUILDINGS[b].get("pair", "")
		if partner != "" and pool.has(partner):
			by_weight.append([float(pool[partner]) - 0.001, partner])
			pool.erase(partner)
	by_weight.sort_custom(func(a, c): return a[0] > c[0])
	var first: Array = by_weight.filter(func(e): return e[0] > 2.0).map(func(e): return e[1])
	var rest: Array = by_weight.filter(func(e): return e[0] <= 2.0).map(func(e): return e[1])
	return first + out + rest


static func _build_hall(L: Dictionary, rng: RandomNumberGenerator, hall: Rect2i, weights: Dictionary) -> void:
	var hw := hall.size.x
	var ax0 := hall.position.x + hw / 2 - 1
	var ax1 := ax0 + 1
	var y_main := hall.position.y
	var hall_doors := [Vector2i(ax0, hall.end.y - 1), Vector2i(ax1, hall.end.y - 1)]
	_room(L, "buddha_hall", "Hall of the Great Buddha", hall, hall_doors, Color(0.46, 0.31, 0.22), {"building": "main_hall", "look": _look(rng, "buddha_hall", float(L["wealth"]))})
	_mark_room(L, hall, hall_doors)
	_solid(L, "statue", [Vector2i(ax0, y_main + 1), Vector2i(ax1, y_main + 1)])
	_solid(L, "altar", [Vector2i(ax0, y_main + 2), Vector2i(ax1, y_main + 2)])
	L["spots"]["PRIOR_SPOT"] = Vector2i(ax0, y_main + 3)
	L["spots"]["INCENSE_SPOT"] = Vector2i(ax0 - 1, y_main + 2)
	var cushion_rows := [y_main + 4, y_main + 6]
	if hall.size.y >= 11:
		cushion_rows.append(y_main + 8)
	for cy in cushion_rows:
		for x in range(hall.position.x + 2, hall.end.x - 2):
			if cy == y_main + 8 and (x == ax0 or x == ax1):
				continue
			var c := Vector2i(x, cy)
			L["cushions"].append(c)
			L["objects"][c] = "cushion"
	# Pillars down both sides of a wide hall.
	if hw >= 16:
		for py in [y_main + 3, y_main + 7]:
			if py < hall.end.y - 1:
				_solid(L, "pillar", [Vector2i(hall.position.x + 1, py), Vector2i(hall.end.x - 2, py)])
	var behind := Vector2i(ax1, y_main - 1)
	if _kind(L, behind) == GROUND and rng.randf() < 0.25 + float(weights.get("event", {}).get("secret_passage", 0.0)) * 0.3:
		var sd := Vector2i(ax1, y_main)
		_put(L, sd, FLOOR)
		L["room_ids"][_i(sd)] = "buddha_hall"
		L["objects"][sd] = "secret_door"
		L["secret_door"] = sd
		L["notes"].append("A loose panel behind the statue opens onto the grounds behind the Hall. Almost nobody knows.")


## The training yard: incense burner and notice board at its head, rows of training spots below.
static func _build_yard(L: Dictionary, rng: RandomNumberGenerator, r: Rect2i, big: bool) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_reserve(L, Vector2i(x, y), 2)
	var yx := r.position.x + r.size.x / 2 - 1
	var y0 := r.position.y
	L["spots"]["BURNER"] = Vector2i(yx, y0 + 1)
	L["spots"]["BOARD"] = Vector2i(yx, y0 + 3)
	L["spots"]["BOARD_FRONT"] = Vector2i(yx, y0 + 4)
	_solid(L, "burner", [L["spots"]["BURNER"]])
	_solid(L, "board", [L["spots"]["BOARD"]])
	for ty in [y0 + 6, y0 + 8, y0 + 10]:
		for tx in range(r.position.x + 1, r.end.x - 1, 2):
			L["training_spots"].append(Vector2i(tx, ty))
	L["spots"]["DUEL_SPOT_A"] = Vector2i(yx, y0 + 8)
	L["spots"]["DUEL_SPOT_B"] = Vector2i(yx + 1, y0 + 8)
	L["labels"].append({"text": "Great Training Yard" if big else "Training Yard", "tile": Vector2i(r.position.x + 1, y0 + 5), "size": 13, "dark": true})
	var well := Vector2i(r.end.x - 1, y0 + 2) if rng.randf() < 0.5 else Vector2i(r.position.x, y0 + 2)
	L["spots"]["WELL"] = well
	L["spots"]["WELL_SIDE"] = well + Vector2i(0, 1)
	_solid(L, "well", [well])
	L["_needs"].append_array([L["spots"]["BOARD_FRONT"], L["spots"]["WELL_SIDE"], L["spots"]["DUEL_SPOT_A"]])
	L["areas"].append({"id": "training_yard", "name": "Great Training Yard" if big else "Training Yard", "rect": r})


static func _place_building(L: Dictionary, rng: RandomNumberGenerator, b: String, r: Rect2i, doors: Array, ruined: bool) -> void:
	var def: Dictionary = BUILDINGS[b]
	var name: String = def["name"]
	var floor_col: Color = def["floor"]
	floor_col = floor_col.lerp(Color(rng.randf(), rng.randf(), rng.randf()), 0.06)
	if ruined:
		name += " (ruined wing)"
		floor_col = floor_col.darkened(0.3)
		L["notes"].append("The %s burned in a fire years ago and was never properly rebuilt." % def["name"])
	_room(L, b, name, r, doors, floor_col, {"building": b, "ruined": ruined, "look": _look(rng, b, float(L["wealth"]))})
	if b == "elders_court":
		_elders_court(L, r)
		return
	_furnish(L, rng, b, def, r, doors)
	if b == "prior_quarters":
		var bed := r.position + Vector2i(2, 2)
		if L["objects"].has(bed):
			_put(L, bed, FLOOR)
		L["objects"][bed] = "bed"
		L["prior_bed"] = {"tile": bed, "dorm": b}


## A building's own look: roof form, ridge ornament, pillar colour, how its furniture is set out.
static func _look(rng: RandomNumberGenerator, b: String, wealth: float) -> Dictionary:
	var roofs := ROOF_FORMS.duplicate()
	if b != "buddha_hall" and wealth < 0.6:
		roofs.erase("double_eave")
	var roof: String = roofs[rng.randi_range(0, roofs.size() - 1)]
	if b == "buddha_hall" and wealth >= 0.5:
		roof = "double_eave"
	return {
		"roof": roof,
		"ridge": RIDGES[rng.randi_range(0, RIDGES.size() - 1)] if wealth > 0.25 else "plain",
		"pillars": PILLARS[rng.randi_range(0, PILLARS.size() - 1)],
		"furnish": FURNISH[rng.randi_range(0, FURNISH.size() - 1)],
		"weathered": snappedf(clampf(1.0 - wealth + rng.randf_range(-0.2, 0.2), 0.0, 1.0), 0.01),
	}


static func _dorm_door(r: Rect2i, side: String) -> Vector2i:
	match side:
		"S":
			return Vector2i(r.position.x + 3, r.end.y - 1)
		"N":
			return Vector2i(r.position.x + 3, r.position.y)
		"E":
			return Vector2i(r.end.x - 1, r.position.y + 4)
	return Vector2i(r.position.x, r.position.y + 4)


## Eight beds: a row of four along one wall, two pairs across the room. The beds keep clear of the door.
static func _dorm(L: Dictionary, id: String, name: String, r: Rect2i, side: String, rng: RandomNumberGenerator) -> void:
	var door := _dorm_door(r, side)
	var mirror := side == "E"
	_room(L, id, name, r, [door], Color(0.43, 0.36, 0.27), {"building": "dormitory", "look": _look(rng, "dormitory", float(L["wealth"]))})
	var sx := r.size.x
	var sy := r.size.y
	var rels := [Vector2i(1, 1), Vector2i(1, 3), Vector2i(1, 5), Vector2i(1, 7),
		Vector2i(sx / 2, 1), Vector2i(sx / 2, sy - 3), Vector2i(sx - 3, 1), Vector2i(sx - 3, sy - 3)]
	for rel in rels:
		var x: int = (sx - 1 - rel.x) if mirror else rel.x
		var t := r.position + Vector2i(x, rel.y)
		L["beds"].append({"tile": t, "dorm": id})
		L["objects"][t] = "bed"
	# A chest at the foot of the room for everyone's things.
	var chest := r.position + Vector2i(sx / 2 + (1 if not mirror else -1), sy / 2)
	if not L["objects"].has(chest):
		L["objects"][chest] = "chest"


static func _place_pond(L: Dictionary, rng: RandomNumberGenerator, zigzag: bool, ax0: int, ax1: int) -> void:
	var size := Vector2i(rng.randi_range(6, 8), rng.randi_range(4, 5))
	var sat := _sat_pair(L)
	var pond_score := func(r: Rect2i, _s: String) -> float:
		var on_axis := r.position.x < ax0 - 1 and r.end.x > ax1 + 1
		return (2.0 if on_axis else 0.0) + (1.0 - _d(L, r.get_center())) + rng.randf() * 0.5
	var pick := _best_rect(L, sat, size, [""], pond_score, rng, Callable(), true)
	if pick.is_empty():
		return
	var r: Rect2i = pick["rect"]
	var on_axis := r.position.x < ax0 - 1 and r.end.x > ax1 + 1
	var bx0 := ax0 if on_axis else r.position.x + r.size.x / 2 - 1
	var bridge: Array = []
	if zigzag:
		var mid := r.position.y + r.size.y / 2
		for y in range(mid, r.end.y):
			bridge.append(Vector2i(bx0 - 2, y))
		for x in range(bx0 - 2, bx0 + 4):
			bridge.append(Vector2i(x, mid))
		for y in range(r.position.y, mid + 1):
			bridge.append(Vector2i(bx0 + 3, y))
	else:
		for y in range(r.position.y, r.end.y):
			bridge.append(Vector2i(bx0, y))
			bridge.append(Vector2i(bx0 + 1, y))
	var bset := {}
	for t in bridge:
		if r.has_point(t):
			bset[t] = true
	var snap := _snapshot(L)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			if not bset.has(t):
				_put(L, t, WATER)
	for t in bset.keys():
		L["objects"][t] = "bridge"
	if not _reach_ok(L):
		_restore(L, snap)
		return
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_reserve(L, Vector2i(x, y), 2)
	L["bridge"] = bset.keys()
	L["bridge_kind"] = "zigzag" if zigzag else "straight"
	L["areas"].append({"id": "pond", "name": "Lotus Pond", "rect": r})
	L["labels"].append({"text": "Lotus Pond", "tile": Vector2i(r.end.x, r.position.y), "size": 12, "dark": true})


## Gardens, groves, graves: open-air places in whatever space is left.
static func _place_area(L: Dictionary, rng: RandomNumberGenerator, b: String) -> void:
	var size := Vector2i(rng.randi_range(7, 11), rng.randi_range(5, 8))
	var sat := _sat_pair(L)
	var area_score := func(r: Rect2i, _s: String) -> float:
		return rng.randf() + (_d(L, r.get_center()) if b == "cemetery" or b == "star_terrace" else 0.0)
	var pick := _best_rect(L, sat, size, [""], area_score, rng, Callable(), false)
	if pick.is_empty():
		return
	var snap := _snapshot(L)
	var n_areas: int = L["areas"].size()
	var n_labels: int = L["labels"].size()
	_area(L, rng, b, BUILDINGS[b]["name"], pick["rect"])
	if not _reach_ok(L):
		_restore(L, snap)
		L["areas"] = L["areas"].slice(0, n_areas)
		L["labels"] = L["labels"].slice(0, n_labels)
		return
	var r: Rect2i = pick["rect"]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_reserve(L, Vector2i(x, y), 2)


static func _reach_ok(L: Dictionary) -> bool:
	var seen := _flood(L, L["spots"]["GATE_INSIDE"])
	for t in L["_needs"]:
		if not seen.has(t):
			return false
	return validate(L).is_empty()


## A woodcutters' gate knocked through the east or west wall, straight onto open ground.
static func _side_gate(L: Dictionary, rng: RandomNumberGenerator, gate_name := "Woodcutters' Gate") -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var cands: Array = []
	for y in range(2, h - 2):
		for x in range(1, w - 1):
			var t := Vector2i(x, y)
			if _kind(L, t) != WALL or L["room_ids"][_i(t)] != "courtyard" or L["objects"].has(t):
				continue
			for dx in [-1, 1]:
				var out := t + Vector2i(dx, 0)
				var inn := t - Vector2i(dx, 0)
				if (out.x < 0 or out.x >= w or _kind(L, out) == ROCK) and _kind(L, inn) == GROUND and L["room_ids"][_i(inn)] == "courtyard" \
						and _kind(L, inn + Vector2i(-dx, 0)) == GROUND:
					cands.append([t, Vector2i(-dx, 0)])
	if cands.is_empty():
		return
	var c: Array = cands[rng.randi_range(0, cands.size() - 1)]
	var west: bool = c[1].x > 0
	L["gates"].append({"name": gate_name, "tiles": [c[0]], "dir": c[1], "main": false})
	if gate_name == "Woodcutters' Gate":
		L["notes"].append("A woodcutters' gate was knocked through the %s wall in a hurry." % ("west" if west else "east"))
	else:
		L["notes"].append("A narrow gate in the %s wall lets onto a back path few people use." % ("west" if west else "east"))


## A few trees and rocks in big empty stretches of the grounds.
static func _scatter_trees(L: Dictionary, rng: RandomNumberGenerator) -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var snap := _snapshot(L)
	for y in range(2, h - 2):
		for x in range(2, w - 2):
			var t := Vector2i(x, y)
			if rng.randf() > 0.035 or _kind(L, t) != GROUND or L["res"][_i(t)] != 0 or L["objects"].has(t):
				continue
			var open := true
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var nt := t + Vector2i(dx, dy)
					if _kind(L, nt) != GROUND or L["objects"].has(nt) or L["res"][_i(nt)] == 1:
						open = false
			if open:
				_solid(L, "tree" if rng.randf() < 0.75 else "rock", [t])
	if not _reach_ok(L):
		_restore(L, snap)


## Retaining walls across the grounds at block edges, with stairs through them: each side of
## one is a level higher than the other. A wall with no stairs on the gate's axis also blocks
## the straight line spirits like to travel.
static func _terraces(L: Dictionary, rng: RandomNumberGenerator, chance: float) -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var door_tiles := {}
	for room in L["rooms"].values():
		for d in room["doors"]:
			door_tiles[d] = true
	for k in range(1, h / CELL):
		var y := k * CELL - (1 if rng.randf() < 0.5 else 0)
		if y >= h - 6 or rng.randf() > chance:
			continue
		var snap := _snapshot(L)
		var runs: Array = []
		var cur: Array = []
		for x in range(0, w + 1):
			var t := Vector2i(x, y)
			var ok: bool = x < w and _kind(L, t) == GROUND and L["room_ids"][_i(t)] == "courtyard" and not L["objects"].has(t) and L["res"][_i(t)] != 2
			if ok:
				cur.append(t)
			elif not cur.is_empty():
				runs.append(cur)
				cur = []
		var wall_tiles: Array = []
		var steps: Array = []
		for run in runs:
			if run.size() <= 3:
				steps.append_array(run)
				continue
			var s := rng.randi_range(0, run.size() - 2)
			for i in run.size():
				var t: Vector2i = run[i]
				if i == s or i == s + 1 or door_tiles.has(t + Vector2i(0, 1)) or door_tiles.has(t + Vector2i(0, -1)):
					steps.append(t)
				else:
					wall_tiles.append(t)
		if wall_tiles.size() < 10:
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
		var nt: int = L["terraces"].size()
		L["notes"].append("The grounds climb the mountain in %d levels, joined by stairs." % (nt + 1))

static func _furnish(L: Dictionary, rng: RandomNumberGenerator, id: String, def: Dictionary, r: Rect2i, doors: Array) -> void:
	var inner := Rect2i(r.position + Vector2i(1, 1), r.size - Vector2i(2, 2))
	var near_door := func(t: Vector2i) -> bool:
		for d in doors:
			if absi(d.x - t.x) <= 1 and absi(d.y - t.y) <= 1:
				return true
		return false
	var wall_props: Array = def.get("wall", [])
	# How this particular building sets its things out (its look decides): along every wall,
	# in rows across the room with aisles at both ends, or in alcoves on the wall facing the door.
	var pattern: String = L["rooms"].get(id, {}).get("look", {}).get("furnish", "perimeter")
	if id == "prior_quarters" or inner.size.x < 5 or inner.size.y < 5:
		pattern = "perimeter"
	var door_side := ""
	if not doors.is_empty():
		var d0: Vector2i = doors[0]
		door_side = "S" if d0.y == r.end.y - 1 else ("N" if d0.y == r.position.y else ("E" if d0.x == r.end.x - 1 else "W"))
	if not wall_props.is_empty():
		var j := 0
		for y in range(inner.position.y, inner.end.y):
			for x in range(inner.position.x, inner.end.x):
				var edge := x == inner.position.x or y == inner.position.y or x == inner.end.x - 1 or y == inner.end.y - 1
				var t := Vector2i(x, y)
				var want := false
				match pattern:
					"rows":
						# Rows run across the room, away from the doors, with an aisle all round.
						want = not edge and (y - inner.position.y) % 2 == 1 and x > inner.position.x and x < inner.end.x - 1 \
							and not doors.any(func(d): return d.x == x or d.y == y) and y != inner.get_center().y
					"alcoves":
						var back := (door_side == "S" and y == inner.position.y) or (door_side == "N" and y == inner.end.y - 1) \
							or (door_side == "E" and x == inner.position.x) or (door_side == "W" and x == inner.end.x - 1)
						want = back and edge
					_:
						want = edge and (x + y) % 2 == 0
				if not want or near_door.call(t):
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
		_solid(L, "table", [m.call(Vector2i(x, 3))])
		if x < 7:
			_solid(L, "table", [m.call(Vector2i(x, 7))])
		var rows := [2, 4, 6, 8] if x < 7 else [2, 4]
		for y in rows:
			var s: Vector2i = m.call(Vector2i(x, y))
			L["seats"].append(s)
			L["objects"][s] = "seat"
		L["seat_across"][m.call(Vector2i(x, 2))] = m.call(Vector2i(x, 4))
		L["seat_across"][m.call(Vector2i(x, 4))] = m.call(Vector2i(x, 2))
		if x < 7:
			L["seat_across"][m.call(Vector2i(x, 6))] = m.call(Vector2i(x, 8))
			L["seat_across"][m.call(Vector2i(x, 8))] = m.call(Vector2i(x, 6))
	L["head_seats"] = [m.call(Vector2i(2, 2)), m.call(Vector2i(2, 4))]
	var kitchen_x := 0 if mirror else 7
	var kitchen := Rect2i(r.position + Vector2i(kitchen_x, 6), Vector2i(6, 6))
	_room(L, "kitchen", "Kitchen", kitchen, [m.call(Vector2i(10, 6))], Color(0.36, 0.31, 0.24),
		{"building": "kitchen", "shared_roof": "refectory"})
	_solid(L, "stove", [m.call(Vector2i(10, 10)), m.call(Vector2i(11, 10))])
	L["spots"]["COOK_SPOT"] = m.call(Vector2i(10, 9))
	L["spots"]["REFECTORY_ENTRY"] = m.call(Vector2i(11, 5))


static func _woodshed(L: Dictionary, r: Rect2i, mirror: bool) -> void:
	var m := func(rel: Vector2i) -> Vector2i:
		return r.position + Vector2i((r.size.x - 1 - rel.x) if mirror else rel.x, rel.y)
	_room(L, "woodshed", "Woodshed", r, [m.call(Vector2i(0, 3))], Color(0.36, 0.30, 0.22), {"building": "woodshed"})
	_solid(L, "woodpile", [m.call(Vector2i(5, 1)), m.call(Vector2i(6, 1)), m.call(Vector2i(6, 2))])
	_solid(L, "log", [m.call(Vector2i(5, 6))])
	# Three cabinets of four brooms along the back wall, and a chest of other tools (scripts/items/gear.gd).
	_solid(L, "broom_cabinet", [m.call(Vector2i(1, 1)), m.call(Vector2i(2, 1)), m.call(Vector2i(3, 1))])
	_solid(L, "tool_chest", [m.call(Vector2i(1, 6))])
	L["spots"]["HIDE_SPOT"] = m.call(Vector2i(4, 6))
	L["spots"]["NAP_SPOT"] = m.call(Vector2i(2, 5))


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


## Shared furnishing for the generated hall and the hand-built fallback map.
static func medicine_room(r: Rect2i, door: Vector2i, garden: Rect2i) -> Dictionary:
	var inner := r.grow(-1)
	var cabinet := Vector2i(inner.end.x - 1, inner.position.y)
	var furnace := cabinet + Vector2i(-2, 0)
	var cots: Array = []
	for x in range(inner.position.x, inner.end.x - 1):
		cots.append(Vector2i(x, inner.end.y - 1))
	return {"id": "medicine_hall", "name": "Medicine Hall", "rect": r,
		"doors": [door], "floor": Color(0.44, 0.38, 0.30), "building": "medicine_hall",
		"medicine": {"cots": cots, "cabinet": cabinet, "furnace": furnace,
			"brew": cabinet + Vector2i.DOWN, "refine": furnace + Vector2i.DOWN,
			"physician": cabinet + Vector2i.LEFT, "garden": garden}}


static func medicine_access_tiles(fixtures: Dictionary) -> Array:
	var tiles: Array = fixtures["cots"].duplicate()
	tiles.append_array([fixtures["brew"], fixtures["refine"], fixtures["physician"]])
	var garden: Rect2i = fixtures["garden"]
	for x in range(garden.position.x, garden.end.x):
		tiles.append(Vector2i(x, garden.position.y))
	return tiles


static func _build_medicine_hall(L: Dictionary, r: Rect2i) -> void:
	var door := _std_door(r, "S")
	var garden := Rect2i(r.position + Vector2i(1, -1), Vector2i(r.size.x - 2, 1))
	var def := medicine_room(r, door, garden)
	_room(L, def["id"], def["name"], r, [door], def["floor"], {"building": def["building"], "medicine": def["medicine"]})
	_mark_room(L, r, [door])
	var fixtures: Dictionary = def["medicine"]
	for t in fixtures["cots"]:
		L["objects"][t] = "cot"
	_solid(L, "herb_cabinet", [fixtures["cabinet"]])
	_solid(L, "pill_furnace", [fixtures["furnace"]])
	for x in range(garden.position.x, garden.end.x):
		L["_needs"].append(Vector2i(x, garden.position.y))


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


# ---------------------------------------------------------------- rare places (temple_traits.gd)

## How many tiles of r's side `side` sit against the grounds' outer wall with bare rock (or the
## map's edge) beyond: a place that backs onto the mountain or hangs over the drop.
static func _edge_touch(L: Dictionary, r: Rect2i, side: String) -> int:
	var n := 0
	var w: int = L["w"]
	var h: int = L["h"]
	var outer := func(wall_t: Vector2i, beyond: Vector2i) -> bool:
		if wall_t.x < 0 or wall_t.y < 0 or wall_t.x >= w or wall_t.y >= h or _kind(L, wall_t) != WALL:
			return false
		return beyond.x < 0 or beyond.y < 0 or beyond.x >= w or beyond.y >= h or _kind(L, beyond) == ROCK
	match side:
		"W":
			for y in range(r.position.y, r.end.y):
				if outer.call(Vector2i(r.position.x - 1, y), Vector2i(r.position.x - 2, y)):
					n += 1
		"E":
			for y in range(r.position.y, r.end.y):
				if outer.call(Vector2i(r.end.x, y), Vector2i(r.end.x + 1, y)):
					n += 1
		"N":
			for x in range(r.position.x, r.end.x):
				if outer.call(Vector2i(x, r.position.y - 1), Vector2i(x, r.position.y - 2)):
					n += 1
	return n


## A hot spring, a relic pagoda, a cave shrine, a waterfall ledge or a cliff lookout, placed
## where it makes sense (against the rock, over the drop, deep in the grounds) if there is room.
static func _place_special(L: Dictionary, rng: RandomNumberGenerator, sp: String, traits: Dictionary) -> void:
	var drop: String = traits.get("drop_side", "")
	var size := Vector2i(7, 6)
	var sides: Array = ["N", "E", "W"]
	match sp:
		"hot_spring":
			size = Vector2i(rng.randi_range(7, 8), 6)
		"pagoda":
			size = Vector2i(7, 7)
		"cave_shrine":
			size = Vector2i(6, 5)
		"waterfall_ledge":
			size = Vector2i(5, rng.randi_range(5, 7))
		"cliff_lookout":
			size = Vector2i(4, 5)
	var sat := _sat_pair(L)
	var score := func(r: Rect2i, _s: String) -> float:
		var edge := 0
		for sd in sides:
			edge = maxi(edge, _edge_touch(L, r, sd))
		var s := rng.randf() * 0.5
		match sp:
			"hot_spring":
				s += 1.2 * _d(L, r.get_center()) + 0.15 * float(edge)
			"pagoda":
				s += 1.5 * _d(L, r.get_center())
			"cave_shrine":
				s += 0.6 * float(edge) + 2.0 * _d(L, r.get_center())
			_:
				s += 0.8 * float(edge) + 0.5 * _d(L, r.get_center())
				for sd in ["E", "W"]:
					if sd == drop and _edge_touch(L, r, sd) >= 2:
						s += 3.0   # over the drop, if it can be
		return s
	var pick := _best_rect(L, sat, size, [""], score, rng, Callable(), false)
	if pick.is_empty():
		return
	var r: Rect2i = pick["rect"]
	var touch := 0
	var touch_side := ""
	for sd in sides:
		var tt := _edge_touch(L, r, sd)
		if tt > touch:
			touch = tt
			touch_side = sd
	if (sp == "cave_shrine" or sp == "waterfall_ledge" or sp == "cliff_lookout") and touch < 2:
		return   # these need the rock or the drop at their back
	if sp == "cliff_lookout" and touch_side == "N":
		return   # a lookout hangs over the drop at the side, not into the mountain behind
	var snap := _snapshot(L)
	var n_areas: int = L["areas"].size()
	var n_labels: int = L["labels"].size()
	var n_cush: int = L["cushions"].size()
	var n_danger: int = L["danger"].size()
	var name: String = TempleTraits.SPECIALS[sp]["name"]
	L["areas"].append({"id": sp, "name": name, "rect": r, "side": touch_side})
	L["labels"].append({"text": name, "tile": r.position, "size": 12, "dark": true})
	var inner := Rect2i(r.position + Vector2i(1, 1), r.size - Vector2i(2, 2))
	# "back" is the side against the rock or the drop; "front" faces into the grounds.
	var back_tiles: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			if (touch_side == "W" and x == r.position.x) or (touch_side == "E" and x == r.end.x - 1) or (touch_side == "N" and y == r.position.y):
				back_tiles.append(t)
	match sp:
		"hot_spring":
			var pool := Rect2i(inner.position + Vector2i(0, 1), Vector2i(inner.size.x, inner.size.y - 1))
			for y in range(pool.position.y, pool.end.y):
				for x in range(pool.position.x, pool.end.x):
					var t := Vector2i(x, y)
					var corner := (x == pool.position.x or x == pool.end.x - 1) and (y == pool.position.y or y == pool.end.y - 1)
					if not corner:
						_put(L, t, WATER)
			for x in range(inner.position.x, inner.end.x):
				var t := Vector2i(x, inner.position.y)
				if (x - inner.position.x) % 2 == 0:
					L["objects"][t] = "paving"
			_solid(L, "rock", [Vector2i(pool.position.x, pool.position.y), Vector2i(pool.end.x - 1, pool.end.y - 1)])
		"pagoda":
			var c := inner.get_center()
			var foot: Array = []
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					foot.append(c + Vector2i(dx, dy))
			_solid(L, "relic_pagoda", foot)
			for d in [Vector2i(-3, -2), Vector2i(3, -2), Vector2i(-3, 2), Vector2i(3, 2)]:
				var lt: Vector2i = c + d
				if r.has_point(lt) and _kind(L, lt) == GROUND:
					_solid(L, "lantern", [lt])
			for x in range(r.position.x + 1, r.end.x - 1):
				if not L["objects"].has(Vector2i(x, c.y + 2)):
					L["objects"][Vector2i(x, c.y + 2)] = "paving"
		"cave_shrine":
			for t in back_tiles:
				_solid(L, "cave_rock", [t])
			var mouth: Vector2i = back_tiles[back_tiles.size() / 2]
			L["objects"][mouth] = "cave_mouth"
			var altar := mouth + (Vector2i(1, 0) if touch_side == "W" else (Vector2i(-1, 0) if touch_side == "E" else Vector2i(0, 1)))
			_solid(L, "small_altar", [altar])
			for t in [altar + Vector2i(-1, 1), altar + Vector2i(1, 1)]:
				if r.has_point(t) and _kind(L, t) == GROUND and rng.randf() < 0.7:
					_solid(L, "rock", [t])
		"waterfall_ledge":
			for t in back_tiles:
				_solid(L, "waterfall", [t])
			for y in range(inner.position.y, inner.end.y, 2):
				var cx_ := r.position.x + (1 if touch_side == "W" else r.size.x - 2)
				var cu := Vector2i(cx_, y)
				if _kind(L, cu) == GROUND and not L["objects"].has(cu):
					L["objects"][cu] = "cushion"
					L["cushions"].append(cu)
			L["danger"].append({"id": sp, "kind": "waterfall", "name": name, "rect": r})
		"cliff_lookout":
			for t in back_tiles:
				if (t.y + t.x) % 2 == 0:
					_solid(L, "railing", [t])
			var seat := r.get_center()
			if _kind(L, seat) == GROUND:
				L["objects"][seat] = "cushion"
				L["cushions"].append(seat)
			L["danger"].append({"id": sp, "kind": "cliff", "name": name, "rect": r})
			traits["drop_side"] = touch_side   # the land falls away where the lookout is
	if not _reach_ok(L):
		_restore(L, snap)
		L["areas"] = L["areas"].slice(0, n_areas)
		L["labels"] = L["labels"].slice(0, n_labels)
		L["cushions"] = L["cushions"].slice(0, n_cush)
		L["danger"] = L["danger"].slice(0, n_danger)
		return
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_reserve(L, Vector2i(x, y), 2)


## Where the temple's stories happen: the loneliest place in the grounds becomes the hiding
## spot (secret meetings, a thief's cache, a body dragged out of sight), and the nap spot moves
## to the hot spring or the cliff lookout if the temple has one.
static func _story_spots(L: Dictionary) -> void:
	var seen := _flood(L, L["spots"]["GATE_INSIDE"])
	var dorms: Array = []
	for id in ["west_dorm", "east_dorm", "buddha_hall"]:
		if L["rooms"].has(id):
			dorms.append((L["rooms"][id]["rect"] as Rect2i).get_center())
	var walk_in := func(r: Rect2i) -> Vector2i:
		var best := Vector2i(-1, -1)
		var bd := -1.0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var t := Vector2i(x, y)
				if not seen.has(t) or _kind(L, t) != GROUND or L["objects"].has(t):
					continue
				var dd := 999.0
				for c in dorms:
					dd = minf(dd, float((t - c).length()))
				if dd > bd:
					bd = dd
					best = t
		return best
	var lonely_order := ["cave_shrine", "waterfall_ledge", "grove", "cemetery", "pagoda", "cliff_lookout", "herb_garden"]
	var best_area := {}
	for want in lonely_order:
		for a in L["areas"]:
			if a["id"] == want:
				best_area = a
				break
		if not best_area.is_empty():
			break
	if not best_area.is_empty():
		var t: Vector2i = walk_in.call(best_area["rect"])
		if t.x >= 0:
			L["spots"]["HIDE_SPOT"] = t
			L["secret_place"] = best_area["name"]
	for want in ["hot_spring", "cliff_lookout"]:
		for a in L["areas"]:
			if a["id"] == want:
				var t: Vector2i = walk_in.call(a["rect"])
				if t.x >= 0:
					L["spots"]["NAP_SPOT"] = t
					return


## Side wings on some buildings, so not every footprint is a plain rectangle: an annex against
## one wall, at an end (an L) or the middle (a T), open to the main room inside. Part of the same
## room, so it takes the same roof colours and fades with it. Strict temples add fewer.
static func _annexes(L: Dictionary, rng: RandomNumberGenerator, traits: Dictionary) -> void:
	var w: int = L["w"]
	var h: int = L["h"]
	var chance := 0.65
	match str(traits.get("order", "")):
		"strict":
			chance = 0.35
		"loose":
			chance = 0.85
	var ids: Array = L["rooms"].keys()
	ids.sort()
	for id in ids:
		if id == "courtyard":
			continue
		var def: Dictionary = L["rooms"][id]
		var r: Rect2i = def["rect"]
		if r.size.x < 5 or r.size.y < 5 or def.has("shared_roof") or rng.randf() > chance:
			continue
		var b: String = def.get("building", "")
		if b != "" and BUILDINGS.has(b) and BUILDINGS[b].get("small", false):
			continue
		var sides := ["N", "S", "E", "W"]
		for i in sides.size():
			var j := rng.randi_range(i, sides.size() - 1)
			var tmp: String = sides[i]
			sides[i] = sides[j]
			sides[j] = tmp
		for side in sides:
			var horiz: bool = side == "N" or side == "S"
			var span: int = r.size.x if horiz else r.size.y
			var width := rng.randi_range(4, mini(6, span - 1))
			var depth := rng.randi_range(4, 5)
			var at_end := rng.randf() < 0.6
			var off := 0 if at_end else (span - width) / 2
			if at_end and rng.randf() < 0.5:
				off = span - width
			var a: Rect2i
			match side:
				"N":
					a = Rect2i(r.position.x + off, r.position.y - depth + 1, width, depth)
				"S":
					a = Rect2i(r.position.x + off, r.end.y - 1, width, depth)
				"W":
					a = Rect2i(r.position.x - depth + 1, r.position.y + off, depth, width)
				_:
					a = Rect2i(r.end.x - 1, r.position.y + off, depth, width)
			if _annex_fits(L, r, a, def["doors"], w, h):
				if _add_annex(L, rng, id, r, a, side):
					break


static func _annex_fits(L: Dictionary, r: Rect2i, a: Rect2i, doors: Array, w: int, h: int) -> bool:
	if a.position.x < 2 or a.position.y < 2 or a.end.x > w - 2 or a.end.y > h - 4:
		return false
	for area in L["areas"]:
		if (area["rect"] as Rect2i).grow(1).intersects(a):
			return false
	for d in doors:
		if a.grow(1).has_point(d):
			return false
	# The annex and a ring around it stay clear: open ground only, nothing reserved or built.
	for y in range(a.position.y - 1, a.end.y + 1):
		for x in range(a.position.x - 1, a.end.x + 1):
			var t := Vector2i(x, y)
			if r.has_point(t):
				continue
			var i := _i(t)
			if _kind(L, t) != GROUND or L["room_ids"][i] != "courtyard" or L["objects"].has(t) or L["res"][i] == 2:
				return false
	return true


static func _add_annex(L: Dictionary, rng: RandomNumberGenerator, id: String, r: Rect2i, a: Rect2i, side: String) -> bool:
	var snap := _snapshot(L)
	var changed: Array = []
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			var t := Vector2i(x, y)
			if r.has_point(t):
				# the shared wall opens up between the main room and the annex, corners kept
				var inside_a := x > a.position.x and x < a.end.x - 1 and y > a.position.y and y < a.end.y - 1
				var along_x := side == "N" or side == "S"
				var mid := (x > a.position.x and x < a.end.x - 1) if along_x else (y > a.position.y and y < a.end.y - 1)
				if mid and not inside_a and _kind(L, t) == WALL:
					_put(L, t, FLOOR)
				continue
			var edge := x == a.position.x or y == a.position.y or x == a.end.x - 1 or y == a.end.y - 1
			_put(L, t, WALL if edge else FLOOR)
			changed.append([_i(t), L["room_ids"][_i(t)]])
			L["room_ids"][_i(t)] = id
	if not _reach_ok(L):
		_restore(L, snap)
		for c in changed:
			L["room_ids"][c[0]] = c[1]
		return false
	if not L["rooms"][id].has("annexes"):
		L["rooms"][id]["annexes"] = []
	L["rooms"][id]["annexes"].append(a)
	# a chest or a shelf in the far corner of the wing
	var inner := a.grow(-1)
	var far := Vector2i(inner.position.x if side == "W" else inner.end.x - 1, inner.position.y if side == "N" else inner.end.y - 1)
	if not r.has_point(far) and rng.randf() < 0.7:
		_solid(L, "chest" if rng.randf() < 0.5 else "shelf", [far])
		if not _reach_ok(L):
			_put(L, far, FLOOR)
			L["objects"].erase(far)
	return true


## Open round-roofed pavilions out in the grounds: a stone table under an eight-sided roof on posts,
## somewhere to sit out of the rain. Richer temples have more of them.
static func _garden_pavilions(L: Dictionary, rng: RandomNumberGenerator, traits: Dictionary) -> void:
	var want := 0
	var ch := str(traits.get("character", ""))
	var p := 0.35 if ch == "ruined" or ch == "humble" else 0.7
	if rng.randf() < p:
		want += 1
		if ch == "gilded" and rng.randf() < 0.6:
			want += 1
	if want == 0:
		return
	var w: int = L["w"]
	var h: int = L["h"]
	var cands: Array = []
	for y in range(4, h - 6):
		for x in range(3, w - 3):
			var ok := true
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var t := Vector2i(x + dx, y + dy)
					var i := _i(t)
					if _kind(L, t) != GROUND or L["room_ids"][i] != "courtyard" or L["objects"].has(t) or L["res"][i] == 2:
						ok = false
						break
				if not ok:
					break
			if ok:
				cands.append(Vector2i(x, y))
	var placed: Array = []
	for n in want:
		for tries in 30:
			if cands.is_empty():
				return
			var c: Vector2i = cands[rng.randi_range(0, cands.size() - 1)]
			var near := false
			for q in placed:
				if (q - c).length() < 10.0:
					near = true
			if near:
				continue
			_solid(L, "garden_pavilion", [c])
			if _reach_ok(L):
				placed.append(c)
				L["labels"].append({"text": "Pavilion", "tile": c + Vector2i(-1, -2), "size": 10, "dark": true})
				break
			_put(L, c, GROUND)
			L["objects"].erase(c)
