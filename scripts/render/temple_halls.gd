extends Node3D
## Curved tiled roofs over the temple's buildings for the HD-2D diorama (diorama_view.gd).
##
## Every room except the courtyard gets a roof: two concave slopes along the building's long
## side, eaves that overhang the walls and turn up at the corners, a ridge with end ornaments,
## and gable ends filled in the wall colour. Colours come from the building styles the temple
## generator picked (TempleMap.building_styles: slate, terracotta, jade green, blue-grey or
## golden roofs; gold ridge ornaments on the grander ones), so each temple looks its own.
##
## Roofs fade so you can see inside, like the flat map's roofs: call set_alpha(room_id, a).
## Everything here is built from the map alone, so a new layout or a new room shape needs no
## changes here.


const EAVE_Y := 2.48            # just over the caps of the tall walls (TempleDiorama.WALL_H 2.3 + coping and ridge)
const OVERHANG := 0.45
const ACROSS := 8               # rows of quads from eave to ridge, per slope
const SLATE := Color(0.36, 0.38, 0.42)
const GOLD := Color(0.95, 0.74, 0.25)
const RIDGE := Color(0.22, 0.22, 0.24)

var map
var roofs := {}                 # room id -> {node: Node3D, mats: Array[StandardMaterial3D], alpha: float}
static var _tile_tex: ImageTexture


func build(temple_map) -> void:
	map = temple_map
	for id in map.rooms.keys():
		if id == "courtyard":
			continue
		var def: Dictionary = map.rooms[id]
		if def.has("shared_roof") or not def.has("rect"):
			continue
		var r: Rect2i = def["rect"]
		if r.size.x < 2 or r.size.y < 2:
			continue
		_build_roof(id, r, map.building_styles.get(id, {}))


## The roof a room is under: rooms that share a roof fade with the one that has it.
func roof_id(room_id: String) -> String:
	if map == null or not map.rooms.has(room_id):
		return ""
	return str(map.rooms[room_id].get("shared_roof", room_id))


func set_alpha(id: String, a: float) -> void:
	var e: Dictionary = roofs.get(id, {})
	if e.is_empty():
		return
	a = clampf(a, 0.0, 1.0)
	if is_equal_approx(float(e["alpha"]), a):
		return
	e["alpha"] = a
	e["node"].visible = a > 0.02
	for m in e["mats"]:
		var sm: StandardMaterial3D = m
		# Opaque when whole, so it casts shadows and sorts cleanly; see-through only while fading.
		sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if a >= 0.99 else BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := sm.albedo_color
		c.a = a
		sm.albedo_color = c


# ---------------------------------------------------------------- building one roof

func _build_roof(id: String, r: Rect2i, style: Dictionary) -> void:
	var roof_col: Color = SLATE
	if style.has("roof_tint"):
		roof_col = Color(0.55, 0.56, 0.60) * Color(style["roof_tint"])
		roof_col.a = 1.0
	var gold := bool(style.get("gold", false))
	var wall_col := _wall_colour(style)
	var def: Dictionary = map.rooms.get(id, {})
	var form := str(def.get("look", {}).get("roof", ""))
	if form == "":
		# rooms built without a look of their own (dorms, kitchen, stores) still vary
		form = ["gable", "hip", "hip_gable", "gable"][absi(hash(id + str(r))) % 4]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var main_along_x := r.size.x >= r.size.y
	_roof_piece(st, st2, r, form, main_along_x, wall_col, gold)
	# Wings on the side of the building get their own smaller roof, its ridge running out
	# from the main one, so the building reads as an L or a T.
	var wing_form := "hip" if form == "pavilion" or form == "double_eave" or form == "hip_gable" else form
	for a in def.get("annexes", []):
		var ar: Rect2i = a
		var beside := ar.position.x >= r.end.x - 1 or ar.end.x <= r.position.x + 1
		_roof_piece(st, st2, ar, wing_form, beside, wall_col, false)
	st.generate_normals()
	st2.generate_normals()
	var tiles_mat := _material(roof_col, true)
	var tiles := MeshInstance3D.new()
	tiles.mesh = st.commit()
	tiles.material_override = tiles_mat
	var trim_mat := _material(Color(1, 1, 1), false)
	trim_mat.vertex_color_use_as_albedo = true
	var trim := MeshInstance3D.new()
	trim.mesh = st2.commit()
	trim.material_override = trim_mat

	var node := Node3D.new()
	node.name = "Roof_" + id
	node.add_child(tiles)
	node.add_child(trim)
	add_child(node)
	roofs[id] = {"node": node, "mats": [tiles_mat, trim_mat], "alpha": 1.0}


