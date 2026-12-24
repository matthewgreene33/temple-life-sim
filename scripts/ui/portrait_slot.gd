extends Control
## The portrait slot in the inspect panel (systems-map.md §24c, disciple-sprites.md §8).
##
## Shows the disciple's generated close-up and wound indicators. Unknown people
## stay silhouetted, and a simple bust stands in when the sprite art is unavailable.

var subject = null
var silhouette := false


func _ready() -> void:
	custom_minimum_size = Vector2(96, 96)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func set_subject(d, hide_face := false) -> void:
	subject = d
	silhouette = hide_face
	if d != null and d.has_method("ensure_art"):   # a talk can open before their first frame, as when a save is loaded
		d.ensure_art()
	queue_redraw()


static func emotion_of(d) -> String:
	if d.is_down():
		return "hurt"
	if d.asleep:
		return "asleep"
	if d.mood > 0.4:
		return "happy"
	if d.mood < -0.4:
		return "sad"
	if d.activity == "fight":
		return "angry"
	return "calm"


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.16, 0.12, 0.09))
	draw_rect(r, Color(0.55, 0.38, 0.2), false, 2.0)
	if subject == null or not is_instance_valid(subject):
		return
	var c := size * 0.5
	if not silhouette:
		var tex = subject.get_portrait(emotion_of(subject)) if subject.has_method("get_portrait") else subject.get("portrait_texture")
		if tex is Texture2D:
			draw_texture_rect(tex, r.grow(-3), false)
			_draw_wounds(c)
			return
	var robe: Color = subject.robe
	var skin: Color = subject.skin
	if silhouette:
		robe = Color(0.08, 0.07, 0.07)
		skin = Color(0.1, 0.09, 0.09)
	# Shoulders and robe collar.
	draw_circle(c + Vector2(0, size.y * 0.55), size.x * 0.42, robe)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-10, 18), c + Vector2(10, 18), c + Vector2(0, 32)]), robe.darkened(0.3))
	# Head.
	draw_circle(c + Vector2(0, -4), size.x * 0.22, skin)
	if subject.role == "prior" or subject.role == "elder":
		draw_circle(c + Vector2(0, -28), 6, Color(0.35, 0.2, 0.1))
	else:
		draw_arc(c + Vector2(0, -4), size.x * 0.22, PI * 1.05, PI * 1.95, 12, Color(0.12, 0.09, 0.07), 6.0)
	if silhouette:
		draw_string(ThemeDB.fallback_font, Vector2(0, size.y - 8), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(1, 1, 1, 0.6))
		return
	_draw_face(c + Vector2(0, -4), emotion_of(subject))
	_draw_wounds(c)


func _draw_wounds(c: Vector2) -> void:
	# Visible state (disciple-sprites.md §8): bruises, cuts as bandages, frost, soot.
	var w: Dictionary = subject.wounds
	if float(w.get("bruise", 0.0)) > 0.05:
		draw_circle(c + Vector2(9, -2), 4, Color(0.45, 0.25, 0.5, 0.7))
	if float(w.get("cut", 0.0)) > 0.05:
		draw_line(c + Vector2(-14, -14), c + Vector2(4, -18), Color(0.95, 0.93, 0.88), 4.0)
	if float(w.get("chill", 0.0)) > 0.05:
		draw_arc(c + Vector2(0, -4), size.x * 0.24, 0, TAU, 20, Color(0.6, 0.85, 1, 0.8), 2.0)
	if float(w.get("burn", 0.0)) > 0.05:
		draw_circle(c + Vector2(-8, 4), 3, Color(0.15, 0.12, 0.1, 0.8))


func _draw_face(h: Vector2, emotion: String) -> void:
	var ink := Color(0.12, 0.08, 0.06)
	match emotion:
		"asleep":
			draw_line(h + Vector2(-8, -2), h + Vector2(-3, -2), ink, 1.5)
			draw_line(h + Vector2(3, -2), h + Vector2(8, -2), ink, 1.5)
			draw_string(ThemeDB.fallback_font, h + Vector2(14, -14), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 1))
		"hurt":
			draw_string(ThemeDB.fallback_font, h + Vector2(-12, 2), "x  x", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
		_:
			draw_circle(h + Vector2(-5, -2), 1.8, ink)
			draw_circle(h + Vector2(5, -2), 1.8, ink)
			if emotion == "angry":
				draw_line(h + Vector2(-8, -7), h + Vector2(-2, -5), ink, 1.5)
				draw_line(h + Vector2(8, -7), h + Vector2(2, -5), ink, 1.5)
	match emotion:
		"happy":
			draw_arc(h + Vector2(0, 4), 5, 0.2, PI - 0.2, 8, ink, 1.5)
		"sad", "hurt":
			draw_arc(h + Vector2(0, 10), 5, PI + 0.3, TAU - 0.3, 8, ink, 1.5)
		"angry":
			draw_line(h + Vector2(-5, 8), h + Vector2(5, 8), ink, 2.0)
		"calm":
			draw_line(h + Vector2(-3, 7), h + Vector2(3, 7), ink, 1.5)
