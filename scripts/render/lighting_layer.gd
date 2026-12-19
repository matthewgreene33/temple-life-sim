extends Node2D
## Day/night lighting for the 2D game, using the HD-2D keyframes from day_night_cycle.gd:
## the whole scene is tinted by the time of day (blue-violet nights, warm dawn and dusk) and
## lit lamps, braziers, stoves, the incense burner and fires cast soft additive glows after dark.

const DayNight = preload("res://scripts/render/day_night_cycle.gd")
const Tiles = preload("res://scripts/render/vectoraith_tiles.gd")
const NIGHT_TINT := Color(0.40, 0.46, 0.72)

var sim
var _cycle
var _mod: CanvasModulate
var _glow: GradientTexture2D
var _t := 0.0
var darkness := 0.0


func _ready() -> void:
	z_index = 40
	_cycle = DayNight.new()
	add_child(_cycle)   # it is a Node: parent it so it is freed with the layer (no leak at exit)
	_mod = CanvasModulate.new()
	add_child(_mod)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	_glow = GradientTexture2D.new()
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat


func _exit_tree() -> void:
	# Drop our resources so a headless run that quits with the scene up doesn't report
	# "resources still in use at exit".
	_glow = null
	material = null


func _process(delta: float) -> void:
	if sim == null or FlatView.hidden:
		return
	_t += delta
	_cycle.minutes = fposmod(sim.total_minutes, 1440.0)
	darkness = _cycle.darkness()
	var k: Dictionary = _cycle.sample()
	var warm: Color = Color.WHITE.lerp(k["sun"], 0.35)
	_mod.color = Color.WHITE.lerp(NIGHT_TINT, darkness * 0.95) * warm
	queue_redraw()


func _spot(pos: Vector2, radius: float, col: Color, strength: float) -> void:
	var flick := 0.88 + 0.12 * sin(_t * 9.0 + pos.x * 0.07 + pos.y * 0.05)
	draw_texture_rect(_glow, Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, Color(col.r, col.g, col.b, strength * flick * clampf(darkness * 1.6, 0.0, 1.0)))


func _draw() -> void:
	if sim == null or sim.map == null or darkness < 0.05:
		return
	var T: int = sim.map.TILE
	var warm := Color(1.0, 0.72, 0.38)
	if sim.kitchen != null:
		for l in sim.kitchen.lamps:
			if sim.kitchen.lamp_lit(l):
				_spot(Vector2(l["tile"] * T) + Vector2(16, 16), 70.0, warm, 0.75)
	_spot(sim.map.tile_center(sim.map.BURNER), 56.0, warm, 0.6)
	for t in sim.map.objects.keys():
		var prop: String = sim.map.objects[t]
		if prop == "lantern":
			_spot(sim.map.tile_center(t) + Vector2(0, -16), 64.0, warm, 0.7)
		elif prop == "prop:lantern_post":
			var foot := Vector2(t * T) + Vector2(T * 0.5, T)
			_spot(foot + Vector2(0, -55.0 / sim.map.OBLIQUE_Y), 54.0, warm, 0.55)
		elif prop == "prop:lantern_string" and sim.map.has_lantern_span(t):
			var foot := Vector2(t * T) + Vector2(T * 0.5, T)
			for offset in Tiles.LANTERN_LIGHTS:
				_spot(foot + offset * Vector2(1, 1 / sim.map.OBLIQUE_Y) * (T / 32.0), 44.0, warm, 0.52)
	var env = sim.get("env")
	if env != null:
		for s in env.sources:
			if s["lit"]:
				_spot(sim.map.tile_center(s["tile"]), 60.0, Color(1.0, 0.6, 0.3), 0.7)
		for ft in env.burning_tiles():
			_spot(sim.map.tile_center(ft), 80.0, Color(1.0, 0.5, 0.2), 0.9)
