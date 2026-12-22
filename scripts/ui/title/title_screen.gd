extends Control
## The title screen: Load, New, Options, Exit.
##   Load  lists the saved Season (and the backup of the save before it) from save/season_save.gd
##         and rebuilds it the same way the in-game Load does (main.gd _pending_load).
##   New   opens the New Game screen (new_game_screen.gd): temple size, cast, years of history,
##         hand-made characters.

const Style = preload("res://scripts/ui/ui_style.gd")
const Ink = preload("res://scripts/chronicle/ink_painter.gd")
const Backdrop = preload("res://scripts/ui/title/title_backdrop.gd")
const PreviewPerson = preload("res://scripts/ui/title/preview_person.gd")
const OptionsPanel = preload("res://scripts/ui/title/options_panel.gd")
const NewGameScreen = preload("res://scripts/ui/title/new_game_screen.gd")
const Settings = preload("res://scripts/ui/title/settings.gd")
const SeasonSave = preload("res://scripts/save/season_save.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
const Main = preload("res://scripts/main.gd")
const PlayMode = preload("res://scripts/watch/play_mode.gd")
const MAIN_SCENE := "res://scenes/main.tscn"

var backdrop
var menu: VBoxContainer
var load_panel: PanelContainer
var options
var new_game
var walkers: Array = []
var buttons := {}


func _ready() -> void:
	if not Settings.loaded:
		Settings.load_settings()
	Settings.apply(get_tree())
	var args := OS.get_cmdline_user_args()
	if "talk_thief" in args or "talk_witness" in args:
		get_tree().call_deferred("change_scene_to_file","res://scenes/talk_playtest.tscn")
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop = Backdrop.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_spawn_procession()

	var left := MarginContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.add_theme_constant_override("margin_left", 90)
	left.add_theme_constant_override("margin_top", 110)
	add_child(left)
	menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 12)
	left.add_child(menu)
	var title := Label.new()
	title.text = "Temple Life Sim"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Ink.INK)
	menu.add_child(title)
	var sub := Label.new()
	sub.text = "a wuxia temple life, one Season at a time"
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(Ink.INK, 0.7))
	menu.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	menu.add_child(gap)
	for pair in [["Load", _open_load], ["New", _open_new], ["Options", _open_options], ["Exit", _exit]]:
		var b := _ink_button(pair[0])
		b.pressed.connect(pair[1])
		menu.add_child(b)
		buttons[pair[0]] = b
	var has_save := SeasonSave.exists() or SeasonSave.exists(SeasonSave.PATH + ".prev") or SeasonSave.exists(SeasonSave.PATH + ".dawn")
	buttons["Load"].disabled = not has_save
	buttons["Load"].tooltip_text = "" if has_save else "No saved Season yet."

	load_panel = _build_load_panel()
	add_child(load_panel)
	options = OptionsPanel.new()
	options.visible = false
	options.set_anchors_preset(Control.PRESET_CENTER)
	options.closed.connect(_back_to_menu)
	add_child(options)


func _ink_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(300, 52)
	b.add_theme_font_size_override("font_size", 30)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_left = 16
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(Ink.INK, 0.12)
	hover.border_color = Color(Ink.RED, 0.8)
	hover.border_width_left = 5
	hover.content_margin_left = 16
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_color", Ink.INK)
	b.add_theme_color_override("font_hover_color", Ink.RED)
	b.add_theme_color_override("font_pressed_color", Ink.RED)
	b.add_theme_color_override("font_focus_color", Ink.INK)
	b.add_theme_color_override("font_disabled_color", Color(Ink.INK, 0.3))
	return b


