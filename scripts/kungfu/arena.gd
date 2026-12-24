extends RefCounted
## The ground a fight is fought on: the real tiles of the temple, or a practice yard. Positions
## are in tiles (2.5, 3.5 is the middle of tile 2, 3), so the battle view can stand people on them.

const WATER := "water"
const WALL := "wall"
const TREE := "tree"
const TABLE := "table"
const HEAVY := "heavy"         # a well, an altar, a stone lion: nobody kicks these anywhere
## Things a kick can send across a yard: [name, material (structures.gd), does it land in one piece?].
## Temple furniture people sit and work at breaks rather than being carried off somewhere else.
const LOOSE := {
	"table": ["table", "wood", false], "prop:tea_table": ["tea table", "wood", false],
	"desk": ["desk", "wood", false], "seat": ["bench", "wood", false],
	"bench": ["bench", "wood", true], "prop:bench": ["bench", "wood", true], "prop:crates": ["crate", "wood", true],
	"prop:barrel": ["barrel", "wood", true], "prop:jar": ["jar", "tile", false], "prop:urns": ["urn", "tile", false],
	"screen": ["paper screen", "paper", false], "dummy": ["training dummy", "wood", true],
}
const TALL := ["screen", "dummy"]      # these would stand between you and the fight

var map = null
var sim = null
var centre := Vector2.ZERO
var bounds := 9.0
var toward := Vector2.ZERO    # where the camera stands
var cleared := 0.0        # the battle view takes the furniture away this close to the centre
var yard := {}            # practice: tile -> feature
var staged := {}          # tile -> what stands there now, "" for gone: what this fight has changed
var rubble := {}          # tile -> material, from this fight
var real := false         # a real fight: what breaks here breaks in the temple (settle())
var changes: Array = []   # for settle(), in order
var history: Array = []   # what settle() has done to the temple, as plain data for the journal
var _names := {}


static func of_map(s, at: Vector2, clear := 0.0, reach := 9.0, toward := Vector2.ZERO):
	var a = new()
	a.sim = s
	a.map = s.map
	a.centre = at
	a.cleared = clear
	a.toward = toward
	a.bounds = reach
	return a


## A practice yard with a bit of everything: a wall to the north, a pond, a tree, a table.
static func practice():
	var a = new()
	a.bounds = 6.0
	for x in range(-7, 8):
		a.yard[Vector2i(x, -5)] = WALL
	for x in range(3, 6):
		for y in range(1, 4):
			a.yard[Vector2i(x, y)] = WATER
	a.yard[Vector2i(-4, 2)] = TREE
	a.yard[Vector2i(-3, -3)] = TABLE
	return a


## What stands on this tile: "", "water", "wall", "tree" or "table" (any furniture).
func at(t: Vector2i) -> String:
	if staged.has(t):
		return TABLE if staged[t] != "" else ""
	if map == null:
		return yard.get(t, "")
	if not map.in_bounds(t):
		return WALL
	if map.bridge_tiles.has(t):
		return ""
	var o := str(map.objects.get(t, ""))
	match map.kind[map.idx(t)]:
		map.WATER:
			return WATER
		map.WALL, map.ROCK:
			return WALL
		map.SOLID:
			if _taken_away(t):
				return ""
			if "tree" in o or "bush" in o or "hedge" in o:
				return TREE
			return TABLE if LOOSE.has(o) else HEAVY
	return ""


func _taken_away(t: Vector2i) -> bool:
	return steps_aside(t, centre, cleared, toward, str(map.objects.get(t, "")))


## The object on this tile as things stand in the fight, or "".
func object_at(t: Vector2i) -> String:
	if staged.has(t):
		return staged[t]
	if map == null:
		return "table" if yard.get(t, "") == TABLE else ""
	if not map.in_bounds(t) or _taken_away(t):
		return ""
	if sim.get("structures") != null and sim.structures.is_broken(t):
		return ""
	return str(map.objects.get(t, ""))


## The nearest thing somebody could kick, throw or stand on, benches you can walk over included.
func loose_near(p: Vector2, reach: float):
	var best = null
	var bd := reach
	var c := tile_of(p)
	var r := int(ceilf(reach))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var t := c + Vector2i(x, y)
			var mid := Vector2(t) + Vector2(0.5, 0.5)
			if p.distance_to(mid) <= bd and inside(mid) and LOOSE.has(object_at(t)):
				best = t
				bd = p.distance_to(mid) - 0.0001
	return best


