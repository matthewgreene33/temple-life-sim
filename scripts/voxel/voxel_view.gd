extends Node3D
## Voxel 3D view of the temple (prototype). The 2D simulation keeps running; this node rebuilds
## the world as blocks 0.7 units on a side (about 70% of a person's height and width) using the
## tileset sheets as face textures, with billboard sprites for props and people. It follows the
## 2D camera's position and zoom, so the same tour and controls drive both views.
##
## Switch on with the environment variable TEMPLE_VOXEL=1.

const U := 0.7                 # one tile / one block
const WALL_H := 1.05           # a wall is a block and a half tall
const ROOF_Y := 1.2
const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")
const DayNight = preload("res://scripts/render/day_night_cycle.gd")
const DiscipleSprite2D = preload("res://scripts/render/disciple_sprite_2d.gd")
const PITCH_DEG := 52.0        # camera elevation above the ground plane

var sim
var map
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var _cycle
var _builders := {}            # key -> {"st": SurfaceTool, "mat": StandardMaterial3D}
var _roofs := {}               # room id -> {"mi": MeshInstance3D, "mat": StandardMaterial3D, "a": float}
var _people: Array = []        # {"d": disciple, "vp": SubViewport, "sprite": Sprite3D}
var _statics: Array = []


func setup(s) -> void:
	sim = s
	map = s.map
	_cycle = DayNight.new()
	_make_camera_and_light()
	_build_ground()
	_build_walls()
	_build_roofs()
	_build_objects()
	_build_scenery()
	_flush()
	_build_people()
	_hide_2d_world()


# ---------------------------------------------------------------- mesh helpers

func _b(key: String, tex: Texture2D, color_vertex := true) -> SurfaceTool:
	if not _builders.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var m := StandardMaterial3D.new()
		if tex != null:
			m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.vertex_color_use_as_albedo = color_vertex
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		_builders[key] = {"st": st, "mat": m}
	return _builders[key]["st"]


func _uv(tex: Texture2D, src: Rect2, corner: int) -> Vector2:
	var sz := Vector2(tex.get_width(), tex.get_height())
	var corners: Array = [Vector2(src.position.x, src.end.y), Vector2(src.end.x, src.end.y), Vector2(src.end.x, src.position.y), Vector2(src.position.x, src.position.y)]
	var pt: Vector2 = corners[corner]
	return pt / sz


func _quad(st: SurfaceTool, tex: Texture2D, src: Rect2, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, col := Color.WHITE) -> void:
	var pts := [a, b, c, d]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_color(col)
		st.set_uv(_uv(tex, src, idx) if tex != null else Vector2.ZERO)
		st.add_vertex(pts[idx])


func _flush() -> void:
	for key in _builders.keys():
		var e: Dictionary = _builders[key]
		var mesh: ArrayMesh = (e["st"] as SurfaceTool).commit()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = e["mat"]
		add_child(mi)
	_builders.clear()


func _world(t: Vector2i) -> Vector3:
	return Vector3(t.x * U, 0.0, t.y * U)


# ---------------------------------------------------------------- the world

func _make_camera_and_light() -> void:
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 14.0
	cam.near = 0.1
	cam.far = 200.0
	add_child(cam)
	cam.current = true
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58.0, -35.0, 0.0)
	sun.light_energy = 1.0
	add_child(sun)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.55, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.78)
	env.ambient_light_energy = 0.7
	we.environment = env
	add_child(we)


