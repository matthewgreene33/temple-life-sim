extends "res://scripts/outsider.gd"
## A guest at the temple: a rival sect's envoy or disciple, a pilgrim, a petitioner, or trouble
## that followed one up the mountain. Walks and fights like any Outsider; drawn by what they are.

var role := "pilgrim"           # envoy, sect, pilgrim, petitioner, thug
var hat := Color(0.75, 0.62, 0.35)
var sash := Color(0.8, 0.2, 0.2)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if down:
		draw_rect(Rect2(Vector2(-14, -2), Vector2(26, 10)), robe)
		draw_circle(Vector2(-16, 3), 6, Color(0.85, 0.7, 0.55))
		draw_string(font, Vector2(-34, 26), display_name, HORIZONTAL_ALIGNMENT_CENTER, 68, 10, Color(1, 0.8, 0.6, 0.8))
		return
	draw_circle(Vector2(0, 4), 10, robe)
	draw_line(Vector2(-9, 3), Vector2(9, 3), sash, 2.0)
	draw_circle(Vector2(0, -8), 6.5, Color(0.85, 0.7, 0.55))
	match role:
		"pilgrim", "petitioner":
			# A wide straw hat and a bundle on a stick.
			draw_colored_polygon(PackedVector2Array([Vector2(-11, -10), Vector2(11, -10), Vector2(0, -19)]), hat)
			draw_line(Vector2(8, 10), Vector2(14, -12), Color(0.45, 0.32, 0.18), 1.5)
			draw_circle(Vector2(14, -12), 3.5, Color(0.7, 0.6, 0.45))
		"envoy":
			# A tall scholar's cap and a folding fan.
			draw_rect(Rect2(Vector2(-4, -22), Vector2(8, 9)), hat)
			draw_colored_polygon(PackedVector2Array([Vector2(9, 0), Vector2(17, -8), Vector2(19, -2)]), Color(0.95, 0.92, 0.8))
		"sect":
			draw_line(Vector2(-7, -14), Vector2(7, -14), sash, 2.0)
		"thug":
			draw_line(Vector2(10, 8), Vector2(12, -14), Color(0.35, 0.25, 0.15), 3.0)
	if hit_flash > 0.0:
		draw_arc(Vector2.ZERO, 14, 0, TAU, 20, Color(1, 0.2, 0.2, 0.9), 3.0)
	if health() < 0.8:
		draw_rect(Rect2(Vector2(-12, -30), Vector2(24, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(Vector2(-12, -30), Vector2(24 * health(), 3)), Color(0.9, 0.25, 0.2))
	draw_string(font, Vector2(-45, 26), display_name, HORIZONTAL_ALIGNMENT_CENTER, 90, 10, Color(1, 0.92, 0.7, 0.95))
	if bark_left > 0.0 and bark_text != "":
		var w := font.get_string_size(bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10
		var r := Rect2(Vector2(-w * 0.5, -48), Vector2(w, 18))
		draw_rect(r, Color(0.12, 0.1, 0.05, 0.92))
		draw_string(font, r.position + Vector2(5, 13), bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.95, 0.8))
