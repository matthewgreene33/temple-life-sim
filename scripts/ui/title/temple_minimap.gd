extends Control
## A small top-down picture of a generated temple, for the New Game screen. It generates the
## temple exactly as main.gd will for the same Season seed and size, so what you see is what
## you get.

const WorldGen = preload("res://scripts/worldgen/world_gen.gd")
const TempleLayout = preload("res://scripts/worldgen/temple_layout.gd")

var temple: Dictionary = {}
var _tex: ImageTexture
var _key := ""


## Generates the temple for this seed and size (about half a second). Returns it.
func show_temple(season_seed: int, size_scale: float, world_seed := 1) -> Dictionary:
	var key := "%d:%.2f:%d" % [season_seed, size_scale, world_seed]
	if key == _key:
		return temple
	_key = key
	var rng := RandomNumberGenerator.new()
	rng.seed = season_seed
	temple = WorldGen.generate_temple(WorldGen.get_world(world_seed), rng, -1, size_scale, true)
	_tex = null
	if not temple.is_empty() and not temple["layout"].is_empty():
		_tex = ImageTexture.create_from_image(render(temple["layout"]))
	queue_redraw()
	return temple


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.1, 0.08))
	if _tex == null:
		draw_string(ThemeDB.fallback_font, Vector2(12, size.y / 2), "(no temple)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		return
	var ts := Vector2(_tex.get_size())
	var k := minf(size.x / ts.x, size.y / ts.y)
	var r := Rect2((size - ts * k) / 2.0, ts * k)
	draw_texture_rect(_tex, r, false)


## One pixel per tile, scaled up when drawn.
static func render(L: Dictionary) -> Image:
	var w: int = L["w"]
	var h: int = L["h"]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var pal: Dictionary = L["palette"]
	for y in h:
		for x in w:
			var i := y * TempleLayout.GRID_W + x
			var k: int = L["kind"][i]
			var rid: String = L["room_ids"][i]
			var c: Color = pal["ground"]
			match k:
				TempleLayout.WALL:
					c = pal["wall"]
				TempleLayout.WATER:
					c = Color(0.22, 0.40, 0.50)
				TempleLayout.FLOOR:
					c = L["rooms"][rid]["floor"] if L["rooms"].has(rid) else Color(0.4, 0.3, 0.2)
				TempleLayout.SOLID:
					c = Color(0.25, 0.2, 0.15)
				TempleLayout.ROCK:
					c = pal["rock"].darkened(0.25)
			if k == TempleLayout.GROUND and L["paths"].has(Vector2i(x, y)):
				c = c.darkened(0.16)
			img.set_pixel(x, y, c)
	for t in L["objects"].keys():
		if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h:
			continue
		match str(L["objects"][t]):
			"statue":
				img.set_pixel(t.x, t.y, Color(0.95, 0.80, 0.30))
			"tree":
				img.set_pixel(t.x, t.y, Color(0.24, 0.45, 0.22))
			"bed":
				img.set_pixel(t.x, t.y, Color(0.85, 0.82, 0.70))
	return img