func _build_ground() -> void:
	var floor_tex: Texture2D = VectoraithTiles.sheet_texture(0)
	var terr: Texture2D = VectoraithTiles.terrain_texture()
	var x0 := -18
	var x1: int = map.W + 12
	var y0 := -18
	var y1: int = map.H + 10
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.season_seed
	for y in range(y0, y1):
		for x in range(x0, x1):
			var t := Vector2i(x, y)
			var inside: bool = x >= 0 and x < map.temple_w and y >= 0 and y < map.temple_h
			var tex: Texture2D = terr
			var src: Rect2
			var col := Color.WHITE
			var h := 0.0
			if inside:
				var k: int = map.kind[map.idx(t)]
				var rid: String = map.room_ids[map.idx(t)]
				if k == map.WATER:
					src = VectoraithTiles.TERRAIN_FILL["water"][0]
					h = -0.08
				elif map.bridge_tiles.has(t):
					src = VectoraithTiles.TERRAIN_FILL["water"][0]
					h = -0.08
				elif k == map.WALL:
					src = VectoraithTiles.FLOORS[0]
					tex = floor_tex
				elif rid == "courtyard" and map.theme != "stone" and not map.paths.has(t):
					var opts: Array = VectoraithTiles.TERRAIN_FILL[map.theme]
					src = opts[(x * 7 + y * 11) % opts.size()]
				else:
					tex = floor_tex
					src = VectoraithTiles.FLOORS[(x * 3 + y * 5) % 4]
					if rid != "courtyard" and rid != "" and map.rooms.has(rid):
						col = Color(1, 1, 1).lerp((map.rooms[rid]["floor"] as Color).lightened(0.35), 0.7)
			else:
				var mountain: bool = y < 0 or x < -2 or x >= map.temple_w + 3
				var on_road: bool = y >= map.temple_h and (x == map.GATE_INSIDE.x or x == map.GATE_INSIDE.x + 1)
				var river: bool = y >= map.temple_h + 11 and y < map.temple_h + 14
				if river:
					src = VectoraithTiles.TERRAIN_FILL["water"][0]
					h = -0.08
				elif on_road:
					tex = floor_tex
					src = VectoraithTiles.FLOORS[(y * 3 + x) % 4]
				else:
					var g := "dirt" if mountain else ("dirt" if map.theme == "dirt" else "grass")
					src = VectoraithTiles.TERRAIN_FILL[g][(x * 7 + y * 13) % 4]
					if mountain:
						col = Color(0.8, 0.84, 0.76)
			var o := _world(t)
			var key := "tex_floor" if tex == floor_tex else "tex_terr"
			var st := _b(key, tex)
			_quad(st, tex, src, Vector3(o.x, h, o.z + U), Vector3(o.x + U, h, o.z + U), Vector3(o.x + U, h, o.z), Vector3(o.x, h, o.z), Vector3.UP, col)


func _is_wall(t: Vector2i) -> bool:
	return map.in_bounds(t) and map.kind[map.idx(t)] == map.WALL


func _build_walls() -> void:
	var tex: Texture2D = VectoraithTiles.sheet_texture(0)
	var slate := Color(0.26, 0.28, 0.33)
	var top_st := _b("flat", null)
	var st := _b("tex_floor", tex)
	for y in map.temple_h:
		for x in map.temple_w:
			var t := Vector2i(x, y)
			if not _is_wall(t):
				continue
			var o := _world(t)
			var north: bool = _is_wall(t + Vector2i(0, -1))
			var south: bool = _is_wall(t + Vector2i(0, 1))
			var east: bool = _is_wall(t + Vector2i(1, 0))
			var west: bool = _is_wall(t + Vector2i(-1, 0))
			var vertical: bool = (north or south) and not (east or west)
			var side_src: Rect2 = VectoraithTiles.RED_COLUMN if vertical else VectoraithTiles.RED_WALL
			var y1 := WALL_H
			# top cap
			_quad(top_st, null, Rect2(), Vector3(o.x, y1, o.z + U), Vector3(o.x + U, y1, o.z + U), Vector3(o.x + U, y1, o.z), Vector3(o.x, y1, o.z), Vector3.UP, slate)
			if not south:
				_quad(st, tex, side_src, Vector3(o.x, 0, o.z + U), Vector3(o.x + U, 0, o.z + U), Vector3(o.x + U, y1, o.z + U), Vector3(o.x, y1, o.z + U), Vector3(0, 0, 1))
			if not north:
				_quad(st, tex, side_src, Vector3(o.x + U, 0, o.z), Vector3(o.x, 0, o.z), Vector3(o.x, y1, o.z), Vector3(o.x + U, y1, o.z), Vector3(0, 0, -1))
			if not east:
				_quad(st, tex, side_src, Vector3(o.x + U, 0, o.z + U), Vector3(o.x + U, 0, o.z), Vector3(o.x + U, y1, o.z), Vector3(o.x + U, y1, o.z + U), Vector3(1, 0, 0))
			if not west:
				_quad(st, tex, side_src, Vector3(o.x, 0, o.z), Vector3(o.x, 0, o.z + U), Vector3(o.x, y1, o.z + U), Vector3(o.x, y1, o.z), Vector3(-1, 0, 0))