## Broken bits underfoot, from this fight or an older one.
func rubble_near(p: Vector2, reach := 1.8) -> bool:
	var c := tile_of(p)
	for y in range(-2, 3):
		for x in range(-2, 3):
			var t := c + Vector2i(x, y)
			if p.distance_to(Vector2(t) + Vector2(0.5, 0.5)) <= reach and (rubble.has(t) or (sim != null and sim.get("structures") != null and sim.structures.debris.has(t))):
				return true
	return false


## Send the thing on this tile through the air to a spot. It breaks, or it stands where it landed.
func send(t: Vector2i, to: Vector2, breaks: bool) -> Dictionary:
	var what := object_at(t)
	var row: Array = LOOSE[what]
	var spot = null if breaks or not row[2] else _room_for(tile_of(to), t)
	staged[t] = ""
	if spot == null:
		var down := tile_of(land(to))
		rubble[down] = row[1]
		changes.append({"op": "break", "tile": t, "at": down, "name": row[0], "mat": row[1]})
		return {"what": what, "name": row[0], "at": t, "to": down, "broke": true, "mat": row[1]}
	staged[spot] = what
	changes.append({"op": "move", "tile": t, "at": spot})
	return {"what": what, "name": row[0], "at": t, "to": spot, "broke": false, "mat": row[1]}


## A tile near here where a crate can stand without blocking anybody's way.
func _room_for(c: Vector2i, from := Vector2i(-1, -1)):
	for r in 2:
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var t := c + Vector2i(x, y)
				var clear := t != from and object_at(t) == "" and open(Vector2(t) + Vector2(0.5, 0.5))
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						clear = clear and at(t + Vector2i(dx, dy)) == ""
				if clear:
					return t
	return null


## Somebody hits a wall this hard. True if they go straight through it (a paper screen).
func strike_wall(t: Vector2i, force: float, by = null) -> bool:
	if not real or map == null or sim.get("structures") == null:
		return false
	var part: Dictionary = sim.structures.parts.get(t, {})
	if part.is_empty() or part.broken:
		return false
	var through: bool = part.mat == "paper" and force * 1.6 >= float(part.hp)
	if through:
		staged[t] = ""
	changes.append({"op": "wall", "tile": t, "force": force, "by": by})
	return through


## Make the fight's changes to the temple itself. Practice bouts change nothing.
func settle() -> void:
	var todo := changes
	changes = []
	if not real or sim == null or sim.get("structures") == null:
		return
	for c in todo:
		var by = c.get("by")
		var kept := {"op": str(c.op), "tile": [c.tile.x, c.tile.y], "name": str(c.get("name", "")), "mat": str(c.get("mat", "")),
			"force": float(c.get("force", 0.0)), "by": int(by.id) if by != null and is_instance_valid(by) else -1}
		if c.has("at"):
			kept.at = [c.at.x, c.at.y]
		history.append(kept)
		match str(c.op):
			"break":
				sim.structures.wreck(c.tile, c.at, c.name, c.mat)
			"move":
				sim.structures.shift_object(c.tile, c.at)
			"wall":
				sim.structures.damage_tile(c.tile, c.force, "blow", c.by if c.by != null and is_instance_valid(c.by) else null)


## Tall things that give way to the fight because they stand between the fighters and the camera
## (`toward`), as the near walls do, and anything inside `radius`. The view and the rules both ask here, so nobody is thrown
## into a table that can't be seen.
static func steps_aside(t: Vector2i, c: Vector2, radius: float, toward: Vector2, what := "") -> bool:
	if radius <= 0.0 and toward == Vector2.ZERO:
		return false
	var d := Vector2(t) + Vector2(0.5, 0.5) - c
	if d.length() < radius:
		return true
	if LOOSE.has(what) and not what in TALL:
		return false      # low enough to see over
	return toward != Vector2.ZERO and d.dot(toward) > 0.0 and d.dot(toward) < 9.0 and absf(d.dot(toward.orthogonal())) < 3.5


