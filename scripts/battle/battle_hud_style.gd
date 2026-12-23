extends RefCounted
## The battle HUD's look: black lacquer frames with a double gold rule and fretwork corners,
## vermilion lacquer buttons, seal stamps, and bars for blood (血) and qi (氣).

const LACQUER := Color(0.07, 0.03, 0.03, 0.9)
const LACQUER_RED := Color(0.40, 0.06, 0.05)
const VERMILION := Color(0.78, 0.16, 0.10)
const GOLD := Color(0.93, 0.76, 0.36)
const GOLD_DIM := Color(0.62, 0.48, 0.24)
const PAPER := Color(0.96, 0.91, 0.80)
const JADE := Color(0.36, 0.72, 0.55)
const BLOOD := Color(0.80, 0.16, 0.12)
const QI := Color(0.42, 0.66, 0.95)
const QI_READY := Color(1.0, 0.80, 0.30)


## A lacquer frame: PanelContainer with a gold double rule and hooked corners drawn on it.
class Frame extends PanelContainer:
	var corner := 9.0
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size).grow(-4.0)
		if r.size.x < 2.0 * corner or r.size.y < 2.0 * corner:
			return
		draw_rect(r, Color(GOLD_DIM, 0.55), false, 1.0)
		# fretwork hooks (回 pattern) in each corner
		var c := corner
		for k in [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)],
				[Vector2(r.position.x, r.end.y), Vector2(1, -1)], [r.end, Vector2(-1, -1)]]:
			var o: Vector2 = k[0]
			var d: Vector2 = k[1]
			var pts := PackedVector2Array([o + Vector2(c * d.x, 0), o, o + Vector2(0, c * d.y)])
			draw_polyline(pts, GOLD, 2.0)
			var q := PackedVector2Array([o + Vector2(c * 0.6 * d.x, c * 0.25 * d.y), o + Vector2(c * 0.25 * d.x, c * 0.25 * d.y),
				o + Vector2(c * 0.25 * d.x, c * 0.6 * d.y)])
			draw_polyline(q, GOLD, 1.0)


static func frame(color := LACQUER, margin := 12) -> PanelContainer:
	var p := Frame.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(1)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 4
	p.add_theme_stylebox_override("panel", sb)
	return p


static func _box(bg: Color, border: Color, w := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


## A vermilion lacquer button with a gold edge.
static func button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box(LACQUER_RED, GOLD_DIM))
	b.add_theme_stylebox_override("hover", _box(Color(0.56, 0.11, 0.07), GOLD, 2))
	b.add_theme_stylebox_override("pressed", _box(Color(0.26, 0.04, 0.03), GOLD, 2))
	b.add_theme_stylebox_override("disabled", _box(Color(0.16, 0.12, 0.11, 0.9), Color(0.35, 0.3, 0.25)))
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.8))
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.55, 0.5, 0.7))
	b.add_theme_font_size_override("font_size", 14)
	return b


static func label(text: String, size := 14, color := PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A red seal stamp with one character, like the chop on a painting.
static func seal(ch: String, size := 18, col := VERMILION) -> Label:
	var l := label(ch, size, PAPER)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = Color(PAPER, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(3)
	l.add_theme_stylebox_override("normal", sb)
	l.custom_minimum_size = Vector2(size + 8, size + 8)
	return l


## A heading: seal + gold title on one row.
static func heading(ch: String, text: String, size := 17) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(seal(ch, size))
	var t := label(text, size, GOLD)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(t)
	return h


## Bar with a thin gold frame on a dark well.
static func bar_style(bar: ProgressBar, col: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.01, 0.01, 0.85)
	bg.border_color = GOLD_DIM
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.border_color = Color(1, 1, 1, 0.0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)


# ------------------------------------------------------------------ words, not numbers

## How hard a part is to hit, from the aim chance (0-100).
static func aim_word(pct: float) -> String:
	if pct >= 85.0: return "an easy mark"
	if pct >= 65.0: return "a fair mark"
	if pct >= 45.0: return "a hard mark"
	if pct >= 25.0: return "a long reach"
	return "a desperate reach"


## How a fighter or part looks, from the fraction of HP left.
static func wound_word(frac: float) -> String:
	if frac >= 0.95: return "unhurt"
	if frac >= 0.7: return "scratched"
	if frac >= 0.45: return "wounded"
	if frac >= 0.2: return "badly hurt"
	return "barely standing"


## How dangerous an incoming blow looks, from its damage against the defender's HP left.
static func threat_word(dmg: float, hp_left: float) -> String:
	var k := dmg / maxf(1.0, hp_left)
	if k >= 0.8: return "It could end you."
	if k >= 0.4: return "A heavy blow."
	if k >= 0.18: return "A solid blow."
	return "A light blow."


## A dodge's odds, in words.
static func chance_word(pct: float) -> String:
	if pct >= 75.0: return "you'll likely slip it"
	if pct >= 50.0: return "a fair chance to slip it"
	if pct >= 30.0: return "a slim chance to slip it"
	return "little chance to slip it"


## The same, for something you try rather than something you slip.
static func odds_word(pct: float) -> String:
	if pct >= 75.0: return "likely to work"
	if pct >= 50.0: return "a fair chance"
	if pct >= 30.0: return "a slim chance"
	return "a long shot"


static func bond_word(affection: float) -> String:
	if affection >= 0.85: return "sworn to you"
	if affection >= 0.65: return "devoted"
	if affection >= 0.45: return "fond of you"
	return "lukewarm"
