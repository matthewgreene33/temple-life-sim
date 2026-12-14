extends Node3D
## Builds the temple grounds from TempleMap as a 3D diorama for the HD-2D view: pixel
## textured floors and courtyard stone, cutaway walls (the south walls of each building are
## kept low so you can see in), simple props, and the lights: lanterns at every door,
## braziers round the training yard, candles on the altar, the kitchen stove's fire.
##
## One map tile = one world unit = 32 sprite pixels. Tile (x, y) sits at (x + 0.5, 0, y + 0.5).

const TempleMap = preload("res://scripts/temple_map.gd")
const FlameLight = preload("res://scripts/render/flame_light.gd")
const NormalMapGen = preload("res://scripts/render/normal_map_gen.gd")

const WALL_H := 1.6
const CUTAWAY_H := 0.35
const OUTER_H := 1.1
const WALL_COL := Color(0.58, 0.16, 0.12)
const WALL_TOP := Color(0.28, 0.30, 0.33)

var map
var lights: Array = []


func build(temple_map = null) -> void:
	map = temple_map if temple_map else TempleMap.new()
	_build_ground()
	_build_walls()
	_build_props()
	_build_lights()


static func tile_pos(t: Vector2i) -> Vector3:
	return Vector3(t.x + 0.5, 0.0, t.y + 0.5)


# ---------------------------------------------------------------- ground

