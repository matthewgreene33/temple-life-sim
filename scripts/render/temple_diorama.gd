extends Node3D
## Builds the temple grounds from TempleMap as a 3D diorama for the HD-2D view: pixel
## textured floors and courtyard stone, see-through walls (whichever side of a building faces
## the camera fades so you can see in, from any direction: shaders/hd2d/wall_cutaway.gdshader),
## simple props, and the lights: lanterns at every door,
## braziers round the training yard, candles on the altar, the kitchen stove's fire.
##
## One map tile = one world unit = 32 sprite pixels. Tile (x, y) sits at (x + 0.5, 0, y + 0.5).

const Arena := preload("res://scripts/kungfu/arena.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const TempleProps = preload("res://scripts/render/temple_props.gd")
const TempleFoci = preload("res://scripts/render/temple_foci.gd")
const TempleTraits = preload("res://scripts/worldgen/temple_traits.gd")
const FlameLight = preload("res://scripts/render/flame_light.gd")
const NormalMapGen = preload("res://scripts/render/normal_map_gen.gd")
const WALL_SHADER := preload("res://shaders/hd2d/wall_cutaway.gdshader")
const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")

const WALL_H := TempleMap.WALL_HEIGHT            # tall enough that the halls' roofs sit on walls, not on the ground
const CUTAWAY_H := 0.35
const OUTER_H := 1.1
const WALL_COL := Color(0.58, 0.16, 0.12)
const WALL_TOP := Color(0.20, 0.21, 0.24)

var map
var lights: Array = []
var wall_material: ShaderMaterial    # set camera_back on it to choose which walls fade
var _door_lights := {}
var structures
var _walls_dirty := false
var _props_dirty := false
var focus_node: Node3D          # the Sacred Focus on its tiles (temple_foci.gd)


func build(temple_map = null, building_state = null) -> void:
	structures = building_state
	if structures != null:
		structures.structure_changed.connect(_structure_changed)
		structures.roof_changed.connect(_mark_walls_dirty)
		structures.debris_changed.connect(_props_changed)
	map = temple_map if temple_map else TempleMap.new()
	_build_ground()
	_build_walls()
	_build_props()
	_build_lights()


# Coalesce a whole breach into one mesh update. Reuse the existing nodes and
# materials, so the lights, ground and unrelated props stay intact.
func _structure_changed(t: Vector2i, _broken: bool, _cause: String) -> void:
	var part: Dictionary = structures.parts.get(t, {})
	if part.get("orig_kind") == TempleMap.WALL:
		_mark_walls_dirty()
	elif part.get("kind") == "furniture" or _cause == "moved":
		_props_changed()


func _props_changed() -> void:
	if not _props_dirty and has_node("Props"):
		_props_dirty = true
		_build_props.call_deferred()


func _mark_walls_dirty() -> void:
	if not _walls_dirty:
		_walls_dirty = true
		_build_walls.call_deferred()


static func tile_pos(t: Vector2i) -> Vector3:
	return Vector3(t.x + 0.5, 0.0, t.y + 0.5)


# ---------------------------------------------------------------- ground

## Every tile's floor comes from TempleMap.floor_at(), the same floor type the flat map draws, and
## is textured with that type's own pixel tile from the pack (a shared atlas of every floor type).
func _build_ground() -> void:
	var atlas := _floor_atlas()
	var cells: Dictionary = atlas["cells"]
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
			var type: String = map.floor_at(t)
			var gy := 0.0
			var col: Color = map.floor_tint(t)
			if type == "water":
				gy = -0.12
				if map.area_at(t) == "hot_spring":
					col = Color(0.82, 0.98, 0.92)   # milky, mineral water
					gy = -0.08
			# A touch darker than the flat map's tiles: the diorama's sun and haze brighten the ground.
			col = col.darkened(rng.randf_range(0.16, 0.22))
			var tiles: Array = VectoraithTiles.FLOOR_TYPES.get(type, VectoraithTiles.FLOOR_TYPES["brick"])["tiles"]
			var cell: Rect2 = cells.get([type, posmod(TempleMap.floor_variant(t), tiles.size())], cells.get(["brick", 0], Rect2(0, 0, 1, 1)))
			var corners := [Vector3(x, gy, y), Vector3(x + 1, gy, y), Vector3(x + 1, gy, y + 1), Vector3(x, gy, y + 1)]
			var uvs := [cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)]
			for vi in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.set_uv(uvs[vi])
				st.add_vertex(corners[vi])
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = atlas["albedo"]
	m.normal_enabled = true
	m.normal_texture = atlas["normal"]
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	mi.material_override = m
	mi.name = "Ground"
	add_child(mi)


