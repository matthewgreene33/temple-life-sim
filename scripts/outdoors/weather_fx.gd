extends Node2D
## Falling rain and snow, drifting fog and lightning flashes over the temple, plus a small
## weather readout under the clock. Placeholder art drawn in code.

const TempleMap = preload("res://scripts/temple_map.gd")

var outdoors
var _t := 0.0
var _label: Label
var _flash_rect: ColorRect


func _ready() -> void:
	z_index = 50
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_label = Label.new()
	# Sits to the right of the clock bar, left of the feed panel.
	_label.offset_left = 740.0
	_label.offset_right = 1150.0
	_label.offset_top = 22.0
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1, 1, 1, 0)
	layer.add_child(_flash_rect)


func _process(delta: float) -> void:
	_t += delta
	var w = outdoors.weather
	if w.flash > 0.0:
		w.flash = maxf(0.0, w.flash - delta)
	_flash_rect.color = Color(1, 1, 0.95, minf(0.55, w.flash))
	_label.text = w.summary() + ("  ·  QUARANTINE" if outdoors.medicine.quarantine else "")
	if not FlatView.hidden:
		queue_redraw()


func _draw() -> void:
	var w = outdoors.weather
	var size := Vector2(TempleMap.W * TempleMap.TILE, TempleMap.H * TempleMap.TILE)
	var speed: float = outdoors.sim.speed()
	var wind_x: float = float(w.wind_dir().x) * w.wind() * 14.0
	if w.is_raining():
		var n: int = int(120 + 260 * w.precip())
		var len: float = 14.0 + 10.0 * w.precip()
		for i in n:
			var fx: float = fposmod(float(i) * 97.31 + _t * (60.0 + speed * 4.0) * (0.2 + float(i % 5) * 0.05) * wind_x * 0.1, size.x)
			var fy: float = fposmod(float(i) * 57.17 + _t * 520.0 * (0.8 + float(i % 7) * 0.05), size.y)
			draw_line(Vector2(fx, fy), Vector2(fx + wind_x * 0.4, fy + len), Color(0.70, 0.78, 0.95, 0.45), 1.2)
	elif w.is_snowing():
		var n: int = int(100 + 220 * w.precip())
		for i in n:
			var fy: float = fposmod(float(i) * 61.7 + _t * (40.0 + float(i % 9) * 6.0), size.y)
			var fx: float = fposmod(float(i) * 113.9 + sin(_t * 1.3 + float(i)) * 12.0 + _t * wind_x * 3.0, size.x)
			draw_circle(Vector2(fx, fy), 1.5 + float(i % 3), Color(1, 1, 1, 0.8))
	if w.fog_now > 0.05:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.87, 0.9, w.fog_now * 0.45))
		for i in 6:
			var cx: float = fposmod(float(i) * 260.0 + _t * 12.0, size.x + 400.0) - 200.0
			draw_circle(Vector2(cx, 120.0 + float(i) * 150.0), 180.0, Color(0.9, 0.92, 0.95, w.fog_now * 0.18))
	if w.kind == "heat":
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.75, 0.35, 0.08))