func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in TempleMap.H:
		for x in TempleMap.W:
			var t := Vector2i(x, y)
			var i: int = map.idx(t)
			var k: int = map.kind[i]
			if k == TempleMap.ROCK:
				continue    # the mountain is built as raised rock in _build_walls()
			var rid: String = map.room_ids[i]
			var indoor := map.rooms.has(rid) and k != TempleMap.WATER
			var gy := 0.0
			var col: Color
			if k == TempleMap.WATER:
				col = TempleMap.WATER_COLOR
				gy = -0.12
			elif indoor:
				var fc = map.rooms[rid].get("floor", Color(0.55, 0.42, 0.30))
				col = (fc as Color).lightened(0.1) if fc is Color else Color(0.55, 0.42, 0.30)
			elif rid == "courtyard":
				# Worn stone paths in the courtyard's own ground colour from the layout's palette.
				col = Color(0.62, 0.60, 0.56) if map.paths.has(t) else map.COURTYARD_A
			else:
				col = Color(0.34, 0.44, 0.27)   # outside the walls: mountain grass
			col = col.darkened(rng.randf_range(0.0, 0.08))
			# The UV picks the left half (stone) or right half (wood planks) of the atlas.
			var u0 := 0.5 if indoor else 0.0
			var flip := rng.randi() % 2 == 0
			var corners := [Vector3(x, gy, y), Vector3(x + 1, gy, y), Vector3(x + 1, gy, y + 1), Vector3(x, gy, y + 1)]
			var uvs := [Vector2(u0, 0), Vector2(u0 + 0.5, 0), Vector2(u0 + 0.5, 1), Vector2(u0, 1)]
			if flip and not indoor:
				uvs = [uvs[1], uvs[0], uvs[3], uvs[2]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.set_uv(uvs[k])
				st.add_vertex(corners[k])
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	var atlas := _ground_atlas()
	m.albedo_texture = ImageTexture.create_from_image(atlas)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(_atlas_normal)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	mi.material_override = m
	mi.name = "Ground"
	add_child(mi)


## A 64x32 pixel atlas: flagstones (left) and wooden planks (right), in grey so the vertex
## colour tints it, with grey-index-style shading so the normal generator can bevel it.
func _ground_atlas() -> Image:
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y in 32:
		for x in 32:
			# Flagstones: 2x2 offset slabs with 1px dark grout.
			var row := y / 16
			var sx := (x + (8 if row % 2 == 1 else 0)) % 16
			var grout := (y % 16 == 0) or sx == 0
			var v := 0.25 if grout else 0.86 + rng.randf_range(-0.06, 0.04)
			img.set_pixel(x, y, Color(v, v, v, 1.0 if not grout else 0.0))
			# Planks: 4 boards across, with a seam every so often.
			var board := x / 8
			var seam := x % 8 == 0 or (y + board * 11) % 32 == 0
			var w := 0.35 if seam else 0.80 + 0.06 * sin(float(y) * 0.7 + board * 2.0) + rng.randf_range(-0.03, 0.03)
			img.set_pixel(32 + x, y, Color(w, w, w, 0.0 if seam else 1.0))
	# The normal generator reads alpha as coverage; restore alpha after it runs.
	var n := NormalMapGen.generate(img, 2.0, 1.2, 0.0)
	var out := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 64:
			var c := img.get_pixel(x, y)
			c.a = 1.0
			out.set_pixel(x, y, c)
	_atlas_normal = n
	return out


var _atlas_normal: Image


# ---------------------------------------------------------------- walls

func _build_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in TempleMap.H:
		for x in TempleMap.W:
			var t := Vector2i(x, y)
			var k: int = map.kind[map.idx(t)]
			if k == TempleMap.ROCK:
				# The mountain outside the walls: mossy rock in uneven steps.
				var rh := 0.35 + float((x * 7 + y * 13) % 5) * 0.12
				_box(st, Vector3(x, 0, y), Vector3(1, rh, 1), Color(0.40, 0.42, 0.36).darkened(float((x + y * 3) % 4) * 0.04))
				continue
			if k != TempleMap.WALL:
				continue
			var h := _wall_height(t)
			_box(st, Vector3(x, 0, y), Vector3(1, h, 1), _wall_col_at(t).darkened(0.08 if (x + y) % 2 == 0 else 0.0))
			_box(st, Vector3(x - 0.04, h, y - 0.04), Vector3(1.08, 0.12, 1.08), WALL_TOP)
	# The mountain gate: two red pillars and a lintel over the wall's gap, just south of the
	# tile inside the gate.
	var g: Vector2i = map.GATE_INSIDE
	for gx in [g.x - 0.35, g.x + 1.05]:
		_box(st, Vector3(gx, 0, g.y + 1.3), Vector3(0.3, 2.4, 0.4), Color(0.72, 0.14, 0.10))
	_box(st, Vector3(g.x - 0.65, 2.4, g.y + 1.2), Vector3(2.3, 0.3, 0.6), WALL_TOP)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	mi.material_override = m
	mi.name = "Walls"
	add_child(mi)


## A building's walls in the style the temple generator gave it (red lacquer, whitewash,
## timber, grey stone...); the outer wall and anything unstyled stay temple red.
func _wall_col_at(t: Vector2i) -> Color:
	var rid: String = map.room_ids[map.idx(t)]
	rid = str(map.rooms.get(rid, {}).get("shared_roof", rid))    # a kitchen under the refectory's roof
	var styles = map.get("building_styles")
	if not (styles is Dictionary) or not styles.has(rid):
		return WALL_COL
	var style: Dictionary = styles[rid]
	var tint: Color = style.get("tint", Color.WHITE)
	if str(style.get("wall", "")) == "wall_red":
		return Color(0.62, 0.16, 0.12) * tint
	return Color(0.86, 0.83, 0.76) * tint


func _wall_height(t: Vector2i) -> float:
	var rid: String = map.room_ids[map.idx(t)]
	if not map.rooms.has(rid) or not map.rooms[rid].has("rect"):
		# The temple's outer wall: low along the south (the courtyard to its north) so the
		# camera sees over it.
		var n := t + Vector2i(0, -1)
		var inside_north: bool = map.in_bounds(n) and map.room_ids[map.idx(n)] == "courtyard"
		return CUTAWAY_H if t.y == TempleMap.H - 1 or inside_north else OUTER_H
	var r: Rect2i = map.rooms[rid]["rect"]
	return CUTAWAY_H if t.y == r.end.y - 1 else WALL_H


static func _box(st: SurfaceTool, origin: Vector3, size: Vector3, col: Color) -> void:
	var p := [
		origin, origin + Vector3(size.x, 0, 0), origin + Vector3(size.x, 0, size.z), origin + Vector3(0, 0, size.z),
		origin + Vector3(0, size.y, 0), origin + Vector3(size.x, size.y, 0), origin + size, origin + Vector3(0, size.y, size.z),
	]
	# Each face wound clockwise seen from outside (Godot's front face).
	var faces := [[4, 5, 6, 7], [3, 2, 1, 0], [0, 1, 5, 4], [2, 3, 7, 6], [3, 0, 4, 7], [1, 2, 6, 5]]
	var normals := [Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
	var centre: Vector3 = origin + size * 0.5
	for fi in faces.size():
		var f: Array = faces[fi]
		var n: Vector3 = normals[fi]
		# Wind each triangle so it faces along its normal (Godot culls by winding).
		var a: Vector3 = p[f[0]]
		var b: Vector3 = p[f[1]]
		var c: Vector3 = p[f[2]]
		var order := [0, 1, 2, 0, 2, 3]
		if (b - a).cross(c - a).dot(n) > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		for k in order:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p[f[k]])


# ---------------------------------------------------------------- props

func _build_props() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in map.objects.keys():
		var what: String = map.objects[t]
		var o := Vector3(t.x, 0, t.y)
		match what:
			"statue":
				if map.objects.get(t + Vector2i(-1, 0), "") != "statue":
					_box(st, o + Vector3(0.2, 0, 0.1), Vector3(1.6, 0.5, 0.8), Color(0.45, 0.3, 0.2))
					_box(st, o + Vector3(0.5, 0.5, 0.2), Vector3(1.0, 1.1, 0.6), Color(0.85, 0.66, 0.22))
					_box(st, o + Vector3(0.7, 1.6, 0.3), Vector3(0.6, 0.55, 0.45), Color(0.9, 0.72, 0.28))
			"altar":
				_box(st, o + Vector3(0.05, 0, 0.2), Vector3(0.9, 0.7, 0.6), Color(0.55, 0.12, 0.10))
			"cushion":
				_box(st, o + Vector3(0.25, 0, 0.25), Vector3(0.5, 0.12, 0.5), Color(0.85, 0.52, 0.18))
			"bed":
				_box(st, o + Vector3(0.1, 0, 0.1), Vector3(0.8, 0.3, 0.8), Color(0.55, 0.40, 0.26))
				_box(st, o + Vector3(0.12, 0.3, 0.12), Vector3(0.76, 0.08, 0.76), Color(0.86, 0.82, 0.70))
				_box(st, o + Vector3(0.3, 0, 0.82), Vector3(0.4, 0.3, 0.18), Color(0.42, 0.24, 0.12))
			"table":
				_box(st, o + Vector3(0, 0.55, 0.1), Vector3(1.0, 0.08, 0.8), Color(0.50, 0.30, 0.16))
				_box(st, o + Vector3(0.45, 0, 0.45), Vector3(0.1, 0.55, 0.1), Color(0.40, 0.24, 0.12))
			"seat":
				_box(st, o + Vector3(0, 0, 0.35), Vector3(1.0, 0.32, 0.3), Color(0.36, 0.22, 0.12))
			"stove":
				_box(st, o + Vector3(0.05, 0, 0.1), Vector3(0.9, 0.7, 0.8), Color(0.32, 0.30, 0.29))
			"woodpile":
				for j in 3:
					_box(st, o + Vector3(0.1, j * 0.2, 0.15 + j * 0.05), Vector3(0.8, 0.18, 0.7 - j * 0.1), Color(0.48, 0.32, 0.18).darkened(j * 0.05))
			"log":
				_box(st, o + Vector3(0.05, 0, 0.3), Vector3(0.9, 0.35, 0.4), Color(0.44, 0.29, 0.16))
			"board":
				_box(st, o + Vector3(0.1, 0, 0.45), Vector3(0.08, 1.2, 0.08), Color(0.3, 0.18, 0.1))
				_box(st, o + Vector3(0.82, 0, 0.45), Vector3(0.08, 1.2, 0.08), Color(0.3, 0.18, 0.1))
				_box(st, o + Vector3(0.05, 0.6, 0.42), Vector3(0.9, 0.7, 0.1), Color(0.40, 0.24, 0.12))
				_box(st, o + Vector3(0.15, 0.75, 0.52), Vector3(0.3, 0.4, 0.02), Color(0.95, 0.92, 0.82))
				_box(st, o + Vector3(0.55, 0.8, 0.52), Vector3(0.3, 0.42, 0.02), Color(0.95, 0.92, 0.82))
			"burner":
				_box(st, o + Vector3(0.2, 0, 0.2), Vector3(0.6, 0.55, 0.6), Color(0.55, 0.40, 0.20))
			"well":
				_box(st, o + Vector3(0.05, 0, 0.05), Vector3(0.9, 0.5, 0.15), Color(0.5, 0.5, 0.52))
				_box(st, o + Vector3(0.05, 0, 0.8), Vector3(0.9, 0.5, 0.15), Color(0.5, 0.5, 0.52))
				_box(st, o + Vector3(0.05, 0, 0.2), Vector3(0.15, 0.5, 0.6), Color(0.5, 0.5, 0.52))
				_box(st, o + Vector3(0.8, 0, 0.2), Vector3(0.15, 0.5, 0.6), Color(0.5, 0.5, 0.52))
				_box(st, o + Vector3(0.2, 0.02, 0.2), Vector3(0.6, 0.3, 0.6), Color(0.15, 0.28, 0.40))
			"tree":
				_box(st, o + Vector3(0.4, 0, 0.4), Vector3(0.2, 1.4, 0.2), Color(0.35, 0.24, 0.16))
				_box(st, o + Vector3(-0.3, 1.2, -0.3), Vector3(1.6, 0.8, 1.6), Color(0.24, 0.42, 0.22))
				_box(st, o + Vector3(-0.05, 1.95, -0.05), Vector3(1.1, 0.6, 1.1), Color(0.30, 0.50, 0.27))
				_box(st, o + Vector3(0.2, 2.5, 0.2), Vector3(0.6, 0.4, 0.6), Color(0.36, 0.56, 0.30))
			_:
				# Everything else (chests, urns, cots, desks, racks...) as a small block for now,
				# tinted by its name so the same kind of thing looks the same.
				# Lantern strings are lights instead, see _build_lights().
				if not what.begins_with("prop:lantern"):
					var hcol := Color.from_hsv(float(absi(what.hash()) % 360) / 360.0, 0.35, 0.55)
					_box(st, o + Vector3(0.2, 0, 0.2), Vector3(0.6, 0.45, 0.6), hcol)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	mi.material_override = m
	mi.name = "Props"
	add_child(mi)


# ---------------------------------------------------------------- lights

func _build_lights() -> void:
	# A lantern on the courtyard side of every door.
	for id in map.rooms.keys():
		var def: Dictionary = map.rooms[id]
		if not def.has("rect") or not def.has("doors"):
			continue
		var r: Rect2i = def["rect"]
		for d in def["doors"]:
			var out := Vector2i(d)
			if d.y == r.end.y - 1: out.y += 1
			elif d.y == r.position.y: out.y -= 1
			elif d.x == r.end.x - 1: out.x += 1
			else: out.x -= 1
			_add_light("lantern", tile_pos(out) + Vector3(0.35, 0, 0.0))
	# Lanterns flanking the mountain gate, and on the temple's lantern strings.
	var g: Vector2i = map.GATE_INSIDE
	for p in [g + Vector2i(-1, 0), g + Vector2i(1, 0)]:
		_add_light("lantern", tile_pos(p))
	for t in map.objects.keys():
		if str(map.objects[t]) == "prop:lantern_anchor":
			_add_light("lantern", tile_pos(t))
	# Braziers either side of the duel ground in the training yard.
	for p in [map.DUEL_SPOT_A + Vector2i(-2, 0), map.DUEL_SPOT_B + Vector2i(2, 0)]:
		_add_light("brazier", tile_pos(p))
	# Altar candles burn day and night; the incense burner glows; the stove has its fire.
	for p in [map.INCENSE_SPOT, map.PRIOR_SPOT]:
		_add_light("candle", tile_pos(p) + Vector3(0, 0, -0.4), false)
	_add_light("hearth", tile_pos(map.BURNER) + Vector3(0, -0.1, 0), false, false)
	_add_light("hearth", tile_pos(map.COOK_SPOT) + Vector3(0, 0, -0.6), false, false)


func _add_light(kind: String, pos: Vector3, auto_night := true, with_prop := true) -> Node3D:
	var l = FlameLight.new()
	l.kind = kind
	l.auto_night = auto_night
	l.with_prop = with_prop
	l.position = pos
	add_child(l)
	lights.append(l)
	return l