## One roof over one rectangle. form: gable (open ends with a wall triangle), hip (all four
## sides slope), hip_gable (ends slope part way), pavilion (four sides to a point on a square
## plan), double_eave (a lower skirt of tiles and a raised hip roof above it).
func _roof_piece(st: SurfaceTool, st2: SurfaceTool, r: Rect2i, form: String, along_x: bool, wall_col: Color, gold: bool) -> void:
	var l0: float = (r.position.x if along_x else r.position.y) - OVERHANG
	var l1: float = (r.end.x if along_x else r.end.y) + OVERHANG
	var s_mid: float = (r.position.y + r.size.y * 0.5) if along_x else (r.position.x + r.size.x * 0.5)
	var half: float = (r.size.y if along_x else r.size.x) * 0.5 + OVERHANG
	var rise := clampf(half * 0.62, 0.7, 2.4)
	var lift := clampf(half * 0.12, 0.18, 0.45)    # how far the corners turn up
	var to3 := func(l: float, s: float, y: float) -> Vector3:
		return Vector3(l, y, s) if along_x else Vector3(s, y, l)
	var ends := 0.0
	match form:
		"hip", "pavilion":
			ends = 1.0
		"hip_gable":
			ends = 0.5
	if form == "double_eave":
		# a skirt of tiles at the usual height, a band of wall, then a smaller hip roof on top
		_slopes(st, to3, l0, l1, s_mid, half, rise, lift, 1.0, EAVE_Y, 0.32)
		var band_y := EAVE_Y + rise * pow(0.32, 1.7)
		var in_l := half * 0.32
		_box(st2, to3, l0 + in_l + 0.2, l1 - in_l - 0.2, s_mid - half * 0.68 + 0.2, s_mid + half * 0.68 - 0.2, band_y - 0.1, band_y + 0.75, wall_col)
		var h2 := half * 0.72
		var rise2 := clampf(h2 * 0.62, 0.7, 2.2)
		_slopes(st, to3, l0 + in_l, l1 - in_l, s_mid, h2, rise2, lift, 1.0, band_y + 0.7, 1.0)
		_ridge(st2, to3, l0 + in_l, l1 - in_l, s_mid, h2, band_y + 0.7 + rise2, 1.0, gold, rise2)
		return
	_slopes(st, to3, l0, l1, s_mid, half, rise, lift, ends, EAVE_Y, 1.0)
	_ridge(st2, to3, l0, l1, s_mid, half, EAVE_Y + rise, ends, gold, rise)
	if ends == 0.0:
		var wall_l0: float = (r.position.x if along_x else r.position.y) + 0.05
		var wall_l1: float = (r.end.x if along_x else r.end.y) - 0.05
		for le in [wall_l0, wall_l1]:
			_gable(st2, to3, le, s_mid, half - OVERHANG, rise, wall_col)


## The tiled slopes, eave (u 0) to u_max. "ends" pulls the ridge in from each end by that share of
## the half-width, turning the gable ends into sloped hips.
func _slopes(st: SurfaceTool, to3: Callable, l0: float, l1: float, s_mid: float, half: float, rise: float, lift: float, ends: float, y0: float, u_max: float) -> void:
	var mid := (l0 + l1) * 0.5
	var la := func(u: float) -> float: return minf(l0 + ends * half * u, mid)
	var lb := func(u: float) -> float: return maxf(l1 - ends * half * u, mid)
	var along := maxi(4, int((l1 - l0) * 1.5))
	var rows := maxi(2, int(ceil(ACROSS * u_max)))
	var acr := maxi(4, int(half * 3.0))
	for side in [-1.0, 1.0]:
		for i in rows:
			for j in along:
				var quad := []
				for corner in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					var u := float(i + corner[0]) / rows * u_max
					var v := float(j + corner[1]) / along
					var l: float = lerpf(la.call(u), lb.call(u), v)
					var s: float = s_mid + side * half * (1.0 - u)
					var y := y0 + rise * pow(u, 1.7) + lift * pow(absf(v * 2.0 - 1.0), 6.0) * pow(1.0 - u, 2.0)
					quad.append({"p": to3.call(l, s, y), "uv": Vector2((l - l0) * 2.0, (1.0 - u) * half * 2.0)})
				for k in [0, 1, 2, 0, 2, 3]:
					st.set_uv(quad[k]["uv"])
					st.add_vertex(quad[k]["p"])
		if ends <= 0.0:
			continue
		# the hipped end on this side (side -1: the l0 end, +1: the l1 end)
		for i in rows:
			for j in acr:
				var quad := []
				for corner in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					var u := float(i + corner[0]) / rows * u_max
					var v := float(j + corner[1]) / acr
					var l: float = la.call(u) if side < 0 else lb.call(u)
					var s: float = s_mid + lerpf(-half, half, v) * (1.0 - u)
					var y := y0 + rise * pow(u, 1.7) + lift * pow(absf(v * 2.0 - 1.0), 6.0) * pow(1.0 - u, 2.0)
					quad.append({"p": to3.call(l, s, y), "uv": Vector2((s - s_mid + half) * 2.0, (1.0 - u) * half * 2.0)})
				for k in [0, 1, 2, 0, 2, 3]:
					st.set_uv(quad[k]["uv"])
					st.add_vertex(quad[k]["p"])


