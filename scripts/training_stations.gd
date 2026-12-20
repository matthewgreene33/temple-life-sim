extends RefCounted
## Training stations around the temple grounds, beyond the stance tiles of the Training Yard.
##
##   Stance ground          the Training Yard's brass practice tiles (map.training_spots)
##   Wooden dummies         mu ren zhuang: strike the arms of a post man. Trains striking
##   Plum-blossom posts     mei hua zhuang: five posts in a quincunx, balance and step. Footwork
##   Stone weights          shi suo: stone padlocks swung and lifted. Strength
##
## Each kind is placed once, as a small cluster, somewhere in the open courtyard away from the yard
## and from each other, so training spreads across the grounds. The layout comes from its own seed,
## so the rest of a Season (and its replayed saves) is unchanged by where the stations go.
##
## At training time the Elder who leads the drill picks one kind for the day (elders.gd decides,
## choose_drill here gives the reasons). Training at that station while the Elder leads the drill
## earns the drill bonus.

## kind -> what it is, what it trains (cultivation.gd skills), the held pose, and what it reads as.
const KINDS := {
	"stances": {"name": "the stance ground", "short": "Stance ground", "skills": {"stance": 1.0, "striking": 0.6},
		"primary": "stance", "pose": "horse", "text": "Practising horse stance",
		"call": "Stances in the Training Yard. Knees low, backs straight!",
		"why": "their stances are wobbling"},
	"dummy": {"name": "the wooden dummies", "short": "Wooden dummy", "skills": {"striking": 1.0, "footwork": 0.3},
		"primary": "striking", "pose": "bow", "text": "Striking the wooden dummy",
		"call": "To the wooden dummies. Strike until the wood remembers you!",
		"why": "their strikes are soft as tofu"},
	"posts": {"name": "the plum-blossom posts", "short": "Plum-blossom posts", "skills": {"footwork": 1.0, "stance": 0.4},
		"primary": "footwork", "pose": "empty", "text": "Balancing on the plum-blossom posts",
		"call": "Up on the plum-blossom posts. Whoever falls, starts again!",
		"why": "their feet are clumsy"},
	"stones": {"name": "the stone weights", "short": "Stone weights", "skills": {"strength": 1.0, "stance": 0.3},
		"primary": "strength", "pose": "horse", "text": "Lifting the stone weights",
		"call": "To the stone weights. Lift with the legs, not the face!",
		"why": "their arms are noodles"},
}
## Which kinds suit which fighting families (martial_arts.gd), for the Elder's own taste.
const FAMILY_TASTE := {"fist": "dummy", "palm": "stones", "leg": "posts", "staff": "posts", "sword": "stances", "hidden": "dummy"}
## The objects the stations put on the map.
const OBJECTS := {"dummy": "dummy", "posts": "plum_post", "stones": "stone_lock"}


# ---------------------------------------------------------------- placing them

## Puts one cluster of each kind in the courtyard. Returns how many were placed.
static func place(map, season_seed: int) -> int:
	map.training_stations.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([season_seed, "training stations"])
	var key: Array = map._key_tiles()
	var base: Dictionary = map._reach(map.BOARD_FRONT)
	var need: Array = key.filter(func(t): return base.has(t))
	var blocked := {}
	for t in key:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				blocked[t + Vector2i(dx, dy)] = true
	for t in map.spare_plot_tiles():
		blocked[t] = true
	for a in map.areas:
		var r: Rect2i = a["rect"]
		r = r.grow(1)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				blocked[Vector2i(x, y)] = true
	var yard := _centre(map.training_spots) if not map.training_spots.is_empty() else Vector2(map.BOARD_FRONT)
	var free: Array = map.courtyard_tiles.filter(func(t): return base.has(t) and _free(map, t, blocked))
	free.sort()
	var sites: Array = [yard]
	var kinds := ["dummy", "posts", "stones"]
	Seeded.shuffle(kinds, rng)
	for kind in kinds:
		var scored: Array = []
		for t in free:
			var dy: float = Vector2(t).distance_to(yard)
			if dy < 5.0:
				continue
			var apart := 99.0
			for s in sites:
				apart = minf(apart, Vector2(t).distance_to(s))
			if apart < 6.0:
				continue
			# Near enough to walk to between chores, far enough to spread the training around.
			scored.append([-absf(dy - 11.0) + minf(apart, 14.0) * 0.5 + rng.randf() * 3.0, t])
		scored.sort_custom(func(a, b): return a[0] > b[0])
		var st := {}
		for shape in _shapes(kind):   # the full cluster anywhere that fits, before a smaller one
			for i in mini(scored.size(), 400):
				st = _try_cluster(map, kind, shape, scored[i][1], blocked, need)
				if not st.is_empty():
					break
			if not st.is_empty():
				break
		if st.is_empty():
			continue
		map.training_stations.append(st)
		sites.append(_centre(st["spots"]))
		for t in st["tiles"]:
			for dy2 in range(-1, 2):
				for dx2 in range(-1, 2):
					blocked[t + Vector2i(dx2, dy2)] = true
	map._rebuild_courtyard_list()
	return map.training_stations.size()