## One texture holding every tile of every floor type (8 tiles to a row), with a normal map made
## from each tile's dark seams so stones and boards catch the light.
## cells: [type, variant] -> UV rect.
static func _floor_atlas() -> Dictionary:
	var images := VectoraithTiles.floor_tile_images()
	var entries: Array = []
	for type in VectoraithTiles.FLOOR_TYPES.keys():
		for v in (VectoraithTiles.FLOOR_TYPES[type]["tiles"] as Array).size():
			entries.append([type, v])
	var cols := 8
	var rows := ceili(float(entries.size()) / cols)
	var albedo := Image.create(cols * 32, rows * 32, false, Image.FORMAT_RGBA8)
	var normal := Image.create(cols * 32, rows * 32, false, Image.FORMAT_RGBA8)
	albedo.fill(Color(0.6, 0.6, 0.6))
	normal.fill(Color(0.5, 0.5, 1.0))
	var cells := {}
	var size := Vector2(cols * 32, rows * 32)
	for n in entries.size():
		var e: Array = entries[n]
		var at := Vector2i((n % cols) * 32, (n / cols) * 32)
		var tile: Image = images.get(e)
		if tile == null:
			tile = _fallback_tile(e[0])
		albedo.blit_rect(tile, Rect2i(0, 0, 32, 32), at)
		normal.blit_rect(_tile_normal(tile, e[0]), Rect2i(0, 0, 32, 32), at)
		# Inset a hair so nearest sampling never reaches the neighbouring tile.
		var inset := Vector2(0.02, 0.02)
		cells[e] = Rect2((Vector2(at) + inset) / size, (Vector2(32, 32) - inset * 2.0) / size)
	return {"albedo": ImageTexture.create_from_image(albedo), "normal": ImageTexture.create_from_image(normal), "cells": cells}


## A tile's normal map: the darkest pixels (grout, board seams) are treated as gaps so the pieces
## between them get a bevel. Soft ground (grass, earth, sand, water) only gets a gentle shade.
## Worked out on the tile repeated 3x3 so the bevel wraps round seamlessly.
static func _tile_normal(tile: Image, type: String) -> Image:
	var soft: bool = type in ["grass", "lush_grass", "meadow", "moss", "dirt", "sand", "water"]
	var big := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var lum := PackedFloat32Array()
	lum.resize(1024)
	var mean := 0.0
	for y in 32:
		for x in 32:
			var c := tile.get_pixel(x, y)
			lum[y * 32 + x] = c.get_luminance()
			mean += c.get_luminance()
	mean /= 1024.0
	for y in 96:
		for x in 96:
			var l := lum[(y % 32) * 32 + (x % 32)]
			var gap := not soft and l < mean - 0.16
			big.set_pixel(x, y, Color(l, l, l, 0.0 if gap else 1.0))
	var n := NormalMapGen.generate(big, 2.0, 0.6 if soft else 1.2, 0.5 if soft else 0.15)
	return n.get_region(Rect2i(32, 32, 32, 32))


## Used only if the tileset pack is missing: a plain tile in the floor's rough colour.
static func _fallback_tile(type: String) -> Image:
	var c: Color = {"grass": Color(0.42, 0.6, 0.32), "lush_grass": Color(0.38, 0.62, 0.28), "meadow": Color(0.4, 0.62, 0.3),
		"moss": Color(0.55, 0.7, 0.35), "dirt": Color(0.5, 0.4, 0.27), "sand": Color(0.85, 0.78, 0.6),
		"water": Color(0.5, 0.78, 0.82), "planks": Color(0.5, 0.33, 0.2), "planks_long": Color(0.45, 0.3, 0.18),
		"sandstone": Color(0.86, 0.78, 0.6)}.get(type, Color(0.72, 0.72, 0.7))
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return img


# ---------------------------------------------------------------- walls