func _build_roofs() -> void:
	var tex: Texture2D = VectoraithTiles.sheet_texture(1)
	var gold_tex: Texture2D = VectoraithTiles.sheet_texture(2)
	for id in map.rooms.keys():
		if id == "courtyard":
			continue
		var r: Rect2i = map.rooms[id]["rect"]
		var style: Dictionary = _style(id)
		var use_gold: bool = style.get("gold", false)
		var tx: Texture2D = gold_tex if use_gold else tex
		var src := Rect2(64, 30, 32, 32) if use_gold else Rect2(32, 56, 32, 32)
		var tint: Color = style.get("roof_tint", Color.WHITE)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var over := 0.22
		var xa: float = r.position.x * U - over
		var xb: float = r.end.x * U + over
		var za: float = r.position.y * U - over
		var zb: float = r.end.y * U + over
		var ym: float = ROOF_Y + 0.28   # ridge
		var xm: float = (xa + xb) * 0.5
		# two slopes (a real roof, not a lid): the ridge runs east-west
		var zm: float = (za + zb) * 0.5
		var pts_n := [Vector3(xa, ROOF_Y, za), Vector3(xb, ROOF_Y, za), Vector3(xb, ym, zm), Vector3(xa, ym, zm)]
		var pts_s := [Vector3(xa, ym, zm), Vector3(xb, ym, zm), Vector3(xb, ROOF_Y, zb), Vector3(xa, ROOF_Y, zb)]
		var nw := Vector3(0, 0.6, -0.8).normalized()
		var sw := Vector3(0, 0.6, 0.8).normalized()
		# tile the texture across the slope
		var cols: int = max(1, int(round((xb - xa) / U)))
		var rows: int = max(1, int(round((zb - za) / U * 0.5)))
		for i in cols:
			for j in rows:
				var fx0: float = float(i) / cols
				var fx1: float = float(i + 1) / cols
				var fy0: float = float(j) / rows
				var fy1: float = float(j + 1) / rows
				var xN0: float = lerpf(xa, xb, fx0)
				var xN1: float = lerpf(xa, xb, fx1)
				var zN0: float = lerpf(za, zm, fy0)
				var zN1: float = lerpf(za, zm, fy1)
				var yN0: float = lerpf(ROOF_Y, ym, fy0)
				var yN1: float = lerpf(ROOF_Y, ym, fy1)
				_quad(st, tx, src, Vector3(xN0, yN1, zN1), Vector3(xN1, yN1, zN1), Vector3(xN1, yN0, zN0), Vector3(xN0, yN0, zN0), nw, tint)
				var zS0: float = lerpf(zm, zb, fy0)
				var zS1: float = lerpf(zm, zb, fy1)
				var yS0: float = lerpf(ym, ROOF_Y, fy0)
				var yS1: float = lerpf(ym, ROOF_Y, fy1)
				_quad(st, tx, src, Vector3(xN0, yS1, zS1), Vector3(xN1, yS1, zS1), Vector3(xN1, yS0, zS0), Vector3(xN0, yS0, zS0), sw, tint.darkened(0.12))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tx
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		add_child(mi)
		_roofs[id] = {"mi": mi, "mat": mat, "a": 1.0}


func _style(id: String) -> Dictionary:
	if map.building_styles.has(id):
		return map.building_styles[id]
	return {}


func _box(st: SurfaceTool, o: Vector3, sz: Vector3, col: Color) -> void:
	var x0: float = o.x
	var x1: float = o.x + sz.x
	var z0: float = o.z
	var z1: float = o.z + sz.z
	var y0: float = o.y
	var y1: float = o.y + sz.y
	var shade := [col, col.darkened(0.15), col.darkened(0.3)]
	_quad(st, null, Rect2(), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.UP, shade[0])
	_quad(st, null, Rect2(), Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3(0, 0, 1), shade[1])
	_quad(st, null, Rect2(), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(1, 0, 0), shade[2])
	_quad(st, null, Rect2(), Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(-1, 0, 0), shade[2])
	_quad(st, null, Rect2(), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(0, 0, -1), shade[1])


