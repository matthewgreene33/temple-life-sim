extends RefCounted
## Shared look for the placeholder UI: dark lacquer panels with a bronze edge.

const INK := Color(0.08, 0.06, 0.05, 0.86)
const BRONZE := Color(0.55, 0.38, 0.2, 0.9)
const PAPER := Color(0.95, 0.91, 0.80)
const PAPER_INK := Color(0.15, 0.1, 0.06)
const GOLD := Color(1, 0.82, 0.3)


static func panel(color := INK) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	return p


static func rich(on_meta: Callable = Callable()) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 14)
	r.add_theme_font_size_override("italics_font_size", 14)
	if on_meta.is_valid():
		r.meta_clicked.connect(on_meta)
	return r


static func button(text: String, toggle: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	return b


static func check(text: String) -> CheckButton:
	var b := CheckButton.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	return b


static func label(text: String, size := 14, color := Color(1, 1, 1, 0.9)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
