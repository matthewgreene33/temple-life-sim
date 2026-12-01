extends Control
## The scroll itself: one long strip of paper with the title, painted moments, the ending,
## the lives and the seal. Used on screen and, unchanged, in an offscreen viewport for PNG export.

const Painter = preload("res://scripts/chronicle/ink_painter.gd")

const H := 720.0
const ROLLER := 34.0
const TITLE_W := 520.0
const PANEL_W := 470.0
const ENDING_W := 560.0
const LIFE_COL_W := 310.0
const LIVES_PER_COL := 4
const CLOSING_W := 380.0
const MARGIN := 26.0

var data: Dictionary = {}
var sections: Array = []   # [{kind, x, w, ...}]


func set_data(d: Dictionary) -> void:
	data = d
	_layout()
	queue_redraw()


func total_width() -> float:
	if sections.is_empty():
		return 800.0
	var last: Dictionary = sections[sections.size() - 1]
	return float(last["x"]) + float(last["w"]) + ROLLER


func _layout() -> void:
	sections.clear()
	var x := ROLLER
	sections.append({"kind": "title", "x": x, "w": TITLE_W})
	x += TITLE_W
	var panels: Array = data.get("panels", [])
	for i in panels.size():
		sections.append({"kind": "panel", "x": x, "w": PANEL_W, "i": i})
		x += PANEL_W
	sections.append({"kind": "ending", "x": x, "w": ENDING_W})
	x += ENDING_W
	var lives: Array = data.get("lives", [])
	var cols := maxi(1, ceili(float(lives.size()) / LIVES_PER_COL))
	sections.append({"kind": "lives", "x": x, "w": cols * LIFE_COL_W + MARGIN * 2.0, "cols": cols})
	x += cols * LIFE_COL_W + MARGIN * 2.0
	sections.append({"kind": "closing", "x": x, "w": CLOSING_W})
	custom_minimum_size = Vector2(total_width(), H)
	size = custom_minimum_size
	_build_pictures()


## Each painting lives in its own clipped child, so brush strokes never bleed into the next panel.
func _build_pictures() -> void:
	for c in get_children():
		if c is PanelPicture:
			remove_child(c)
			c.queue_free()
	for s in sections:
		if s["kind"] != "panel":
			continue
		var pic := PanelPicture.new()
		var pr := _pic_rect(Rect2(float(s["x"]), 0, float(s["w"]), H))
		pic.position = pr.position
		pic.size = pr.size
		pic.panel = data["panels"][int(s["i"])]
		pic.people = data.get("people", {})
		add_child(pic)


class PanelPicture extends Control:
	var panel: Dictionary = {}
	var people: Dictionary = {}

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(Painter.PAPER_DARK.r, Painter.PAPER_DARK.g, Painter.PAPER_DARK.b, 0.35))
		Painter.paint_panel(self, r, panel, people)
		draw_rect(r, Painter.ink(0.55), false, 1.5)


func _draw() -> void:
	var w := total_width()
	_paper(Rect2(0, 0, w, H))
	for s in sections:
		var r := Rect2(float(s["x"]), 0, float(s["w"]), H)
		match s["kind"]:
			"title":
				_draw_title(r)
			"panel":
				_draw_panel(r, data["panels"][int(s["i"])], int(s["i"]))
			"ending":
				_draw_ending(r)
			"lives":
				_draw_lives(r, int(s["cols"]))
			"closing":
				_draw_closing(r)
	_rollers(w)


# ---------------------------------------------------------------- paper and rollers

