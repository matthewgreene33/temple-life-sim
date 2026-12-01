extends CanvasLayer
## Watch-mode interface: clock, speed buttons, event feed, inspect panel and notice board.
## Built in code so the scene file stays tiny and easy to open.

var sim

var clock_label: Label
var speed_buttons: Array = []
var seeing_button: CheckButton
var feed_text: RichTextLabel
var inspect_panel: PanelContainer
var inspect_text: RichTextLabel
var follow_button: Button
var board_panel: PanelContainer
var board_text: RichTextLabel

const SPEED_LABELS := ["Pause", "1x", "2x", "4x", "8x", "16x", "32x"]


func _ready() -> void:
	_build_top_bar()
	_build_feed()
	_build_inspect()
	_build_board()
	_build_help()


func _panel(color := Color(0.08, 0.06, 0.05, 0.86)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = Color(0.55, 0.38, 0.2, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _rich() -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 14)
	r.meta_clicked.connect(_on_meta_clicked)
	return r


func _build_top_bar() -> void:
	var p := _panel()
	p.set_anchors_preset(Control.PRESET_TOP_LEFT)
	p.position = Vector2(10, 10)
	add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	clock_label = Label.new()
	clock_label.add_theme_font_size_override("font_size", 18)
	v.add_child(clock_label)
	var h := HBoxContainer.new()
	v.add_child(h)
	for i in SPEED_LABELS.size():
		var b := Button.new()
		b.text = SPEED_LABELS[i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): sim.set_speed(i))
		h.add_child(b)
		speed_buttons.append(b)
	var board_btn := Button.new()
	board_btn.text = "Notice board (N)"
	board_btn.focus_mode = Control.FOCUS_NONE
	board_btn.pressed.connect(toggle_board)
	h.add_child(board_btn)
	seeing_button = CheckButton.new()
	seeing_button.text = "All-seeing (Tab)"
	seeing_button.focus_mode = Control.FOCUS_NONE
	seeing_button.toggled.connect(func(on): sim.set_all_seeing(on))
	h.add_child(seeing_button)
	var new_btn := Button.new()
	new_btn.text = "New Season (R)"
	new_btn.focus_mode = Control.FOCUS_NONE
	new_btn.pressed.connect(func(): sim.new_season())
	h.add_child(new_btn)


func _build_feed() -> void:
	var p := _panel()
	p.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	p.offset_left = -440
	p.offset_right = -10
	p.offset_top = 10
	p.offset_bottom = -10
	add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var title := Label.new()
	title.text = "What is happening at the temple"
	title.add_theme_font_size_override("font_size", 16)
	v.add_child(title)
	feed_text = _rich()
	feed_text.scroll_following = true
	v.add_child(feed_text)


func _build_inspect() -> void:
	inspect_panel = _panel()
	inspect_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	inspect_panel.offset_left = 10
	inspect_panel.offset_right = 470
	inspect_panel.offset_top = -470
	inspect_panel.offset_bottom = -40
	add_child(inspect_panel)
	var v := VBoxContainer.new()
	inspect_panel.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var title := Label.new()
	title.text = "Inspect"
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title)
	follow_button = Button.new()
	follow_button.text = "Follow (F)"
	follow_button.toggle_mode = true
	follow_button.focus_mode = Control.FOCUS_NONE
	follow_button.toggled.connect(func(on): sim.follow = on and sim.selected != null)
	h.add_child(follow_button)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): sim.select(null))
	h.add_child(close)
	inspect_text = _rich()
	v.add_child(inspect_text)
	inspect_panel.visible = false


func _build_board() -> void:
	board_panel = _panel(Color(0.30, 0.20, 0.11, 0.97))
	board_panel.set_anchors_preset(Control.PRESET_CENTER)
	board_panel.offset_left = -330
	board_panel.offset_right = 330
	board_panel.offset_top = -300
	board_panel.offset_bottom = 300
	add_child(board_panel)
	var v := VBoxContainer.new()
	board_panel.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var title := Label.new()
	title.text = "The Notice Board"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title)
	var close := Button.new()
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_board)
	h.add_child(close)
	board_text = _rich()
	board_text.add_theme_color_override("default_color", Color(0.15, 0.1, 0.06))
	var paper := _panel(Color(0.95, 0.91, 0.80))
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_child(board_text)
	v.add_child(paper)
	board_panel.visible = false


func _build_help() -> void:
	var l := Label.new()
	l.text = "WASD / arrows / right-drag: pan    Wheel: zoom    Click someone: inspect    Click a dusty floor: footprints    Space: pause    1-6: speed    B: summon a beast"
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	l.offset_left = 14
	l.offset_top = -30
	l.offset_bottom = -8
	add_child(l)


# ---------------------------------------------------------------- updates

func refresh() -> void:
	if clock_label == null or sim == null:
		return
	var ev: Dictionary = sim.current_event()
	var now: String = "between bells" if ev.is_empty() else ev["name"]
	clock_label.text = "Day %d of the Season  ·  %s  ·  %s\nNow: %s      %s      Season seed %d" % [sim.day(), sim.period_name(), sim.fmt_time(sim.minute_of_day()), now, sim.rituals.status_line(), sim.season_seed]
	for i in speed_buttons.size():
		speed_buttons[i].set_pressed_no_signal(i == sim.speed_index)
	seeing_button.set_pressed_no_signal(sim.all_seeing)
	follow_button.set_pressed_no_signal(sim.follow)

	if sim.selected != null:
		inspect_panel.visible = true
		inspect_text.text = sim.describe(sim.selected)
	elif sim.selected_tile.x >= 0:
		inspect_panel.visible = true
		inspect_text.text = sim.describe_tile(sim.selected_tile)
	else:
		inspect_panel.visible = false

	if board_panel.visible:
		_fill_board()


func _fill_board() -> void:
	var s := ""
	if sim.notices.is_empty():
		s = "(The board is empty. The Prior has not been yet.)"
	for n in sim.notices:
		s += "[b]%s[/b]   [i]posted by %s[/i]\n%s\n\n" % [n["title"], n["by"], n["text"]]
	board_text.text = s


func append_feed(line: String) -> void:
	if feed_text != null:
		feed_text.append_text(line + "\n")


func rebuild_feed() -> void:
	feed_text.clear()
	for e in sim.feed:
		if e["public"] or sim.all_seeing:
			feed_text.append_text(e["text"] + "\n")


func toggle_board() -> void:
	board_panel.visible = not board_panel.visible
	if board_panel.visible:
		_fill_board()


func close_board() -> void:
	board_panel.visible = false


func _on_meta_clicked(meta) -> void:
	var id := int(str(meta))
	if sim.by_id.has(id):
		sim.select(sim.by_id[id])
		sim.follow = true