static func _centre(tiles: Array) -> Vector2:
	var c := Vector2.ZERO
	for t in tiles:
		c += Vector2(t)
	return c / maxf(1.0, float(tiles.size()))


static func _free(map, t: Vector2i, blocked: Dictionary) -> bool:
	return map.in_bounds(t) and not blocked.has(t) and not map.paths.has(t) and not map.objects.has(t) \
		and map.walkable(t) and map.kind[map.idx(t)] == map.GROUND and map.room_ids[map.idx(t)] == "courtyard"


## The shapes, largest first: solid objects with a practice tile in front, or walk-on objects.
static func _shapes(kind: String) -> Array:
	match kind:
		"dummy":   # dummies in a column, each with its practice tile to the east (strikes are side-on)
			return [{"solid": [Vector2i(0, 0), Vector2i(0, 2), Vector2i(0, 4)], "spots": [Vector2i(1, 0), Vector2i(1, 2), Vector2i(1, 4)]},
				{"solid": [Vector2i(0, 0), Vector2i(0, 2)], "spots": [Vector2i(1, 0), Vector2i(1, 2)]},
				{"solid": [Vector2i(0, 0)], "spots": [Vector2i(1, 0)]}]
		"posts":   # the five posts of a plum blossom
			return [{"walk": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(2, 2)], "box": Vector2i(3, 3)},
				{"walk": [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 0)], "box": Vector2i(3, 2)}]
		"stones":
			return [{"walk": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)], "box": Vector2i(3, 1)},
				{"walk": [Vector2i(0, 0), Vector2i(1, 0)], "box": Vector2i(2, 1)}]
	return []


static func _try_cluster(map, kind: String, shape: Dictionary, at: Vector2i, blocked: Dictionary, need: Array) -> Dictionary:
	var tiles: Array = []
	if shape.has("box"):
		for y in shape["box"].y:
			for x in shape["box"].x:
				tiles.append(at + Vector2i(x, y))
	else:
		# The dummies, their practice tiles, and a step of open ground all round.
		var last: int = int(shape["solid"].back().y)
		for y in range(-1, last + 2):
			for x in range(-1, 3):
				tiles.append(at + Vector2i(x, y))
	if not tiles.all(func(t): return _free(map, t, blocked)):
		return {}
	var st := {"kind": kind, "spots": [], "objects": [], "face": {}, "tiles": tiles}
	if shape.has("solid"):
		for i in shape["solid"].size():
			var obj: Vector2i = at + shape["solid"][i]
			var spot: Vector2i = at + shape["spots"][i]
			map.objects[obj] = OBJECTS[kind]
			map.kind[map.idx(obj)] = map.SOLID
			map.astar.set_point_solid(obj, true)
			st["objects"].append(obj)
			st["spots"].append(spot)
			st["face"][spot] = obj
		if not map._all_reachable(need + st["spots"]):
			for obj in st["objects"]:
				map.objects.erase(obj)
				map.kind[map.idx(obj)] = map.GROUND
				map.astar.set_point_solid(obj, false)
			return {}
	else:
		for o in shape["walk"]:
			var t: Vector2i = at + o
			map.objects[t] = OBJECTS[kind]
			st["objects"].append(t)
			st["spots"].append(t)
	return st


# ---------------------------------------------------------------- asking about them

## What kind of station a practice tile belongs to: "stances", "dummy", "posts", "stones" or "".
static func kind_at(map, t: Vector2i) -> String:
	if t in map.training_spots:
		return "stances"
	for st in map.training_stations:
		if t in st["spots"]:
			return st["kind"]
	return ""


## The station whose object (or practice tile) is at t, for menus and labels.
static func station_at(map, t: Vector2i) -> Dictionary:
	for st in map.training_stations:
		if t in st["spots"] or t in st["objects"]:
			return st
	return {}