# The beam and lanterns depend on the original door frame. A gap beside
# either jamb removes them until the supports and roof have been repaired.
func _door_frame_intact(def: Dictionary) -> bool:
	if structures == null:
		return true
	var roof := str(def.get("shared_roof", def["id"]))
	if structures.roofs.get(roof, {}).get("broken", false):
		return false
	for door in def["doors"]:
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var part: Dictionary = structures.parts.get(door + offset, {})
			if part.get("orig_kind") == TempleMap.WALL and part["broken"]:
				return false
	return true


func _build_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom(1, Color(-999, -999, 0, 0))
	for y in TempleMap.H:
		for x in TempleMap.W:
			var t := Vector2i(x, y)
			var k: int = map.kind[map.idx(t)]
			if k == TempleMap.ROCK:
				st.set_custom(0, Color(0, 0, 0, 0))
				# The mountain outside the walls: mossy rock in uneven steps.
				var rh := 0.35 + float((x * 7 + y * 13) % 5) * 0.12
				_box(st, Vector3(x, 0, y), Vector3(1, rh, 1), Color(0.36, 0.42, 0.30).darkened(float((x + y * 3) % 4) * 0.04))
				continue
			if k != TempleMap.WALL:
				continue
			_wall_tile(st, t, _wall_height(t))
	# A lintel over every door of a hall, so the eave beam runs on across the doorway.
	for id in map.rooms.keys():
		var def: Dictionary = map.rooms[id]
		if id == "courtyard" or not def.has("rect") or not def.has("doors"):
			continue
		var rect: Rect2i = def["rect"]
		var intact := _door_frame_intact(def)
		for dr in def["doors"]:
			var dt := Vector2i(dr)
			if _door_lights.has(dt):
				_door_lights[dt].visible = intact
			if not intact:
				continue
			var dout := _outward(dt)
			st.set_custom(0, Color(dout.x, dout.y, 0, WALL_H + 0.17))   # fades with its wall
			st.set_custom(1, Color(dt.x + 0.5, dt.y + 0.5, 0, 0))
			var along_x := dt.y == rect.position.y or dt.y == rect.end.y - 1
			_front_beam(st, float(dt.x), float(dt.y), along_x)
	# The mountain gate: two red pillars and a lintel over the wall's gap, just south of the
	# tile inside the gate.
	var g: Vector2i = map.GATE_INSIDE
	st.set_custom(0, Color(0, 0, 1, 0))
	st.set_custom(1, Color(-999, -999, 0, 0))
	for gx in [g.x - 0.35, g.x + 1.05]:
		_box(st, Vector3(gx, 0, g.y + 1.3), Vector3(0.3, 2.4, 0.4), _theme_colour("pillar", Color(0.72, 0.14, 0.10)))
	_box(st, Vector3(g.x - 0.65, 2.4, g.y + 1.2), Vector3(2.3, 0.3, 0.6), WALL_TOP)
	if _walls_dirty:
		_walls_dirty = false
		get_node("Walls").mesh = st.commit()
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	wall_material = ShaderMaterial.new()
	wall_material.shader = WALL_SHADER
	wall_material.set_shader_parameter("solid_height", CUTAWAY_H)
	mi.material_override = wall_material
	mi.name = "Walls"
	add_child(mi)