## A few disciples walking the mountain path, drawn with the game's layered sprites.
func _spawn_procession() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_usec()
	var y := get_viewport_rect().size.y * 0.9
	var w := get_viewport_rect().size.x
	for i in 6:
		var p = PreviewPerson.new()
		p.season_seed = rng.randi() % 100000 + 1
		p.id = i
		p.sister = rng.randf() < 0.5
		p.rank_level = [0, 0, 0, 1, 2, 3][rng.randi() % 6]
		p.role = "prior" if i == 0 else "outer"
		p.position = Vector2(w - i * rng.randf_range(90, 150) - 60, y)
		p.scale = Vector2(2.4, 2.4)
		p.walk_velocity = Vector2(-26.0, 0)
		p.wrap_x = Vector2(-80, w + 80)
		add_child(p)
		if not p.build():
			p.queue_free()
			continue
		walkers.append(p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and backdrop != null:
		var y: float = size.y * 0.9
		for p in walkers:
			p.position.y = y
			p.wrap_x = Vector2(-80, size.x + 80)


# ---------------------------------------------------------------- Load

func _build_load_panel() -> PanelContainer:
	var p := Style.panel(Color(0.08, 0.05, 0.04, 0.95))
	p.visible = false
	p.custom_minimum_size = Vector2(520, 0)
	p.set_anchors_preset(Control.PRESET_CENTER)
	return p


func _open_load() -> void:
	for c in load_panel.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	load_panel.add_child(v)
	v.add_child(Style.label("Load a Season", 24, Style.GOLD))
	var any := false
	for slot in save_slots():
		any = true
		var row := HBoxContainer.new()
		var info := Style.label("%s\n%s" % [slot["label"], slot["note"]], 15)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var b := Button.new()
		b.text = "Load"
		b.custom_minimum_size = Vector2(90, 40)
		b.disabled = slot.has("error")
		b.pressed.connect(load_save.bind(slot["path"]))
		row.add_child(b)
		v.add_child(row)
	if not any:
		v.add_child(Style.label("No saved Season yet. Seasons save at dawn, from the Esc menu, and when you close the game.", 15))
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(_back_to_menu)
	v.add_child(back)
	menu.visible = false
	load_panel.visible = true
	load_panel.reset_size()
	load_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


## The saves the save system keeps: the slot itself, then the backup of the save before it.
static func save_slots() -> Array:
	var out: Array = []
	for pair in [[SeasonSave.PATH, "Last save"], [SeasonSave.PATH + ".prev", "Previous save (backup)"],
		[SeasonSave.PATH + ".dawn", "Dawn recovery copy"]]:
		var path: String = pair[0]
		var data := SeasonSave.read_exact(path)
		if data.is_empty():
			continue
		if data.has("error"):
			out.append({"path": path, "label": "(unreadable save)", "note": str(data["error"]), "error": true})
			continue
		var gs: Dictionary = data.get("game_setup", {}) if data.get("game_setup") is Dictionary else {}
		var extra := ""
		if not gs.is_empty():
			extra = ", %s temple" % GameSetup.SIZES.get(str(gs.get("temple_size", "medium")), GameSetup.SIZES["medium"])["name"].to_lower()
			if int(gs.get("history_years", 0)) > 0:
				extra += ", %d years of history" % int(gs["history_years"])
		out.append({"path": path, "label": str(data.get("label", "a saved Season")),
			"note": "%s · saved %s · seed %d%s" % [pair[1], str(data.get("saved_at", "?")).replace("T", " "), int(data.get("season_seed", 0)), extra]})
	return out


## Rebuilds the saved Season (main.gd replays it from its seed and input journal).
func load_save(path: String) -> void:
	var data := SeasonSave.read_exact(path)
	if data.is_empty() or data.has("error"):
		_open_load()
		return
	Main._pending_load = data
	Main._booted = true   # chosen here, so the Season does not ask "continue?" again
	get_tree().change_scene_to_file(MAIN_SCENE)


# ---------------------------------------------------------------- New, Options, Exit

func _open_new() -> void:
	menu.visible = false
	if new_game == null:
		new_game = NewGameScreen.new()
		new_game.set_anchors_preset(Control.PRESET_FULL_RECT)
		new_game.back.connect(_back_to_menu)
		new_game.begin.connect(start_new_game)
		add_child(new_game)
	new_game.visible = true


## Starts a Season with the New Game choices (already copied into GameSetup).
func start_new_game() -> void:
	GameSetup.active = true
	PlayMode.start_watch = GameSetup.start_watch
	Main._next_seed = 0
	Main._pending_load = {}
	Main._booted = true
	get_tree().change_scene_to_file(MAIN_SCENE)


func _open_options() -> void:
	menu.visible = false
	options.visible = true
	options.reset_size()
	options.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


func _exit() -> void:
	get_tree().quit()


func _back_to_menu() -> void:
	load_panel.visible = false
	options.visible = false
	if new_game != null:
		new_game.visible = false
	menu.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if new_game != null and new_game.visible and new_game.handle_escape():
			return
		if not menu.visible:
			if options.visible:
				options.close()
			else:
				_back_to_menu()
