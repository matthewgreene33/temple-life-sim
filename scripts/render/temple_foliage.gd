extends Node3D
## Plants for the HD-2D diorama (diorama_view.gd): grass tufts, bushes, wildflowers, bamboo
## groves and pines on the hillside around the temple, a few weeds between the courtyard stones,
## tufts on the mountain rocks, and leafy crowns on the temple's trees.
##
## Each plant is a pair of crossed pixel-art cards, so it reads as a sprite from any angle, the
## way the monks do. Every kind is one mesh, so a hillside of plants costs a handful of draw
## calls. Where things grow is worked out from the map alone (what each tile is, and whether
## it's a path, a step or has something on it), and the mix leans on the temple's ground theme,
## so a differently generated temple gets differently planted with no changes here.

const TempleMap = preload("res://scripts/temple_map.gd")

# Kinds of plant: texture painter, card width, card height range, casts a shadow.
const KINDS := {
	"tuft":   {"w": 0.55, "h": [0.30, 0.45], "shadow": false},
	"flower": {"w": 0.50, "h": [0.30, 0.42], "shadow": false},
	"bush":   {"w": 1.00, "h": [0.55, 0.80], "shadow": true},
	"bamboo": {"w": 0.90, "h": [2.40, 3.40], "shadow": true},
	"pine":   {"w": 1.60, "h": [2.60, 3.80], "shadow": true},
	"crown":  {"w": 2.00, "h": [1.50, 1.90], "shadow": true},
}

var map
var _tools := {}       # kind -> SurfaceTool
var _rng := RandomNumberGenerator.new()


func build(temple_map) -> void:
	map = temple_map
	_rng.seed = 7041 + int(map.temple_w) * 131 + int(map.temple_h) * 17 + map.rooms.size() * 997
	var theme := str(map.theme)
	var blocked := {}
	for t in map.objects.keys():
		blocked[t] = true
	for t in map.paths.keys():
		blocked[t] = true
	for t in map.steps:
		blocked[t] = true
	for g in map.gates:
		for t in g.get("tiles", []):
			blocked[t] = true

	for y in TempleMap.H:
		for x in TempleMap.W:
			var t := Vector2i(x, y)
			var k: int = map.kind[map.idx(t)]
			var rid: String = map.room_ids[map.idx(t)]
			if blocked.has(t):
				continue
			if k == TempleMap.ROCK:
				# The mountainside around the temple: planted on top of TempleDiorama's uneven
				# rock steps (same heights as there).
				_plant_hillside(t, 0.35 + float((x * 7 + y * 13) % 5) * 0.12)
				continue
			if k != TempleMap.GROUND:
				continue
			if rid == "outside":
				_plant_hillside(t, 0.0)
			elif rid == "courtyard":
				_plant_courtyard(t, theme)

	# Leafy crowns on the temple's own trees, over TempleDiorama's trunks.
	for t in map.objects.keys():
		if str(map.objects[t]) == "tree":
			var c := Vector3(t.x + 0.5, 0.0, t.y + 0.5)
			_plant("crown", c, 1.0, 0.0, 1.15)
			_plant("crown", c + Vector3(0.15, 0, -0.1), 1.55, 0.4, 0.95)
			_plant("crown", c + Vector3(-0.1, 0, 0.1), 2.1, 0.8, 0.7)

	finish()


## Plants one card pair outside the map's own planting (temple_surroundings.gd uses this for
## the slopes beyond the map). Call finish() once after the last one.
func plant(kind: String, at: Vector3, lift := 0.0, size_mul := 1.0) -> void:
	_plant(kind, at, lift, -1.0, size_mul)