func thing(t: Vector2i) -> String:
	if LOOSE.has(object_at(t)):
		return LOOSE[object_at(t)][0]
	if map == null:
		return "table"
	var o := str(map.objects.get(t, "")).trim_prefix("prop:").replace("_", " ")
	return {"": "stonework", "none": "stonework", "board": "notice board", "burner": "incense burner", "seat": "bench", "cot": "bed", "plot": "planter"}.get(o, o)


static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floorf(p.x)), int(floorf(p.y)))


func inside(p: Vector2) -> bool:
	return p.distance_to(centre) <= bounds


func open(p: Vector2) -> bool:
	return inside(p) and at(tile_of(p)) == "" and not hidden(p)


## A wall stands between this spot and the camera, so nobody watching could see what happens there.
func hidden(p: Vector2) -> bool:
	if toward == Vector2.ZERO:
		return false
	var eye := centre + toward * 11.0
	var step := (eye - p).normalized() * 0.5
	for i in range(1, 11):
		if at(tile_of(p + step * i)) == WALL:
			return true
	return false


## The nearest tile of a kind within reach, or null.
func nearest(p: Vector2, what: String, reach: float):
	var best = null
	var bd := reach
	var c := tile_of(p)
	var r := int(ceilf(reach))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var t := c + Vector2i(x, y)
			var d := p.distance_to(Vector2(t) + Vector2(0.5, 0.5))
			if d <= bd and at(t) == what and inside(Vector2(t) + Vector2(0.5, 0.5)):
				best = t
				bd = d - 0.0001
	return best


## Where you would stand to be beside that tile, coming from p.
func beside(p: Vector2, t: Vector2i):
	var best = null
	var bd := INF
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var q := Vector2(t + d) + Vector2(0.5, 0.5)
		if open(q) and p.distance_to(q) < bd:
			bd = p.distance_to(q)
			best = q
	return best


## Slide from p until something stops you. Returns {pos, hit, tile, left}.
func slide(p: Vector2, dir: Vector2, dist: float, over_water := false) -> Dictionary:
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	var gone := 0.0
	var here := p
	while gone < dist - 0.001:
		var s := minf(0.25, dist - gone)
		var q := here + dir * s
		if not inside(q):
			return {"pos": here, "hit": "", "tile": tile_of(q), "left": 0.0}
		var what := at(tile_of(q))
		if what != "" and not (over_water and what == WATER) and not (what == at(tile_of(p)) and tile_of(q) == tile_of(p)):
			return {"pos": here, "hit": what, "tile": tile_of(q), "left": dist - gone}
		here = q
		gone += s
	if over_water and at(tile_of(here)) == WATER:
		here = land(here)
	return {"pos": here, "hit": "", "tile": tile_of(here), "left": 0.0}


## The nearest dry, open spot.
func land(p: Vector2) -> Vector2:
	if open(p):
		return p
	var best := p
	var bd := INF
	var c := tile_of(p)
	for y in range(-5, 6):
		for x in range(-5, 6):
			var q := Vector2(c + Vector2i(x, y)) + Vector2(0.5, 0.5)
			if open(q) and p.distance_to(q) < bd:
				bd = p.distance_to(q)
				best = q
	return best


func outdoors(p: Vector2) -> bool:
	return map == null or not map.is_indoor_floor(tile_of(p))


func ground(p: Vector2) -> String:
	return "flagstone" if map == null else map.floor_at(tile_of(p))


## The weather and the hour, as facts.
func sky(p: Vector2) -> Dictionary:
	var f := {}
	if sim == null:
		return f
	var m: float = sim.minute_of_day()
	if m < 330.0 or m > 1170.0:
		f["night"] = true
	var w = sim.get("weather")
	if not outdoors(p) or w == null:
		return f
	if w.is_raining():
		f["rain"] = true
	if w.is_foggy():
		f["fog"] = true
	if w.wetness > 0.3:
		f["wet"] = true
	if w.snow_depth > 0.15:
		f["snow"] = true
	if w.is_storm():
		f["storm"] = true
	if ((m >= 330.0 and m < 480.0) or (m > 1020.0 and m <= 1170.0)) and not f.has("rain") and not f.has("fog"):
		f["low_sun"] = true
	return f
