extends PanelContainer
## The Options window, shared by the title screen and the in-game Esc menu. Changes take effect
## at once and are written to user://settings.cfg when the window closes.

signal closed

const Style = preload("res://scripts/ui/ui_style.gd")
const Settings = preload("res://scripts/ui/title/settings.gd")


func _ready() -> void:
	if not Settings.loaded:
		Settings.load_settings()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.04, 0.96)
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(460, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(Style.label("Options", 24, Style.GOLD))

	var fs := CheckButton.new()
	fs.text = "Fullscreen"
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(_change.bind("fullscreen"))
	box.add_child(fs)
	var vs := CheckButton.new()
	vs.text = "VSync"
	vs.button_pressed = Settings.vsync
	vs.toggled.connect(_change.bind("vsync"))
	box.add_child(vs)
	_slider(box, "Scale (text and world)", 0.75, 1.75, 0.05, Settings.ui_scale, _change.bind("ui_scale"), func(v): return "%d%%" % int(round(v * 100)), false)
	_slider(box, "Volume", 0.0, 1.0, 0.05, Settings.master_volume, _change.bind("master_volume"), func(v): return "%d%%" % int(round(v * 100)))

	var row := HBoxContainer.new()
	row.add_child(Style.label("Game speed when a Season starts", 15))
	var sp := OptionButton.new()
	for i in Settings.SPEED_NAMES.size():
		sp.add_item(Settings.SPEED_NAMES[i], i)
	sp.select(Settings.start_speed)
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.item_selected.connect(func(i): Settings.start_speed = i)
	row.add_child(sp)
	box.add_child(row)

	var done := Button.new()
	done.text = "Done"
	done.custom_minimum_size = Vector2(0, 36)
	done.pressed.connect(close)
	box.add_child(done)


func _change(value, key: String) -> void:
	match key:
		"fullscreen":
			Settings.fullscreen = bool(value)
		"vsync":
			Settings.vsync = bool(value)
		"ui_scale":
			Settings.ui_scale = float(value)
		"master_volume":
			Settings.master_volume = float(value)
	Settings.apply(get_tree())


func close() -> void:
	Settings.save_settings()
	visible = false
	closed.emit()


func _slider(box: VBoxContainer, title: String, lo: float, hi: float, step: float, value: float, on_change: Callable, fmt: Callable, live := true) -> void:
	var row := HBoxContainer.new()
	var l := Style.label(title, 15)
	l.custom_minimum_size = Vector2(200, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := Style.label(fmt.call(value), 15)
	v.custom_minimum_size = Vector2(52, 0)
	row.add_child(v)
	# Scale is applied when the slider is let go, so the window does not jump under the mouse.
	s.value_changed.connect(func(x): v.text = fmt.call(x))
	if live:
		s.value_changed.connect(on_change)
	else:
		s.drag_ended.connect(func(_changed): on_change.call(s.value))
	box.add_child(row)