## The ridge beam with its end ornaments, or a finial where a pavilion roof meets in a point.
func _ridge(st2: SurfaceTool, to3: Callable, l0: float, l1: float, s_mid: float, half: float, top: float, ends: float, gold: bool, rise: float) -> void:
	var ridge_col := GOLD if gold and rise > 1.2 else RIDGE
	var mid := (l0 + l1) * 0.5
	var ra := minf(l0 + ends * half + 0.1, mid)
	var rb := maxf(l1 - ends * half - 0.1, mid)
	if rb - ra < 0.4:
		_box(st2, to3, mid - 0.14, mid + 0.14, s_mid - 0.14, s_mid + 0.14, top - 0.1, top + 0.35, ridge_col)
		_box(st2, to3, mid - 0.07, mid + 0.07, s_mid - 0.07, s_mid + 0.07, top + 0.35, top + 0.65, ridge_col)
		return
	_box(st2, to3, ra + 0.15, rb - 0.15, s_mid - 0.12, s_mid + 0.12, top - 0.05, top + 0.16, RIDGE)
	for le in [ra, rb - 0.3]:
		_box(st2, to3, le, le + 0.3, s_mid - 0.1, s_mid + 0.1, top + 0.1, top + 0.45, ridge_col)


static func _wall_colour(style: Dictionary) -> Color:
	var tint: Color = style.get("tint", Color.WHITE)
	if str(style.get("wall", "")) == "wall_red":
		return Color(0.62, 0.16, 0.12) * tint
	return Color(0.86, 0.83, 0.76) * tint


## A triangle of wall under the roof's end, following the roof's curve.
func _gable(st: SurfaceTool, to3: Callable, l: float, s_mid: float, half: float, rise: float, col: Color) -> void:
	var steps := ACROSS
	for side in [-1.0, 1.0]:
		for i in steps:
			var u0 := float(i) / steps
			var u1 := float(i + 1) / steps
			var a: Vector3 = to3.call(l, s_mid + side * half * (1.0 - u0), EAVE_Y + rise * pow(u0, 1.7))
			var b: Vector3 = to3.call(l, s_mid + side * half * (1.0 - u1), EAVE_Y + rise * pow(u1, 1.7))
			var c: Vector3 = to3.call(l, s_mid, EAVE_Y)
			for p in [a, b, c]:
				st.set_color(col)
				st.add_vertex(p)


static func _box(st: SurfaceTool, to3: Callable, la: float, lb: float, sa: float, sb: float, ya: float, yb: float, col: Color) -> void:
	var c := [
		to3.call(la, sa, ya), to3.call(lb, sa, ya), to3.call(lb, sb, ya), to3.call(la, sb, ya),
		to3.call(la, sa, yb), to3.call(lb, sa, yb), to3.call(lb, sb, yb), to3.call(la, sb, yb),
	]
	for f in [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(c[f[k]])


func _material(col: Color, textured: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.75
	m.cull_mode = BaseMaterial3D.CULL_DISABLED      # both windings, both sides
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if textured:
		m.albedo_texture = _tiles()
	return m


## A small grey pixel texture of roof tiles: rounded channels running down the slope and a
## shadow line at each course. Tinted by the material colour.
static func _tiles() -> ImageTexture:
	if _tile_tex != null:
		return _tile_tex
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var ch := x % 8
			var v := 0.70 + 0.28 * sin(float(ch) / 8.0 * PI)     # the round of a channel tile
			if ch == 0:
				v = 0.38                                         # the gap between channels
			if y % 8 == 7:
				v *= 0.72                                        # course line
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	_tile_tex = ImageTexture.create_from_image(img)
	return _tile_tex
