extends Control
## The title screen's painting: an ink-wash mountain with the temple on its shoulder, drawn with
## the Chronicle's brushes (chronicle/ink_painter.gd). 

const Ink = preload("res://scripts/chronicle/ink_painter.gd")

var painting_seed := 4242
var ground_y := 0.0      # where the procession walks, in local pixels


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var rng := RandomNumberGenerator.new()
	rng.seed = painting_seed
	draw_rect(r, Ink.PAPER)
	Ink.wash_rect(self, Rect2(0, 0, size.x, size.y * 0.6), 0.10, 0.0)
	# A red sun low over the far range.
	draw_circle(Vector2(size.x * 0.78, size.y * 0.22), size.y * 0.075, Color(Ink.RED.r, Ink.RED.g, Ink.RED.b, 0.78))
	Ink.mountains(self, Rect2(0, size.y * 0.05, size.x, size.y * 0.8), rng, 3, 0.8)
	# The temple's mountain: a near peak on the right with the hall on its shoulder.
	var peak := Vector2(size.x * 0.66, size.y * 0.36)
	var foot_l := Vector2(size.x * 0.38, size.y * 0.86)
	var foot_r := Vector2(size.x * 1.02, size.y * 0.86)
	draw_colored_polygon(PackedVector2Array([foot_l, peak + Vector2(-40, 12), peak, peak + Vector2(60, 30), foot_r]), Ink.ink(0.16))
	Ink.brush(self, Ink.curve([foot_l, peak + Vector2(-60, 40), peak + Vector2(-40, 12), peak], 6), 4.0, 1.5, Ink.ink(0.6), rng)
	Ink.brush(self, Ink.curve([peak, peak + Vector2(60, 30), peak + Vector2(130, 120), foot_r], 6), 4.0, 1.5, Ink.ink(0.55), rng)
	var w := size.x * 0.13
	Ink.temple_hall(self, peak + Vector2(-size.x * 0.02, size.y * 0.13), w, rng, 0.85)
	Ink.temple_hall(self, peak + Vector2(size.x * 0.09, size.y * 0.21), w * 0.6, rng, 0.6)
	Ink.gate(self, peak + Vector2(-size.x * 0.12, size.y * 0.3), w * 0.35, rng)
	for i in 5:
		Ink.pine(self, Vector2(size.x * (0.42 + i * 0.11) + rng.randf_range(-20, 20), size.y * 0.86), size.y * rng.randf_range(0.12, 0.2), rng, 0.75)
	Ink.clouds(self, Rect2(0, 0, size.x, size.y * 0.5), rng, 3)
	# The path at the bottom, where the disciples walk.
	ground_y = size.y * 0.9
	Ink.ground(self, Rect2(0, size.y * 0.86, size.x, size.y * 0.14), ground_y, rng)
	# A paper haze on the left so the menu reads clearly over the hills.
	var clear := Color(Ink.PAPER, 0.0)
	var haze := Color(Ink.PAPER, 0.82)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(size.x * 0.48, 0), Vector2(size.x * 0.48, size.y * 0.86), Vector2(0, size.y * 0.86)]),
		PackedColorArray([haze, clear, clear, haze]))
	Ink.seal(self, Vector2(size.x * 0.06, size.y * 0.8), 56, "", painting_seed)
