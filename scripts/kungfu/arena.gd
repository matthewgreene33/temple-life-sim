extends RefCounted
## The ground a fight is fought on: the real tiles of the temple, or a practice yard. Positions
## are in tiles (2.5, 3.5 is the middle of tile 2, 3), so the battle view can stand people on them.

const WATER := "water"
const WALL := "wall"
const TREE := "tree"
const TABLE := "table"

var map = null
var sim = null
var centre := Vector2.ZERO
var bounds := 9.0
var toward := Vector2.ZERO    # where the camera stands
var cleared := 0.0        # the battle view takes the furniture away this close to the centre
var yard := {}            # practice: tile -> feature
var broken := {}          # furniture smashed in this fight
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
	if broken.has(t):
		return ""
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
			return TABLE
	return ""


func _taken_away(t: Vector2i) -> bool:
	return steps_aside(t, centre, cleared, toward)


## Furniture that gives way to the fight: all of it close by, and whatever stands between the
## fighters and the camera (`toward`). The view and the rules both ask here, so nobody is thrown
## into a table that can't be seen.
static func steps_aside(t: Vector2i, c: Vector2, radius: float, toward: Vector2) -> bool:
	if radius <= 0.0:
		return false
	var d := Vector2(t) + Vector2(0.5, 0.5) - c
	if d.length() < radius:
		return true
	return toward != Vector2.ZERO and d.dot(toward) > 0.0 and d.dot(toward) < 9.0 and absf(d.dot(toward.orthogonal())) < 3.5


func thing(t: Vector2i) -> String:
	if map == null:
		return "tea table"
	var o := str(map.objects.get(t, "")).trim_prefix("prop:").replace("_", " ")
	return {"": "table", "seat": "bench", "none": "table", "cot": "bed", "plot": "planter"}.get(o, o)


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