## One tile of wall: a stone plinth, the wall in its building's colour, a tiled coping with a
## ridge along the wall's run, lacquered posts at corners, ends and every few tiles, and lattice
## windows along the straight runs of the tall walls.
func _wall_tile(st: SurfaceTool, t: Vector2i, h: float) -> void:
	var x := float(t.x)
	var y := float(t.y)
	var col := _wall_col_at(t)
	var l := _is_wall(t + Vector2i(-1, 0))
	var r := _is_wall(t + Vector2i(1, 0))
	var u := _is_wall(t + Vector2i(0, -1))
	var d := _is_wall(t + Vector2i(0, 1))
	var along_x := (l or r) and not (u or d)
	var along_z := (u or d) and not (l or r)
	var tall := h >= WALL_H - 0.01
	var plinth := minf(0.22, h * 0.6)
	var out := _outward(t)
	var cracked: bool = structures != null and structures.parts.get(t, {}).get("cracked", false)
	st.set_custom(1, Color(x + 0.5, y + 0.5, 1.0 if cracked else 0.0, 0))
	var cut := Color(out.x, out.y, 0, h + 0.17)    # the wall fades when this side faces the camera
	var keep := cut   # the eave beam fades with its wall
	st.set_custom(0, cut)
	_box(st, Vector3(x, 0, y), Vector3(1, plinth, 1), Color(0.40, 0.39, 0.37).darkened(0.05 if (t.x + t.y) % 2 == 0 else 0.0))
	_box(st, Vector3(x, plinth, y), Vector3(1, h - plinth, 1), col)
	# Posts: wood-brown on red walls, red lacquer on pale ones.
	var red_wall := col.r > col.g * 2.0
	var post_col := Color(0.32, 0.18, 0.10) if red_wall else Color(0.62, 0.14, 0.10)
	var style := _style_at(t)
	if style.has("pillar"):
		post_col = style["pillar"]
	else:
		post_col = _theme_colour("pillar_alt", post_col)
	var straight := along_x or along_z
	var post := h > 0.6 and (not straight or (t.x + t.y) % 3 == 0)
	if post:
		_box(st, Vector3(x - 0.03, plinth, y - 0.03), Vector3(1.06, h - plinth, 1.06), post_col)
	elif tall and straight and (t.x + t.y) % 3 == 1 and map.rooms.has(map.room_ids[map.idx(t)]):
		_window(st, x, y, along_x)
	# A beam under the eaves along every hall wall (hidden inside a solid wall; it shows the
	# eave line where the wall meets a doorway).
	var rid: String = map.room_ids[map.idx(t)]
	if tall and rid != "courtyard" and map.rooms.has(rid) and map.rooms[rid].has("rect"):
		st.set_custom(0, keep)
		_front_beam(st, x, y, not along_z)
		st.set_custom(0, cut)
	# Coping: dark tiles overhanging both faces, with a ridge along the run.
	_box(st, Vector3(x - 0.1, h, y - 0.1), Vector3(1.2, 0.1, 1.2), WALL_TOP)
	if along_z:
		_box(st, Vector3(x + 0.38, h + 0.1, y), Vector3(0.24, 0.07, 1.0), WALL_TOP.darkened(0.25))
	else:
		_box(st, Vector3(x, h + 0.1, y + 0.38), Vector3(1.0, 0.07, 0.24), WALL_TOP.darkened(0.25))


## The beam under a hall's eaves, with a painted band below it, running along x or along z.
func _front_beam(st: SurfaceTool, x: float, y: float, along_x := true) -> void:
	var style := _style_at(Vector2i(int(x), int(y)))
	var beam: Color = Color(style["pillar"]).darkened(0.2) if style.has("pillar") else Color(0.48, 0.10, 0.08)
	var band: Color = style.get("band", Color(0.30, 0.42, 0.40))
	if along_x:
		_box(st, Vector3(x, WALL_H - 0.22, y + 0.34), Vector3(1.0, 0.3, 0.32), beam)
		_box(st, Vector3(x, WALL_H - 0.36, y + 0.4), Vector3(1.0, 0.1, 0.2), band)
	else:
		_box(st, Vector3(x + 0.34, WALL_H - 0.22, y), Vector3(0.32, 0.3, 1.0), beam)
		_box(st, Vector3(x + 0.4, WALL_H - 0.36, y), Vector3(0.2, 0.1, 1.0), band)


## Which way a wall tile's outside faces, on the ground (x, z). A hall's wall faces away from
## its room; the temple's outer wall faces away from the temple's middle.
func _outward(t: Vector2i) -> Vector2:
	var rid: String = map.room_ids[map.idx(t)]
	if map.rooms.has(rid) and map.rooms[rid].has("rect") and rid != "courtyard":
		var r: Rect2i = map.rooms[rid]["rect"]
		var n := Vector2.ZERO
		if t.x == r.position.x: n.x -= 1.0
		if t.x == r.end.x - 1: n.x += 1.0
		if t.y == r.position.y: n.y -= 1.0
		if t.y == r.end.y - 1: n.y += 1.0
		if n != Vector2.ZERO:
			return n.normalized()
	var c := Vector2(TempleMap.W, TempleMap.H) * 0.5
	var d := Vector2(t) + Vector2(0.5, 0.5) - c
	# Snap to the wall's side: compare against the map's shape, not just the larger offset.
	if absf(d.x) / float(TempleMap.W) > absf(d.y) / float(TempleMap.H):
		return Vector2(signf(d.x), 0)
	return Vector2(0, signf(d.y))