const BLOCKS := {
	"altar": [Color(0.55, 0.12, 0.10), 0.5], "cushion": [Color(0.85, 0.52, 0.18), 0.12], "bed": [Color(0.8, 0.74, 0.6), 0.25],
	"table": [Color(0.5, 0.3, 0.16), 0.45], "seat": [Color(0.36, 0.22, 0.12), 0.25], "stove": [Color(0.3, 0.28, 0.27), 0.6],
	"woodpile": [Color(0.48, 0.32, 0.18), 0.45], "log": [Color(0.44, 0.29, 0.16), 0.3], "board": [Color(0.4, 0.24, 0.12), 0.8],
	"burner": [Color(0.55, 0.42, 0.22), 0.35], "well": [Color(0.55, 0.55, 0.57), 0.4], "statue": [Color(0.85, 0.68, 0.22), 0.9],
	"chest": [Color(0.42, 0.24, 0.12), 0.3], "screen": [Color(0.75, 0.68, 0.55), 0.9],
}


func _build_objects() -> void:
	var st := _b("flat", null)
	for t in map.objects.keys():
		var what: String = map.objects[t]
		var o := _world(t)
		if BLOCKS.has(what):
			var b: Array = BLOCKS[what]
			var inset := 0.08
			_box(st, Vector3(o.x + inset, 0, o.z + inset), Vector3(U - 2 * inset, float(b[1]), U - 2 * inset), b[0])
		elif what.begins_with("prop:") or what == "tree" or what == "lantern":
			var name_ := what.substr(5) if what.begins_with("prop:") else what
			_prop_sprite(name_, Vector3(o.x + U * 0.5, 0, o.z + U))


func _prop_sprite(name_: String, at: Vector3) -> void:
	if name_ == "none":
		return
	var sheet := 1
	var src := Rect2()
	var scale := 1.0
	if VectoraithTiles.PROPS.has(name_):
		var p: Array = VectoraithTiles.PROPS[name_]
		sheet = int(p[0])
		src = Rect2(p[1])
		if p.size() > 3:
			scale = float(p[3])
	elif VectoraithTiles.CROPS.has(name_):
		var c: Array = VectoraithTiles.CROPS[name_]
		src = Rect2(c[0])
		if c.size() > 2:
			sheet = int(c[2])
	else:
		return
	_sprite3d(sheet, src, at, scale)


func _sprite3d(sheet: int, src: Rect2, at: Vector3, scale := 1.0) -> Sprite3D:
	var tex: Texture2D = VectoraithTiles.sheet_texture(sheet)
	if tex == null:
		return null
	var at_tex := AtlasTexture.new()
	at_tex.atlas = tex
	at_tex.region = src
	var sp := Sprite3D.new()
	sp.texture = at_tex
	sp.pixel_size = U / 32.0 * scale
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.centered = true
	sp.position = at + Vector3(0, src.size.y * sp.pixel_size * 0.5, 0)
	add_child(sp)
	return sp


