extends CanvasLayer
## The playtest guide: data/playtest_guide.md shown in a panel down the right of the screen.
## Opened from the F1 debug menu; Esc or the Close button shuts it. The game keeps running
## underneath, and the page stays where you scrolled it.
##
## The file understands "# title", "## heading", "- point" and plain lines, nothing more.

const Style = preload("res://scripts/ui/ui_style.gd")
const PATH := "res://data/playtest_guide.md"

var text: RichTextLabel
var _root: PanelContainer


func _ready() -> void:
	layer = 41                 # over the debug menu, under the Esc menu (50)
	_root = Style.panel(Color(0.06, 0.05, 0.08, 0.95))
	_root.anchor_left = 1.0
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.offset_left = -520
	_root.offset_right = -12
	_root.offset_top = 12
	_root.offset_bottom = -12
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_root.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Style.label("Playtest guide", 18, Style.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := Style.button("Close (Esc)", false)
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(close)
	head.add_child(x)
	text = Style.rich()
	text.fit_content = false
	text.scroll_active = true
	text.focus_mode = Control.FOCUS_NONE
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(text)
	text.text = to_bbcode(FileAccess.get_file_as_string(PATH))
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open() -> void:
	_root.visible = true


func close() -> void:
	_root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


static func to_bbcode(source: String) -> String:
	if source == "":
		return "The guide file (%s) is missing." % PATH
	var out: PackedStringArray = []
	for line in source.replace("\r", "").split("\n"):
		var s := line.replace("[", "[lb]")
		if s.begins_with("## "):
			out.append("[font_size=17][color=#d8b060]%s[/color][/font_size]" % s.substr(3))
		elif s.begins_with("# "):
			out.append("[font_size=20][color=#d8b060]%s[/color][/font_size]" % s.substr(2))
		elif s.begins_with("- "):
			out.append("[indent]• %s[/indent]" % s.substr(2))
		else:
			out.append(s)
	return "\n".join(out)
