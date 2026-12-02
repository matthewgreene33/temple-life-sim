extends Node2D
## Tile roofs over the buildings (VectoRaith slate roof from the purchased tileset).
## A roof fades away while the mouse hovers over its building and while anyone is inside,
## and comes back when the room is empty and the pointer has left.

const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")
const ROOF_REGION := Rect2(32, 56, 32, 32)
const COVER_ALPHA := 0.96
const FADE_SPEED := 4.0
const FACADE_H := 46.0   # height of the front wall; the roof sits on top of it, raised by this much

var sim
var alpha := {}          # room id -> current opacity
var _atlas: AtlasTexture
var hovered_room := ""
var _gold: AtlasTexture


func _ready() -> void:
	z_index = 30   # above people and objects


func _rooms_south_first() -> Array:
	var ids: Array = sim.map.rooms.keys()
	ids.sort_custom(func(a, b): return sim.map.rooms[a]["rect"].end.y > sim.map.rooms[b]["rect"].end.y)
	return ids


func _process(delta: float) -> void:
	if sim == null or sim.map == null:
		return
	var mouse: Vector2 = get_global_mouse_position()
	var mouse_tile: Vector2i = sim.map.world_to_tile(mouse)
	hovered_room = ""
	# The raised roof and the front facade are what you see, so hover tests that silhouette first.
	for id in _rooms_south_first():
		var rr: Rect2i = sim.map.rooms[id]["rect"]
		var T: int = sim.map.TILE
		var foot := Rect2(Vector2(rr.position) * T, Vector2(rr.size) * T)
		var silhouette := Rect2(foot.position - Vector2(0, FACADE_H), foot.size + Vector2(0, FACADE_H))
		if id != "courtyard" and float(alpha.get(id, COVER_ALPHA)) > 0.3 and silhouette.has_point(mouse):
			hovered_room = id
			break
	if hovered_room == "" and sim.map.in_bounds(mouse_tile):
		hovered_room = sim.map.room_at(mouse_tile)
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