func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.season_seed * 31 + 7
	var tw: int = map.temple_w
	var th: int = map.temple_h
	var road_x: int = map.GATE_INSIDE.x
	var buildings := [
		[3, Rect2(36, 8, 152, 226)], [3, Rect2(262, 8, 186, 232)], [3, Rect2(3, 262, 156, 246)], [3, Rect2(262, 262, 216, 248)],
		[6, Rect2(3, 40, 156, 190)], [6, Rect2(258, 5, 160, 225)],
		[7, Rect2(2, 65, 222, 232)], [7, Rect2(288, 65, 222, 232)], [7, Rect2(2, 312, 222, 198)], [7, Rect2(290, 345, 222, 166)],
	]
	for ry in [th + 2, th + 6, th + 15, th + 20, th + 25]:
		for side in [-1, 1]:
			var b: Array = buildings[rng.randi_range(0, buildings.size() - 1)]
			_sprite3d(int(b[0]), b[1], Vector3((road_x + 1 + side * 6) * U, 0, (ry + 5) * U), 0.72)
	_sprite3d(4, Rect2(0, 28, 400, 484), Vector3(tw * 0.5 * U, 0, -2.0 * U), 0.5)
	_sprite3d(5, Rect2(0, 8, 352, 504), Vector3((tw + 9) * U, 0, th * 0.5 * U), 0.45)
	for i in 150:
		var tx: int = rng.randi_range(-18, map.W + 11)
		var ty: int = rng.randi_range(-18, map.H + 9)
		if tx >= -1 and tx <= tw and ty >= -1 and ty <= th:
			continue
		if absi(tx - road_x) < 9 and ty >= th:
			continue
		if ty >= th + 10 and ty <= th + 14:
			continue
		if rng.randf() < 0.3:
			_sprite3d(2, Rect2(26, 256, 76, 86), Vector3(tx * U + U * 0.5, 0, ty * U + U), 0.9)
		else:
			_sprite3d(1, Rect2(224, 288, 32, 64), Vector3(tx * U + U * 0.5, 0, ty * U + U))


# ---------------------------------------------------------------- people

func _build_people() -> void:
	for d in sim.cast:
		var vp := SubViewport.new()
		vp.size = Vector2i(48, 72)
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.disable_3d = true
		var art = DiscipleSprite2D.new()
		vp.add_child(art)
		art.position = Vector2(24, 58)
		art.setup(d)
		add_child(vp)
		var sp := Sprite3D.new()
		sp.texture = vp.get_texture()
		sp.pixel_size = U / 32.0
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.centered = true
		add_child(sp)
		_people.append({"d": d, "vp": vp, "sprite": sp, "art": art})


func _hide_2d_world() -> void:
	for c in sim.get_children():
		if c is Node2D and not (c is Camera2D) and c != self:
			c.visible = false


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if sim == null:
		return
	# Follow the 2D camera: same position, same zoom.
	var p: Vector2 = sim.camera.position
	var target := Vector3(p.x / 32.0 * U, 0.0, p.y / 32.0 * U)
	var pitch := deg_to_rad(PITCH_DEG)
	cam.position = target + Vector3(0, sin(pitch), cos(pitch)) * 40.0
	cam.look_at(target, Vector3.UP)
	var vh: float = get_viewport().get_visible_rect().size.y
	cam.size = vh * U / (32.0 * sim.camera.zoom.x)
	# Day and night.
	_cycle.minutes = fposmod(sim.total_minutes, 1440.0)
	var k: Dictionary = _cycle.sample()
	sun.light_color = k["sun"]
	sun.light_energy = clampf(float(k["e"]), 0.25, 1.15)
	env.ambient_light_color = (k["amb"] as Color).lerp(Color.WHITE, 0.45)
	env.background_color = (k["hor"] as Color).lerp(Color(0.5, 0.6, 0.7), 0.4)
	# People: place the billboards; hide the sleeping and the fallen.
	for e in _people:
		var d = e["d"]
		var sp: Sprite3D = e["sprite"]
		sp.visible = not d.down and not d.get("gone")
		var pos: Vector2 = d.position
		sp.position = Vector3(pos.x / 32.0 * U, 0.0, pos.y / 32.0 * U) + Vector3(0, 22.0 * sp.pixel_size, 0)
	# Roofs fade away over anyone's head and under the mouse (no mouse in this prototype: occupancy only).
	var occupied := {}
	for d in sim.cast:
		var rid: String = map.room_at(d.tile)
		if rid != "":
			occupied[rid] = true
	for id in _roofs.keys():
		var r: Dictionary = _roofs[id]
		var want := 0.0 if occupied.has(id) else 1.0
		r["a"] = move_toward(float(r["a"]), want, delta * 3.0)
		(r["mat"] as StandardMaterial3D).albedo_color = Color(1, 1, 1, float(r["a"]))
		(r["mi"] as MeshInstance3D).visible = float(r["a"]) > 0.02