func _paper(r: Rect2) -> void:
	draw_rect(r, Painter.PAPER)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1)) + 99
	# Silk border bands top and bottom
	draw_rect(Rect2(r.position.x, 0, r.size.x, 18), Color(0.55, 0.47, 0.36))
	draw_rect(Rect2(r.position.x, H - 18, r.size.x, 18), Color(0.55, 0.47, 0.36))
	draw_line(Vector2(0, 18), Vector2(r.size.x, 18), Painter.ink(0.5), 1.0)
	draw_line(Vector2(0, H - 18), Vector2(r.size.x, H - 18), Painter.ink(0.5), 1.0)
	# Fibres and age spots
	for i in int(r.size.x / 6.0):
		var x := rng.randf_range(0, r.size.x)
		var y := rng.randf_range(20, H - 20)
		draw_line(Vector2(x, y), Vector2(x + rng.randf_range(-14, 14), y + rng.randf_range(-3, 3)), Color(0.6, 0.52, 0.4, 0.12), 1.0)
	for i in int(r.size.x / 220.0):
		draw_circle(Vector2(rng.randf_range(0, r.size.x), rng.randf_range(30, H - 30)), rng.randf_range(10, 40), Color(0.7, 0.6, 0.4, 0.05))


func _rollers(w: float) -> void:
	for x in [0.0, w - ROLLER]:
		draw_rect(Rect2(x, -6, ROLLER, H + 12), Color(0.28, 0.17, 0.1))
		draw_rect(Rect2(x + 4, -6, 6, H + 12), Color(0.45, 0.3, 0.18))
		draw_rect(Rect2(x + 6, -14, ROLLER - 12, 10), Color(0.75, 0.62, 0.3))
		draw_rect(Rect2(x + 6, H + 4, ROLLER - 12, 10), Color(0.75, 0.62, 0.3))


# ---------------------------------------------------------------- text helpers

func _text(pos: Vector2, text: String, width: float, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	var fnt := Painter.font()
	draw_multiline_string(fnt, pos + Vector2(0, fs), text, align, width, fs, -1, col)
	return fnt.get_multiline_string_size(text, align, width, fs).y


# ---------------------------------------------------------------- sections

func _draw_title(r: Rect2) -> void:
	var x := r.position.x + MARGIN
	var w := r.size.x - MARGIN * 2.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1))
	# A wide landscape wash behind the title
	Painter.mountains(self, Rect2(r.position.x + 14, H * 0.45, r.size.x - 28, H * 0.45), rng, 3, 0.85)
	var y := 60.0
	y += _text(Vector2(x, y), str(data.get("title", "CHRONICLE")), w, 30, Painter.ink(0.95), HORIZONTAL_ALIGNMENT_CENTER) + 12
	draw_line(Vector2(x + w * 0.25, y), Vector2(x + w * 0.75, y), Painter.ink(0.6), 2.0)
	y += 18
	y += _text(Vector2(x, y), "\"%s\"" % str(data.get("epigraph", "")), w, 17, Painter.ink(0.8), HORIZONTAL_ALIGNMENT_CENTER) + 18
	var facts := "Temple focus: %s\nDays lived: %d\nSeed: %s" % [str(data.get("focus", "")), int(data.get("days", 0)), str(data.get("seed", ""))]
	_text(Vector2(x, y), facts, w, 14, Painter.ink(0.6), HORIZONTAL_ALIGNMENT_CENTER)
	# Vertical ink rule at the end of the section
	draw_line(Vector2(r.end.x - 4, 40), Vector2(r.end.x - 4, H - 40), Painter.ink(0.25), 1.0)


func _pic_rect(r: Rect2) -> Rect2:
	return Rect2(r.position.x + 22, 46, r.size.x - 44, 420)


