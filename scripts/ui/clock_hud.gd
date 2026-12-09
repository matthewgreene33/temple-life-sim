extends HBoxContainer
## The temple clock (systems-map.md §25a): a dial of the twelve double-hours with the modern
## time beside it, today's current event, and what comes next.

const ANIMALS := ["Rat", "Ox", "Tiger", "Rabbit", "Dragon", "Snake", "Horse", "Goat", "Monkey", "Rooster", "Dog", "Pig"]
const R := 34.0

var sim
var dial: Control
var big: Label
var small: Label
var now_label: Label
var path_label: Label   # play mode: what the next rank asks of you


func _ready() -> void:
	dial = Control.new()
	dial.custom_minimum_size = Vector2(R * 2 + 8, R * 2 + 8)
	dial.draw.connect(_draw_dial)
	add_child(dial)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	big = Label.new()
	big.add_theme_font_size_override("font_size", 19)
	v.add_child(big)
	small = Label.new()
	small.add_theme_font_size_override("font_size", 13)
	small.add_theme_color_override("font_color", Color(0.85, 0.8, 0.7))
	v.add_child(small)
	now_label = Label.new()
	now_label.add_theme_font_size_override("font_size", 13)
	v.add_child(now_label)
	path_label = Label.new()
	path_label.add_theme_font_size_override("font_size", 13)
	path_label.add_theme_color_override("font_color", Color(1, 0.84, 0.45))
	v.add_child(path_label)


## Which half of the double-hour we're in: "early" (the first hour) or "late".
static func half_word(minute: float) -> String:
	var h := int(minute / 60.0) % 24
	return "early" if h % 2 == 1 else "late"


func refresh() -> void:
	if sim == null:
		return
	var m: float = sim.minute_of_day()
	big.text = "%s  ·  %s" % [sim.period_name(), sim.fmt_time(m)]
	small.text = "Day %d of the Season  ·  %s in the hour  ·  seed %d" % [sim.day(), half_word(m), sim.season_seed]
	var ev: Dictionary = sim.current_event()
	var now: String = "between bells" if ev.is_empty() else ev["name"]
	var nxt := ""
	var best := INF
	for e in sim.events_today:
		var s := float(e["start"])
		if s > m and s < best:
			best = s
			nxt = "%s at %s (in %s)" % [e["name"], sim.fmt_time(s), _span(s - m)]
	now_label.text = "Now: %s%s" % [now, "     Next: " + nxt if nxt != "" else ""]
	var mode = sim.get("mode")
	var line := ""
	if mode != null and not mode.watch and mode.player != null and sim.get("progression") != null:
		line = sim.progression.path_line(mode.player)
		if mode.has_method("favour_line"):
			var fl: String = mode.favour_line()
			if fl != "":
				line = (line + "\n" if line != "" else "") + fl
		if mode.player.mood < -0.3 and mode.player.has_method("mood_reasons"):
			var why: Array = mode.player.mood_reasons(2)
			if not why.is_empty():
				line = (line + "\n" if line != "" else "") + "Low spirits. " + " · ".join(PackedStringArray(why))
	path_label.text = line
	path_label.visible = line != ""
	dial.queue_redraw()


static func _span(mins: float) -> String:
	var t := int(mins)
	if t < 60:
		return "%d min" % t
	return "%d h %02d min" % [t / 60, t % 60]


func _draw_dial() -> void:
	if sim == null:
		return
	var c := Vector2(R + 4, R + 4)
	var m: float = sim.minute_of_day()
	# The Hour of the Rat is centred on midnight, at the top of the dial.
	var cur := int(int(m / 60.0) + 1) / 2 % 12
	for i in 12:
		var a0 := -PI / 2.0 + (float(i) - 0.5) / 12.0 * TAU
		var a1 := a0 + TAU / 12.0
		var night := i <= 2 or i >= 10
		var col := Color(0.18, 0.2, 0.32) if night else Color(0.55, 0.45, 0.28)
		if i == cur:
			col = Color(1, 0.8, 0.35)
		dial.draw_arc(c, R - 4, a0 + 0.03, a1 - 0.03, 6, col, 8.0)
	var font := ThemeDB.fallback_font
	for i in [0, 3, 6, 9]:
		var a := -PI / 2.0 + float(i) / 12.0 * TAU
		var p: Vector2 = c + Vector2(cos(a), sin(a)) * (R - 17) + Vector2(-9, 4)
		dial.draw_string(font, p, ANIMALS[i].left(3), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.7))
	var ha := -PI / 2.0 + m / 1440.0 * TAU
	dial.draw_line(c, c + Vector2(cos(ha), sin(ha)) * (R - 6), Color(0.95, 0.3, 0.2), 2.0)
	dial.draw_circle(c, 3.0, Color(0.95, 0.3, 0.2))
