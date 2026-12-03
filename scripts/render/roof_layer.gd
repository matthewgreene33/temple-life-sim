extends Node2D
## Tile roofs over the buildings (VectoRaith slate roof from the purchased tileset).
## A roof fades away while the mouse hovers over its building and while anyone is inside,
## and comes back when the room is empty and the pointer has left.

const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")
const ROOF_REGION := Rect2(32, 56, 32, 32)
const COVER_ALPHA := 0.96
const FADE_SPEED := 4.0

var sim
var alpha := {}          # room id -> current opacity
var _atlas: AtlasTexture
var hovered_room := ""
var _gold: AtlasTexture


func _ready() -> void:
	z_index = 30   # above people and objects


func _process(delta: float) -> void:
	if sim == null or sim.map == null:
		return
	var mouse_tile: Vector2i = sim.map.world_to_tile(get_global_mouse_position())
	hovered_room = sim.map.room_at(mouse_tile) if sim.map.in_bounds(mouse_tile) else ""
	var occupied := {}
	for d in sim.cast:
		if d.get("gone"):
			continue
		var rid: String = sim.map.room_at(d.tile)
		if rid != "":
			occupied[rid] = true
	for id in sim.map.rooms.keys():
		if id == "courtyard":
			continue
		var want: float = COVER_ALPHA
		if id == hovered_room or occupied.has(id):
			want = 0.0
		alpha[id] = move_toward(float(alpha.get(id, COVER_ALPHA)), want, delta * FADE_SPEED)
	queue_redraw()


var _caps: Array = []
var _caps_built := false


## Walls stand up: a slate cap with a bright edge rises over the floor to the north of every
## horizontal wall, so walls read as having height, not as painted lines.
func _draw_wall_caps() -> void:
	var m = sim.map
	if not _caps_built:
		_caps_built = true
		for y in m.H:
			for x in m.W:
				var t := Vector2i(x, y)
				if m.kind[m.idx(t)] != m.WALL:
					continue
				var north_wall: bool = m.in_bounds(t + Vector2i(0, -1)) and m.kind[m.idx(t + Vector2i(0, -1))] == m.WALL
				var south_wall: bool = m.in_bounds(t + Vector2i(0, 1)) and m.kind[m.idx(t + Vector2i(0, 1))] == m.WALL
				var side: bool = (m.in_bounds(t + Vector2i(1, 0)) and m.kind[m.idx(t + Vector2i(1, 0))] == m.WALL) or (m.in_bounds(t + Vector2i(-1, 0)) and m.kind[m.idx(t + Vector2i(-1, 0))] == m.WALL)
				if not north_wall and (side or not south_wall):
					_caps.append(t)
	var T: int = m.TILE
	for t in _caps:
		if m.kind[m.idx(t)] != m.WALL:
			continue
		var p := Vector2(t.x * T, t.y * T)
		draw_rect(Rect2(p + Vector2(-1, -12), Vector2(T + 2, 12)), Color(0.22, 0.24, 0.29))
		draw_rect(Rect2(p + Vector2(-1, -12), Vector2(T + 2, 3)), Color(0.50, 0.52, 0.58))
		draw_rect(Rect2(p + Vector2(-1, -3), Vector2(T + 2, 3)), Color(0.55, 0.14, 0.12))


func _draw_exterior() -> void:
	var g: Vector2i = sim.map.GATE_INSIDE
	var T: int = sim.map.TILE
	# The gate arch spans the path; the lions flank it.
	VectoraithTiles.draw(self, "gate_arch", Vector2(g.x * T, (g.y + 1) * T - 32))
	VectoraithTiles.draw(self, "lion_l", Vector2((g.x - 3) * T, g.y * T))
	VectoraithTiles.draw(self, "lion_r", Vector2((g.x + 3) * T, g.y * T))


func _draw() -> void:
	var tex := VectoraithTiles.texture()
	if tex == null or sim == null or sim.map == null:
		return
	_draw_exterior()
	_draw_wall_caps()
	if _atlas == null:
		_atlas = AtlasTexture.new()
		_atlas.atlas = tex
		_atlas.region = ROOF_REGION
		var t2: Texture2D = VectoraithTiles.texture2()
		if t2 != null:
			_gold = AtlasTexture.new()
			_gold.atlas = t2
			_gold.region = Rect2(64, 30, 32, 32)
	var T: int = sim.map.TILE
	for id in sim.map.rooms.keys():
		if id == "courtyard":
			continue
		var a: float = float(alpha.get(id, COVER_ALPHA))
		if a <= 0.01:
			continue
		var r: Rect2i = sim.map.rooms[id]["rect"]
		var rect := Rect2(Vector2(r.position) * T, Vector2(r.size) * T)
		var atlas: AtlasTexture = _atlas
		if id == "buddha_hall" and _gold != null:
			atlas = _gold   # the Hall gets the golden palace roof
		# A soft drop shadow so the building stands off the ground.
		draw_rect(Rect2(rect.position + Vector2(8, rect.size.y), Vector2(rect.size.x, 10)), Color(0, 0, 0, 0.30 * a))
		draw_rect(Rect2(rect.position + Vector2(rect.size.x, 10), Vector2(8, rect.size.y)), Color(0, 0, 0, 0.22 * a))
		draw_texture_rect(atlas, rect, true, Color(1, 1, 1, a))
		# Two roof slopes meeting at a ridge: one lit, one in shade.
		var mid: float = rect.size.x * 0.5
		draw_rect(Rect2(rect.position, Vector2(mid, rect.size.y)), Color(1, 1, 1, 0.10 * a))
		draw_rect(Rect2(rect.position + Vector2(mid, 0), Vector2(mid, rect.size.y)), Color(0, 0, 0, 0.18 * a))
		draw_line(rect.position + Vector2(mid, 0), rect.position + Vector2(mid, rect.size.y), Color(0.85, 0.82, 0.74, a), 3.0)
		# Ridge along the top and an eave line along the bottom.
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 5)), Color(0.71, 0.67, 0.61, a))
		draw_rect(Rect2(rect.position + Vector2(0, 5), Vector2(rect.size.x, 2)), Color(0.24, 0.26, 0.29, a))
		draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - 4), Vector2(rect.size.x, 4)), Color(0.24, 0.26, 0.29, a))
		draw_rect(rect, Color(0.18, 0.2, 0.23, a), false, 2.0)