## The building style (temple colours) of the room a tile belongs to, or {} for the outer wall.
func _style_at(t: Vector2i) -> Dictionary:
	if not map.in_bounds(t):
		return {}
	var rid: String = map.room_ids[map.idx(t)]
	rid = str(map.rooms.get(rid, {}).get("shared_roof", rid))
	var styles = map.get("building_styles")
	if styles is Dictionary and styles.has(rid):
		return styles[rid]
	return {}


## A colour from the temple's theme (temple_traits.gd), or the fallback for a hand-made map.
func _theme_colour(key: String, fallback: Color) -> Color:
	var tr = map.get("traits")
	if not (tr is Dictionary) or not TempleTraits.THEMES.has(tr.get("theme", "")):
		return fallback
	return TempleTraits.THEMES[tr["theme"]].get(key, fallback)


## A wooden lattice window through the wall, seen from both sides.
func _window(st: SurfaceTool, x: float, y: float, along_x: bool) -> void:
	var frame := Color(0.30, 0.18, 0.10)
	var paper := Color(0.86, 0.80, 0.64)
	# Work in (a, b): a along the wall, b through it.
	var put := func(a: float, h0: float, b: float, sa: float, sh: float, sb: float, c: Color) -> void:
		if along_x:
			_box(st, Vector3(x + a, h0, y + b), Vector3(sa, sh, sb), c)
		else:
			_box(st, Vector3(x + b, h0, y + a), Vector3(sb, sh, sa), c)
	put.call(0.16, 0.92, -0.03, 0.68, 0.72, 1.06, frame)
	put.call(0.22, 0.98, -0.04, 0.56, 0.60, 1.08, paper)
	for i in 4:
		put.call(0.30 + i * 0.12, 0.98, -0.05, 0.03, 0.60, 1.10, frame)
	for j in 2:
		put.call(0.22, 1.16 + j * 0.2, -0.05, 0.56, 0.03, 1.10, frame)


func _is_wall(t: Vector2i) -> bool:
	return map.in_bounds(t) and map.kind[map.idx(t)] == TempleMap.WALL


## A building's walls in the style the temple generator gave it (red lacquer, whitewash,
## timber, grey stone...); the outer wall and anything unstyled stay temple red.
func _wall_col_at(t: Vector2i) -> Color:
	var rid: String = map.room_ids[map.idx(t)]
	rid = str(map.rooms.get(rid, {}).get("shared_roof", rid))    # a kitchen under the refectory's roof
	var styles = map.get("building_styles")
	if not (styles is Dictionary) or not styles.has(rid):
		return _theme_colour("outer", WALL_COL)
	var style: Dictionary = styles[rid]
	var tint: Color = style.get("tint", Color.WHITE)
	if str(style.get("wall", "")) == "wall_red":
		return Color(0.62, 0.16, 0.12) * tint
	return Color(0.86, 0.83, 0.76) * tint


## Full height everywhere: the side facing the camera is faded by the wall shader instead.
func _wall_height(t: Vector2i) -> float:
	var rid: String = map.room_ids[map.idx(t)]
	if not map.rooms.has(rid) or not map.rooms[rid].has("rect") or rid == "courtyard":
		return OUTER_H
	return WALL_H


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

## Clears the props off a patch of ground (a fight in the battle view stands there), or puts
## them back with center = null.
var clear_center = null          # Vector2 in tiles, or null
var clear_radius := 0.0
var clear_toward := Vector2.ZERO    # and the lane to the camera


## What the fight on stage has changed: tile -> object ("" for gone), and tile -> rubble colour.
## A real fight changes the temple too (arena.gd settle); practice puts everything back.
var staged := {}
var staged_rubble := {}


func stage_thing(t: Vector2i, what: String) -> void:
	staged[t] = what
	_props_changed()


func stage_rubble(t: Vector2i, col: Color) -> void:
	staged_rubble[t] = col
	_props_changed()


