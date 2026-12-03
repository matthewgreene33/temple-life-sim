extends CanvasLayer
## The Esc menu during a Season: the whole temple from above (what is happening and where you
## are), and Resume, Save, Load, New Season, Options, Main menu, Quit. The Season's own
## commands live only here, not on the right-click menu.
## Leaving for the title screen or the desktop saves the Season first, like closing the window.

const Style = preload("res://scripts/ui/ui_style.gd")
const OptionsPanel = preload("res://scripts/ui/title/options_panel.gd")
const SeasonSave = preload("res://scripts/save/season_save.gd")
const TempleOverview = preload("res://scripts/ui/temple_overview.gd")
const TITLE_SCENE := "res://scenes/title.tscn"

var sim
var _shade: ColorRect
var _box: PanelContainer
var _options
var _map
var _load_btn: Button
var _clear_btn: Button
var _speed_before := 1


func _ready() -> void:
	layer = 50
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(center)
	_box = Style.panel(Color(0.08, 0.05, 0.04, 0.96))
	center.add_child(_box)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	_box.add_child(h)
	_map = TempleOverview.new()
	_map.sim = sim
	_map.custom_minimum_size = Vector2(560, 420)
	h.add_child(_map)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(260, 0)
	v.add_theme_constant_override("separation", 8)
	h.add_child(v)
	var t := Style.label("The Season waits", 22, Style.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	for pair in [["Resume", close], ["Save the Season", _save], ["Load the saved Season", _load],
			["Start a new Season", _new_season], ["Clear the alerts", _clear_alerts],
			["Options", _open_options], ["Main menu", _to_title], ["Quit to desktop", _quit]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(0, 38)
		b.pressed.connect(pair[1])
		v.add_child(b)
		if pair[0] == "Load the saved Season":
			_load_btn = b
		elif pair[0] == "Clear the alerts":
			_clear_btn = b
	_options = OptionsPanel.new()
	_options.visible = false
	_options.closed.connect(func(): _box.visible = true)
	center.add_child(_options)
	_shade.visible = false


func is_open() -> bool:
	return _shade.visible


func open() -> void:
	if is_open():
		return
	_speed_before = sim.speed_index if sim.speed_index > 0 else sim.speed_before_pause
	sim.set_speed(0)
	var saved: String = SeasonSave.peek_label() if sim.persist else ""
	_load_btn.text = "Load the saved Season (%s)" % saved if saved != "" else "Load the saved Season (none yet)"
	_load_btn.disabled = saved == ""
	_clear_btn.visible = sim.ui.alerts != null and not sim.ui.alerts.alerts.is_empty()
	_map.refresh()
	_box.visible = true
	_options.visible = false
	_shade.visible = true


func close() -> void:
	if not is_open():
		return
	_shade.visible = false
	sim.set_speed(_speed_before)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	get_viewport().set_input_as_handled()   # the Season stays still behind the menu
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _options.visible:
			_options.close()
		else:
			close()


func _save() -> void:
	sim.save_season()
	close()


func _load() -> void:
	close()
	sim.load_season()


func _new_season() -> void:
	close()
	sim.new_season()


func _clear_alerts() -> void:
	sim.ui.alerts.clear_all()
	_clear_btn.visible = false


func _open_options() -> void:
	_box.visible = false
	_options.visible = true


func _to_title() -> void:
	sim.save_season(true)
	get_tree().change_scene_to_file(TITLE_SCENE)


func _quit() -> void:
	sim.save_season(true)
	get_tree().quit()