## Turns everything planted so far into one mesh per kind of plant.
func finish() -> void:
	for kind in _tools.keys():
		var st: SurfaceTool = _tools[kind]
		var mi := MeshInstance3D.new()
		mi.name = "Foliage_" + kind
		mi.mesh = st.commit()
		mi.material_override = _material(kind)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if KINDS[kind]["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_tools.clear()


# ---------------------------------------------------------------- where things grow

func _plant_hillside(t: Vector2i, lift: float) -> void:
	# Groves: bamboo and pines gather where a coarse hash says so, rather than scattering evenly.
	var grove := absi(hash(Vector2i(t.x / 4, t.y / 4)) + 31) % 10
	var r := _rng.randf()
	if grove < 2 and r < 0.45:
		_plant("bamboo", _spot(t), lift)
		return
	if grove >= 8 and r < 0.18:
		_plant("pine", _spot(t), lift)
		return
	if r < 0.14:
		_plant("bush", _spot(t), lift)
	for i in 2 + _rng.randi() % 2:
		_plant("tuft", _spot(t), lift)
	if _rng.randf() < 0.12:
		_plant("flower", _spot(t), lift)


func _plant_courtyard(t: Vector2i, theme: String) -> void:
	var tufts := 0.55 if theme == "grass" else 0.10
	if _rng.randf() < tufts:
		_plant("tuft", _spot(t))
	if _rng.randf() < (0.10 if theme == "grass" else 0.03):
		_plant("flower", _spot(t))


func _spot(t: Vector2i) -> Vector3:
	return Vector3(t.x + _rng.randf_range(0.15, 0.85), 0.0, t.y + _rng.randf_range(0.15, 0.85))


# ---------------------------------------------------------------- building the cards

## Two crossed cards standing at `at` (feet on the ground), raised by `lift`.
func _plant(kind: String, at: Vector3, lift := 0.0, angle := -1.0, size_mul := 1.0) -> void:
	var spec: Dictionary = KINDS[kind]
	var hr: Array = spec["h"]
	var h: float = _rng.randf_range(hr[0], hr[1]) * size_mul
	var w: float = float(spec["w"]) * size_mul * _rng.randf_range(0.85, 1.15)
	var a := angle if angle >= 0.0 else _rng.randf() * PI
	# A little colour variation per plant, so a hillside isn't one flat green.
	var shade := _rng.randf_range(0.82, 1.08)
	var col := Color(shade, shade * _rng.randf_range(0.95, 1.05), shade * 0.95, 1.0)
	var flip := _rng.randf() < 0.5
	if not _tools.has(kind):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[kind] = st
	var st2: SurfaceTool = _tools[kind]
	var base := at + Vector3(0, lift, 0)
	for k in 2:
		var ang := a + float(k) * PI * 0.5
		var dir := Vector3(cos(ang), 0.0, sin(ang)) * (w * 0.5)
		var u0 := 1.0 if flip else 0.0
		var u1 := 1.0 - u0
		var quad := [
			[base - dir, Vector2(u0, 1)],
			[base + dir, Vector2(u1, 1)],
			[base + dir + Vector3(0, h, 0), Vector2(u1, 0)],
			[base - dir + Vector3(0, h, 0), Vector2(u0, 0)],
		]
		for i in [0, 1, 2, 0, 2, 3]:
			st2.set_color(col)
			st2.set_normal(Vector3.UP)        # lit like the ground under it: soft, no dark backs
			st2.set_uv(quad[i][1])
			st2.add_vertex(quad[i][0])


func _material(kind: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _texture(kind)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# Plants right in front of a low free camera dissolve instead of filling the view.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 5.0
	m.roughness = 0.9
	return m


# ---------------------------------------------------------------- pixel art, painted in code

const G_DARK := Color(0.16, 0.30, 0.15)
const G_MID := Color(0.27, 0.46, 0.22)
const G_LIGHT := Color(0.42, 0.62, 0.30)

static var _textures := {}


static func _texture(kind: String) -> ImageTexture:
	if _textures.has(kind):
		return _textures[kind]
	var img: Image
	match kind:
		"tuft": img = _paint_tuft(false)
		"flower": img = _paint_tuft(true)
		"bush": img = _paint_blob(24, 16, 0)
		"crown": img = _paint_blob(32, 24, 1)
		"bamboo": img = _paint_bamboo()
		_: img = _paint_pine()
	var tex := ImageTexture.create_from_image(img)
	_textures[kind] = tex
	return tex


static func _blank(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


## Blades of grass leaning out from the middle; with flowers, a bright dot on some tips.
static func _paint_tuft(flowers: bool) -> Image:
	var img := _blank(16, 12)
	var r := RandomNumberGenerator.new()
	r.seed = 11 if flowers else 5
	var petals := [Color(0.95, 0.62, 0.72), Color(0.98, 0.90, 0.55), Color(0.96, 0.96, 0.92)]
	for b in 7:
		var x0 := 3 + r.randi() % 10
		var lean := float(x0 - 8) / 8.0
		var tall := 5 + r.randi() % 7
		var col: Color = [G_DARK, G_MID, G_LIGHT][r.randi() % 3]
		for y in tall:
			_put(img, x0 + int(round(lean * y * 0.5)), 11 - y, col)
		if flowers and b % 2 == 0:
			var tip := Vector2i(x0 + int(round(lean * tall * 0.5)), 11 - tall)
			var pc: Color = petals[r.randi() % petals.size()]
			for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				_put(img, tip.x + o.x, tip.y + o.y, pc)
	return img


## A rounded mass of leaves, lit from the top left, for bushes and tree crowns.
static func _paint_blob(w: int, h: int, seed_add: int) -> Image:
	var img := _blank(w, h)
	var r := RandomNumberGenerator.new()
	r.seed = 23 + seed_add
	var c := Vector2(w * 0.5, h * 0.55)
	for y in h:
		for x in w:
			var d := Vector2((x - c.x) / (w * 0.5), (y - c.y) / (h * 0.5))
			var edge := 1.0 + 0.18 * sin(atan2(d.y, d.x) * 5.0 + seed_add)
			if d.length() > edge or (d.length() > edge * 0.85 and r.randf() < 0.45):
				continue
			var light := -d.x * 0.4 - d.y * 0.6 + r.randf_range(-0.35, 0.35)
			var col := G_LIGHT if light > 0.35 else (G_MID if light > -0.25 else G_DARK)
			_put(img, x, y, col)
	# A few darker holes between leaf clumps.
	for i in w / 2:
		_put(img, r.randi() % w, r.randi() % h, Color(G_DARK.r * 0.8, G_DARK.g * 0.8, G_DARK.b * 0.8))
	return img


## Three green stalks with knuckles and a spray of leaves.
static func _paint_bamboo() -> Image:
	var img := _blank(16, 48)
	var stalk := Color(0.46, 0.62, 0.30)
	var knot := Color(0.30, 0.42, 0.20)
	var r := RandomNumberGenerator.new()
	r.seed = 31
	for sx in [3, 8, 12]:
		var top := 2 + r.randi() % 10
		for y in range(top, 48):
			var c := knot if (y + sx) % 9 == 0 else stalk
			_put(img, sx, y, c)
			_put(img, sx + 1, y, c.darkened(0.15))
		for i in 4:
			var ly := top + r.randi() % 26
			var dir := -1 if r.randf() < 0.5 else 1
			for j in 4:
				_put(img, sx + dir * (j + 1), ly - j / 2, G_MID if j < 2 else G_LIGHT)
	return img


## A stacked conifer: four tiers of dark needles over a short trunk.
static func _paint_pine() -> Image:
	var img := _blank(24, 40)
	var trunk := Color(0.33, 0.23, 0.15)
	for y in range(34, 40):
		_put(img, 11, y, trunk)
		_put(img, 12, y, trunk.darkened(0.2))
	var r := RandomNumberGenerator.new()
	r.seed = 43
	for tier in 4:
		var top := 2 + tier * 8
		var bottom := top + 12
		for y in range(top, mini(bottom, 36)):
			var half := int(float(y - top) / 12.0 * (4.0 + tier * 2.2)) + 1
			for x in range(12 - half, 12 + half):
				var lit := x < 12 and r.randf() < 0.6
				_put(img, x, y, Color(0.22, 0.38, 0.22) if lit else Color(0.12, 0.24, 0.15))
	return img