## One piece of furniture on its own, centred, for the moment it is in the air.
func prop_mesh(what: String, t: Vector2i) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	if not TempleProps.add(st, what, t, map):
		_box(st, Vector3(t.x + 0.1, 0, t.y + 0.1), Vector3(0.8, 0.5, 0.8), Color(0.47, 0.29, 0.16))
	var flat: ArrayMesh = st.commit()
	var out := SurfaceTool.new()
	out.append_from(flat, 0, Transform3D(Basis(), -Vector3(t.x + 0.5, 0.35, t.y + 0.5)))
	return out.commit()


func prop_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	return m


## Splinters, shards and torn paper on the ground.
func _rubble(st: SurfaceTool, t: Vector2i, amount: float, col: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(t)
	for i in 3 + int(amount * 9.0):
		var size := Vector3(rng.randf_range(0.08, 0.34), rng.randf_range(0.03, 0.09), rng.randf_range(0.05, 0.12))
		if rng.randf() < 0.5:
			size = Vector3(size.z, size.y, size.x)
		_box(st, Vector3(t.x + rng.randf_range(0.0, 0.7), 0.0, t.y + rng.randf_range(0.0, 0.8)), size, col.darkened(rng.randf_range(0.0, 0.35)))


func set_clear_area(center, radius: float, toward := Vector2.ZERO) -> void:
	if center == clear_center and radius == clear_radius and toward == clear_toward:
		return
	if center == null:
		staged.clear()
		staged_rubble.clear()
	clear_center = center
	clear_radius = radius
	clear_toward = toward
	_props_dirty = has_node("Props")
	_build_props()
	for l in lights:     # standing braziers too (lanterns hang on the walls and stay)
		if is_instance_valid(l) and l.kind == "brazier":
			l.visible = center == null or not Arena.steps_aside(Arena.tile_of(Vector2(l.position.x, l.position.z)), center, radius, toward)


func _build_props() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if structures != null:
		for t in structures.debris:
			_rubble(st, t, float(structures.debris[t]["amount"]), structures.MATERIALS[structures.debris[t]["mat"]]["color"])
	for t in staged_rubble:
		if structures == null or not structures.debris.has(t):
			_rubble(st, t, 0.7, staged_rubble[t])
	var things: Dictionary = map.objects
	if not staged.is_empty():
		things = map.objects.duplicate()
		things.merge(staged, true)
	var focus_at := Vector2i(-1, -1)   # stays so if the Focus is broken or cleared away
	for t in things.keys():
		var what: String = things[t]
		if what == "" or (clear_center != null and Arena.steps_aside(t, clear_center, clear_radius, clear_toward, what)):
			continue
		var o := Vector3(t.x, 0, t.y)
		if structures != null and structures.parts.get(t, {}).get("broken", false):
			continue
		if what == "statue" and map.objects.get(t + Vector2i(-1, 0), "") != "statue":
			focus_at = t
		if TempleProps.add(st, what, t, map):
			continue
		match what:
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
				# The trunk; temple_foliage.gd gives it a leafy crown.
				_box(st, o + Vector3(0.4, 0, 0.4), Vector3(0.2, 1.6, 0.2), Color(0.35, 0.24, 0.16))
			_:
				# Everything else (chests, urns, cots, desks, racks...) as a small block for now,
				# tinted by its name so the same kind of thing looks the same.
				# Lantern strings are lights instead, see _build_lights().
				if not what.begins_with("prop:lantern"):
					var hcol := Color.from_hsv(float(absi(what.hash()) % 360) / 360.0, 0.35, 0.55)
					_box(st, o + Vector3(0.2, 0, 0.2), Vector3(0.6, 0.45, 0.6), hcol)
	_place_focus(focus_at)
	if _props_dirty:
		_props_dirty = false
		get_node("Props").mesh = st.commit()
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = prop_material()
	mi.name = "Props"
	add_child(mi)


func _place_focus(t: Vector2i) -> void:
	var here := t != Vector2i(-1, -1)
	if focus_node == null:
		if not here:
			return
		focus_node = TempleFoci.new()
		focus_node.name = "SacredFocus"
		focus_node.kind = map.focus_id
		focus_node.design = map.focus_design
		add_child(focus_node)
	focus_node.visible = here
	if here:
		focus_node.position = Vector3(t.x, 0, t.y)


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
			var lantern := _add_light("lantern", tile_pos(out) + Vector3(0.35, 0, 0.0))
			_door_lights[d] = lantern
			lantern.visible = _door_frame_intact(def)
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