static func spots_of(map, kind: String) -> Array:
	if kind == "stances":
		return map.training_spots
	var out: Array = []
	for st in map.training_stations:
		if st["kind"] == kind:
			out.append_array(st["spots"])
	return out


## Every practice tile of every station (the yard's included).
static func all_spots(map) -> Array:
	var out: Array = map.training_spots.duplicate()
	for st in map.training_stations:
		out.append_array(st["spots"])
	return out


## The kinds this temple has, the stance ground first.
static func kinds_here(map) -> Array:
	var out: Array = []
	if not map.training_spots.is_empty():
		out.append("stances")
	for st in map.training_stations:
		if not out.has(st["kind"]):
			out.append(st["kind"])
	return out


## Is t at the station: on the stance ground, or within two steps of a station's tiles.
static func is_at(map, t: Vector2i, kind: String) -> bool:
	if kind == "stances":
		return t in map.training_spots
	for st in map.training_stations:
		if st["kind"] != kind:
			continue
		for s in st["spots"] + st["objects"]:
			if absi(s.x - t.x) <= 2 and absi(s.y - t.y) <= 2:
				return true
	return false


## The object a practice tile faces (the dummy in front of you), or (-1, -1).
static func face_of(map, spot: Vector2i) -> Vector2i:
	for st in map.training_stations:
		if st["face"].has(spot):
			return st["face"][spot]
	return Vector2i(-1, -1)


static func skills_for(kind: String) -> Dictionary:
	return KINDS.get(kind, KINDS["stances"])["skills"]


static func name_of(kind: String) -> String:
	return str(KINDS.get(kind, KINDS["stances"])["name"])


## A free practice tile of a kind, nearest `from` (or `from` itself if it already is one).
static func free_spot(sim, kind: String, from: Vector2i, who = null) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	for s in spots_of(sim.map, kind):
		if s != from and sim.cast.any(func(o): return o != who and (o.tile == s or (not o.path.is_empty() and o.path.back() == s))):
			continue
		var dd: float = Vector2(from).distance_squared_to(Vector2(s))
		if dd < bd and (s == from or not sim.map.find_path(from, s).is_empty()):
			best = s
			bd = dd
	return best


## A tile beside the station for the Elder to stand on and lead from.
static func lead_spot(sim, kind: String, d) -> Vector2i:
	if kind == "stances":
		return free_spot(sim, kind, d.tile, d)
	var map = sim.map
	var best := Vector2i(-1, -1)
	var bd := INF
	for st in map.training_stations:
		if st["kind"] != kind:
			continue
		for s in st["spots"] + st["objects"]:
			for dv in [Vector2i(0, 2), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
				var t: Vector2i = s + dv
				if not map.walkable(t) or t in st["spots"] or not is_at(map, t, kind):
					continue
				var dd: float = Vector2(d.tile).distance_squared_to(Vector2(t))
				if dd < bd and (t == d.tile or not map.find_path(d.tile, t).is_empty()):
					best = t
					bd = dd
	return best


## Which station an Elder picks for today's drill, and why: the skill the disciples are weakest
## in, the Elder's own fighting family, and not the same as the last day or two.
static func choose_drill(sim, elder, recent: Array, rng: RandomNumberGenerator) -> Dictionary:
	var kinds := kinds_here(sim.map)
	if kinds.is_empty():
		return {}
	var pupils: Array = sim.cast.filter(func(o): return o != elder and not o.dead and not o.gone and not sim.elders.is_elder(o))
	var best := ""
	var best_score := -INF
	var best_why := ""
	for kind in kinds:
		var skill: String = KINDS[kind]["primary"]
		var avg := 0.0
		for p in pupils:
			avg += float(p.skills.get(skill, 0.0))
		avg /= maxf(1.0, float(pupils.size()))
		var score := (1.0 - avg) * 1.2 + rng.randf() * 0.5
		var why: String = KINDS[kind]["why"]
		if FAMILY_TASTE.get(str(elder.style.get("family", "")), "") == kind:
			score += 0.35
			why = "it is how %s learned" % elder.short_name()
		if recent.size() > 0 and recent[-1] == kind:
			score -= 1.0
		elif recent.has(kind):
			score -= 0.4
		if score > best_score:
			best_score = score
			best = kind
			best_why = why
	var stance := ""
	if best == "stances":
		var ids: Array = ["horse", "bow", "empty"]
		stance = ids[(sim.day() - 1) % ids.size()]
	return {"kind": best, "stance": stance, "why": best_why}