func _draw_panel(r: Rect2, panel: Dictionary, idx: int) -> void:
	var pic := _pic_rect(r)
	draw_rect(pic.grow(3), Painter.ink(0.12))
	var label := str(panel.get("label", ""))
	draw_string(Painter.font(), Vector2(pic.position.x, pic.position.y - 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Painter.ink(0.55))
	draw_string(Painter.font(), Vector2(pic.end.x - 24, pic.position.y - 10), _numeral(idx + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Painter.ink(0.55))
	_text(Vector2(pic.position.x, pic.end.y + 16), str(panel.get("caption", "")), pic.size.x, 16, Painter.ink(0.88))


func _numeral(n: int) -> String:
	var r := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]
	return r[n] if n < r.size() else str(n)


func _draw_ending(r: Rect2) -> void:
	var x := r.position.x + MARGIN
	var w := r.size.x - MARGIN * 2.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1)) + 7
	var ruin: bool = str(data.get("ending", "")) == "ruin"
	if ruin:
		Painter.fire(self, Vector2(r.position.x + r.size.x * 0.5, H - 60), r.size.x * 0.7, 120, rng)
	else:
		Painter.pine(self, Vector2(r.position.x + r.size.x * 0.62, H - 40), 230, rng, 0.45)
	var y := 56.0
	y += _text(Vector2(x, y), "HOW IT END" if not ruin else "HOW IT FALL", w, 22, Painter.ink(0.9)) + 10
	y += _text(Vector2(x, y), str(data.get("ending_line", "")), w, 17, Painter.ink(0.85)) + 20
	var hearts: Array = data.get("hearts", [])
	if not hearts.is_empty():
		y += _text(Vector2(x, y), "HIDDEN HEARTS", w, 18, Painter.ink(0.85)) + 8
		for h in hearts:
			var col := Painter.RED if h.get("result", "") == "exposed" else Painter.ink(0.8)
			y += _text(Vector2(x + 10, y), "• " + str(h.get("line", "")), w - 10, 15, col) + 6
		y += 12
	_text(Vector2(x, y), str(data.get("tally", "")), w * 0.75, 15, Painter.ink(0.65))


func _draw_lives(r: Rect2, cols: int) -> void:
	var x0 := r.position.x + MARGIN
	_text(Vector2(x0, 40), "THE LIVES OF THIS SEASON", r.size.x - MARGIN * 2.0, 22, Painter.ink(0.9))
	var lives: Array = data.get("lives", [])
	var people: Dictionary = data.get("people", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1)) + 3
	for i in lives.size():
		var col := i / LIVES_PER_COL
		var row := i % LIVES_PER_COL
		var x := x0 + col * LIFE_COL_W
		var y := 90.0 + row * 148.0
		var l: Dictionary = lives[i]
		var key = l.get("id", -1)
		var p = people.get(key, people.get(str(key), {}))
		if typeof(p) == TYPE_DICTIONARY and not p.is_empty():
			var pose := "fallen" if l.get("fate", "") in ["down", "dead"] else "stand"
			Painter.figure(self, Vector2(x + 26, y + 92), 34.0, p, pose, 1.0, rng, false)
		var tx := x + 64
		var tw := LIFE_COL_W - 76
		var name_line := str(l.get("name", ""))
		if str(l.get("epithet", "")) != "":
			name_line += " " + str(l["epithet"])
		var yy := y
		yy += _text(Vector2(tx, yy), name_line, tw, 15, Painter.ink(0.95)) + 2
		yy += _text(Vector2(tx, yy), str(l.get("rank", "")), tw, 12, Painter.ink(0.5)) + 3
		yy += _text(Vector2(tx, yy), str(l.get("line", "")), tw, 13, Painter.ink(0.8)) + 2
		_text(Vector2(tx, yy), str(l.get("verdict", "")), tw, 13, Painter.ink(0.6))
	for c in range(1, cols):
		var lx := x0 + c * LIFE_COL_W - 8
		draw_line(Vector2(lx, 90), Vector2(lx, H - 50), Painter.ink(0.15), 1.0)


func _draw_closing(r: Rect2) -> void:
	var x := r.position.x + MARGIN
	var w := r.size.x - MARGIN * 2.0
	_text(Vector2(x, 120), str(data.get("closing", "")), w, 17, Painter.ink(0.85), HORIZONTAL_ALIGNMENT_CENTER)
	Painter.seal(self, Vector2(r.position.x + r.size.x * 0.5, H * 0.58), 120.0, str(data.get("seal", "TEMPLE BRUSH")), int(data.get("seed", 1)))
	_text(Vector2(x, H - 90), str(data.get("written_at", "")), w, 11, Painter.ink(0.4), HORIZONTAL_ALIGNMENT_CENTER)