## Each building gets its own look: plaster, wood, red lacquer or grey stone walls under a
## slate, golden or tinted roof, chosen by what the building is and, failing that, by its name.
func _style_for(id: String) -> Dictionary:
	if sim != null and not sim.map.building_styles.has(id) and sim.map.rooms.has(id) and id != "courtyard":
		sim._make_building_styles()   # a building added after the temple was made (the Medicine Hall...)
	if sim != null and sim.map.building_styles.has(id):
		return sim.map.building_styles[id]
	match id:
		"buddha_hall":
			return {"wall": "wall_red", "tint": Color.WHITE, "roof_tint": Color.WHITE, "gold": true}
		"west_dorm", "east_dorm":
			return {"wall": "wall_white", "tint": Color(0.66, 0.50, 0.34), "roof_tint": Color(0.82, 0.78, 0.72), "gold": false}   # timber
		"refectory":
			return {"wall": "wall_white", "tint": Color(1.0, 0.97, 0.9), "roof_tint": Color(1.0, 0.62, 0.46), "gold": true}   # whitewashed, terracotta roof
		"woodshed":
			return {"wall": "wall_white", "tint": Color(0.42, 0.32, 0.24), "roof_tint": Color(0.7, 0.66, 0.6), "gold": false}   # dark planks
	var h: int = absi(hash(id)) % 4
	match h:
		0:
			return {"wall": "wall_red", "tint": Color(1, 0.92, 0.88), "roof_tint": Color(0.62, 0.9, 0.7), "gold": true}   # red walls, jade-green roof
		1:
			return {"wall": "wall_white", "tint": Color(0.80, 0.84, 0.88), "roof_tint": Color(0.72, 0.82, 1.0), "gold": true}   # grey stone, blue-grey roof
		2:
			return {"wall": "wall_white", "tint": Color(0.62, 0.52, 0.40), "roof_tint": Color(0.8, 0.78, 0.74), "gold": false}
	return {"wall": "wall_white", "tint": Color.WHITE, "roof_tint": Color(1.0, 0.92, 0.85), "gold": false}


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
		draw_rect(Rect2(p + Vector2(-1, -22), Vector2(T + 2, 22)), Color(0.22, 0.24, 0.29))
		draw_rect(Rect2(p + Vector2(-1, -22), Vector2(T + 2, 4)), Color(0.50, 0.52, 0.58))
		draw_rect(Rect2(p + Vector2(-1, -5), Vector2(T + 2, 5)), Color(0.55, 0.14, 0.12))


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
	var order: Array = _rooms_south_first()
	order.reverse()   # north buildings first, so the ones in front are painted over them
	for id in order:
		if id == "courtyard":
			continue
		var a: float = float(alpha.get(id, COVER_ALPHA))
		if a <= 0.01:
			continue
		var r: Rect2i = sim.map.rooms[id]["rect"]
		var foot := Rect2(Vector2(r.position) * T, Vector2(r.size) * T)
		var roof := Rect2(foot.position - Vector2(0, FACADE_H), foot.size)
		var facade := Rect2(Vector2(foot.position.x, foot.end.y - FACADE_H), Vector2(foot.size.x, FACADE_H))
		var style: Dictionary = _style_for(id)
		var atlas: AtlasTexture = _atlas
		if style["gold"] and _gold != null:
			atlas = _gold   # the Hall gets the golden palace roof
		var roof_col: Color = style["roof_tint"]
		var wall_col: Color = style["tint"]
		# A soft drop shadow on the ground in front of the building.
		draw_rect(Rect2(foot.position + Vector2(6, foot.size.y), Vector2(foot.size.x, 12)), Color(0, 0, 0, 0.30 * a))
		draw_rect(Rect2(foot.position + Vector2(foot.size.x, FACADE_H), Vector2(8, foot.size.y - FACADE_H + 12)), Color(0, 0, 0, 0.20 * a))
		# Front facade: red panels, lattice windows, and doors where the room opens to the south.
		var door_xs := {}
		for d in sim.map.rooms[id]["doors"]:
			if d.y >= r.end.y - 1:
				door_xs[d.x] = true
		for tx in range(r.position.x, r.end.x):
			var cell := Rect2(Vector2(tx * T, facade.position.y), Vector2(T, FACADE_H))
			var piece := "wall"
			if door_xs.has(tx):
				piece = "door"
			elif (tx - r.position.x) % 3 == 1:
				piece = "window"
			var base := Color(wall_col.r, wall_col.g, wall_col.b, a)
			if piece != "wall":
				VectoraithTiles.draw_facade_piece(self, style["wall"], cell, base)
				VectoraithTiles.draw_facade_piece(self, piece, cell, Color(1, 1, 1, a))
			else:
				VectoraithTiles.draw_facade_piece(self, style["wall"], cell, base)
		draw_rect(Rect2(facade.position + Vector2(0, FACADE_H - 3), Vector2(facade.size.x, 3)), Color(0.55, 0.52, 0.46, a))   # plinth lip
		# The roof, raised onto the walls, with overhanging eaves.
		draw_texture_rect(atlas, roof, true, Color(roof_col.r, roof_col.g, roof_col.b, a))
		var mid: float = roof.size.x * 0.5
		draw_rect(Rect2(roof.position, Vector2(mid, roof.size.y)), Color(1, 1, 1, 0.10 * a))
		draw_rect(Rect2(roof.position + Vector2(mid, 0), Vector2(mid, roof.size.y)), Color(0, 0, 0, 0.18 * a))
		draw_line(roof.position + Vector2(mid, 0), roof.position + Vector2(mid, roof.size.y), Color(0.85, 0.82, 0.74, a), 3.0)
		draw_rect(Rect2(roof.position + Vector2(-4, roof.size.y - 6), Vector2(roof.size.x + 8, 8)), Color(0.20, 0.22, 0.26, a))   # eave
		draw_rect(Rect2(roof.position + Vector2(-4, roof.size.y + 2), Vector2(roof.size.x + 8, 5)), Color(0, 0, 0, 0.35 * a))      # its shadow on the wall
		draw_rect(Rect2(roof.position, Vector2(roof.size.x, 5)), Color(0.71, 0.67, 0.61, a))
		draw_rect(Rect2(roof.position + Vector2(0, 5), Vector2(roof.size.x, 2)), Color(0.24, 0.26, 0.29, a))
		draw_rect(roof, Color(0.18, 0.2, 0.23, a), false, 2.0)
