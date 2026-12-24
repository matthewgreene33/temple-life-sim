extends CanvasLayer
## The interface (systems-map.md §24, §25): clock, watch/speed bar, event feed, inspect panel,
## notice board, toasts and the "held breath" pause filter. Built in code so the scene stays tiny.
## Larger pieces live in scripts/ui/; this file wires them together and keeps the API that
## main.gd calls: refresh(), append_feed(), rebuild_feed(), toggle_board(), close_board().

const ClockHud = preload("res://scripts/ui/clock_hud.gd")
const InspectPanel = preload("res://scripts/ui/inspect_panel.gd")
const NoticeBoardPanel = preload("res://scripts/ui/notice_board_panel.gd")
const HeldBreath = preload("res://scripts/ui/held_breath.gd")
const KungfuPanel = preload("res://scripts/ui/kungfu_panel.gd")
const PeoplePanel = preload("res://scripts/ui/people_panel.gd")
const InventoryPanel = preload("res://scripts/ui/inventory_panel.gd")
const Style = preload("res://scripts/ui/ui_style.gd")
const AlertStack = preload("res://scripts/ui/alert_stack.gd")
const Settings = preload("res://scripts/ui/title/settings.gd")

const SPEED_LABELS := ["Pause", "1x", "2x", "4x", "8x", "16x", "32x"]

var sim

var clock: Control
var speed_buttons: Array = []
var skip_button: Button
var mode_button: Button
var seeing_button: CheckButton
var director_button: CheckButton
var highlights_only: CheckButton
var feed_text: RichTextLabel
var inspect
var board
var inventory
var kungfu
var people
var alerts                 # scripts/ui/alert_stack.gd: fires, raids, someone Down... click to look
var held_breath
var hint_label: Label
var toast_box: VBoxContainer
var caption_label: Label
var _caption_left := 0.0


func _ready() -> void:
	layer = 2
	held_breath = HeldBreath.new()
	add_child(held_breath)
	_build_top_bar()
	_build_feed()
	inspect = InspectPanel.new()
	inspect.sim = sim
	inspect.ui = self
	add_child(inspect)
	board = NoticeBoardPanel.new()
	board.sim = sim
	board.ui = self
	add_child(board)
	inventory = InventoryPanel.new()
	inventory.sim = sim
	inventory.ui = self
	add_child(inventory)
	kungfu = KungfuPanel.new()
	kungfu.sim = sim
	kungfu.ui = self
	add_child(kungfu)
	people = PeoplePanel.new()
	people.sim = sim
	people.ui = self
	add_child(people)
	alerts = AlertStack.new()
	alerts.sim = sim
	add_child(alerts)
	_build_hint_and_toasts()
	_build_help()


func _build_top_bar() -> void:
	var p := Style.panel()
	p.position = Vector2(10, 10)
	add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	clock = ClockHud.new()
	clock.sim = sim
	v.add_child(clock)
	var h := HBoxContainer.new()
	v.add_child(h)
	for i in SPEED_LABELS.size():
		var b := Style.button(SPEED_LABELS[i], true)
		b.pressed.connect(func(): sim.set_speed(i))
		h.add_child(b)
		speed_buttons.append(b)
	skip_button = Style.button(">> Next event (.)", true)
	skip_button.pressed.connect(func(): sim.mode.skip_to_next_event())
	h.add_child(skip_button)
	var h2 := HBoxContainer.new()
	v.add_child(h2)
	mode_button = Style.button("", false)
	mode_button.pressed.connect(func(): sim.mode.set_watch(not sim.mode.watch))
	h2.add_child(mode_button)
	seeing_button = Style.check("All-seeing (Tab)")
	seeing_button.toggled.connect(func(on): sim.set_all_seeing(on))
	h2.add_child(seeing_button)
	director_button = Style.check("Auto-director (G)")
	director_button.toggled.connect(func(_on): sim.mode.toggle_director())
	h2.add_child(director_button)
	var board_btn := Style.button("Board (N)", false)
	board_btn.pressed.connect(toggle_board)
	h2.add_child(board_btn)
	var journal_btn := Style.button("Journal (J)", false)
	journal_btn.pressed.connect(toggle_journal)
	h2.add_child(journal_btn)
	var temple_btn := Style.button("Temple (T)", false)
	temple_btn.pressed.connect(func(): sim.show_temple_info())
	h2.add_child(temple_btn)
	var focus_btn := Style.button("Focus (I)", false)
	focus_btn.pressed.connect(func(): sim.visit_focus())
	h2.add_child(focus_btn)
	var new_btn := Style.button("New Season (R)", false)
	new_btn.pressed.connect(func(): sim.new_season())
	h2.add_child(new_btn)


func _build_feed() -> void:
	var p := Style.panel()
	p.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	p.offset_left = -440
	p.offset_right = -10
	p.offset_top = 10
	p.offset_bottom = -10
	add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var title := Label.new()
	title.text = "What is happening at the temple"
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title)
	highlights_only = Style.check("Highlights")
	highlights_only.toggled.connect(func(_on): rebuild_feed())
	h.add_child(highlights_only)
	var results := OptionButton.new()
	results.focus_mode = Control.FOCUS_NONE
	for t in ["Talk results: off", "Talk results: mine", "Talk results: everyone"]:
		results.add_item(t)
	results.select(Settings.talk_results)
	results.tooltip_text = "After a conversation, show how it changed what each person feels and knows."
	results.item_selected.connect(func(i: int):
		Settings.talk_results = i
		Settings.save_settings()
		rebuild_feed())
	var sub := Label.new()
	sub.text = "Click a name to follow them, >> to look where it happened."
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	v.add_child(sub)
	v.add_child(results)
	feed_text = Style.rich(on_meta_clicked)
	feed_text.scroll_following = true
	v.add_child(feed_text)


func _build_hint_and_toasts() -> void:
	hint_label = Label.new()
	hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.offset_left = -300
	hint_label.offset_right = 300
	hint_label.offset_top = -78
	hint_label.offset_bottom = -50
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.add_theme_color_override("font_color", Color(1, 0.88, 0.55))
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hint_label.add_theme_constant_override("outline_size", 5)
	add_child(hint_label)

	caption_label = Label.new()
	caption_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	caption_label.offset_left = -320
	caption_label.offset_right = 320
	caption_label.offset_top = 14
	caption_label.offset_bottom = 40
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.add_theme_font_size_override("font_size", 16)
	caption_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	caption_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	caption_label.add_theme_constant_override("outline_size", 5)
	add_child(caption_label)

	toast_box = VBoxContainer.new()
	toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_box.offset_left = -260
	toast_box.offset_right = 260
	toast_box.offset_top = 48
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)


func _build_help() -> void:
	var l := Label.new()
	l.name = "Help"
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	l.offset_left = 14
	l.offset_top = -30
	l.offset_bottom = -8
	add_child(l)


func _help_text() -> String:
	if not sim.mode.escort_route.is_empty():
		return "ON ESCORT   P: fast-forward or pause   WASD/right-drag: pan   N: notice board"
	if sim.mode.escort_needs_replacement:
		return "WATCHING   Right-click a disciple to take control   WASD/right-drag: pan   Space: pause"
	if sim.mode.watch:
		return "WATCHING   WASD/right-drag: pan   Wheel: zoom   Click: inspect   F: follow   G: auto-director   .: next event   Space: pause   1-6: speed   Tab: all-seeing   P: play"
	return "PLAYING   WASD: walk   Right-click: act   E: inventory   U: kung fu   X: look at yourself   M: people   C: camera to you   Space: pause (then WASD pans)   Click: inspect   1-4: speed   N: board   J: journal   P: watch   F2: bug note"


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if sim == null or sim.mode == null:
		return
	held_breath.visible = sim.speed_index == 0 and not sim.mode.skipping
	hint_label.text = sim.mode.interact_hint()
	if _caption_left > 0.0:
		_caption_left -= delta
		if _caption_left <= 0.0:
			caption_label.text = ""
	for t in toast_box.get_children():
		var left: float = float(t.get_meta("left", 0.0)) - delta
		t.set_meta("left", left)
		t.modulate.a = clampf(left, 0.0, 1.0)
		if left <= 0.0:
			t.queue_free()


func refresh() -> void:
	if clock == null or sim == null or sim.mode == null:
		return
	clock.queue_redraw()
	clock.refresh()
	var watching: bool = sim.mode.watch
	var cap: int = sim.mode.max_speed_index()
	for i in speed_buttons.size():
		speed_buttons[i].set_pressed_no_signal(i == sim.speed_index and not sim.mode.skipping)
		speed_buttons[i].disabled = i > cap
	var escort_route: String = sim.mode.escort_route
	skip_button.visible = watching and escort_route.is_empty()
	skip_button.set_pressed_no_signal(sim.mode.skipping)
	if not escort_route.is_empty():
		mode_button.text = "%s · %s" % [escort_route, "Pause fast-forward" if sim.mode.skipping else "Fast-forward escort"]
	elif sim.mode.escort_needs_replacement:
		mode_button.text = "Choose another character to play"
	else:
		mode_button.text = "Watching: press P to play as %s" % sim.mode.player.given_name if watching else "Playing as %s: press P to watch" % sim.mode.player.short_name()
	seeing_button.disabled = not watching
	seeing_button.set_pressed_no_signal(sim.all_seeing)
	director_button.disabled = not watching
	director_button.set_pressed_no_signal(sim.mode.director.auto)
	get_node("Help").text = _help_text()
	inspect.refresh()
	if board.visible:
		board.refresh()


# ---------------------------------------------------------------- feed

func _feed_line(e: Dictionary) -> String:
	var jump := ""
	if e.get("where", Vector2i(-1, -1)) != Vector2i(-1, -1):
		jump = "[url=at:%d][color=#d8b060]>>[/color][/url] " % int(e.get("n", 0))
	var heard := "[color=#9a9a9a](heard)[/color] " if e.get("heard", false) else ""
	var why := ""
	if sim.all_seeing and sim.mode != null and sim.mode.watch and not e.get("then", {}).is_empty():
		why = "   [url=why:feed:%d][color=#d8b060]why?[/color][/url]" % int(e.get("n", 0))
	return jump + heard + String(e["text"]) + why


func _passes(e: Dictionary) -> bool:
	if e.has("talk"):
		return true
	if highlights_only != null and highlights_only.button_pressed and float(e.get("interest", 0.0)) < 0.5:
		return false
	return true


## main.log_event calls this with each entry it has decided the viewer may see.
func append_feed(e) -> void:
	if feed_text == null:
		return
	if e is String:
		feed_text.append_text(e + "\n")
		return
	if _passes(e):
		feed_text.append_text(_feed_line(e) + "\n")


func rebuild_feed() -> void:
	feed_text.clear()
	for e in sim.feed:
		if sim.mode.entry_visible(e) and _passes(e):
			feed_text.append_text(_feed_line(e) + "\n")


func on_meta_clicked(meta) -> void:
	var s := str(meta)
	if s.begins_with("why:feed:"):
		# The page needs somebody or something to hang from: the first person in the line.
		for e in sim.feed:
			if str(e.get("n", 0)) == s.get_slice(":", 2) and not e.get("then", {}).is_empty():
				sim.select(sim.by_id.get(e.then.keys()[0]))
				inspect.open_why(s)
		return
	if s.begins_with("watchfight:"):
		sim.combat_view.watch_offered()
		return
	if s.begins_with("at:"):
		var n := int(s.substr(3))
		for e in sim.feed:
			if int(e.get("n", -1)) == n:
				sim.mode.jump_camera_to(e["where"])
				return
		return
	var id := int(s)
	if sim.by_id.has(id):
		sim.select(sim.by_id[id])
		sim.follow = true
		sim.mode.detached = false


# ---------------------------------------------------------------- toasts and the director

func toast(text: String, secs := 5.0) -> void:
	if sim.replaying:
		return   # a loading Season replays quietly
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 14)
	r.text = "[center]" + text + "[/center]"
	r.meta_clicked.connect(on_meta_clicked)
	var p := Style.panel(Color(0.1, 0.07, 0.05, 0.92))
	p.add_child(r)
	p.set_meta("left", secs)
	toast_box.add_child(p)
	while toast_box.get_child_count() > 4:
		toast_box.get_child(0).free()


func director_highlight(entry: Dictionary, title: String, auto: bool) -> void:
	if auto:
		director_caption(title)
		return
	var ids: Array = entry.get("ids", [])
	var watch_link := ""
	if not ids.is_empty():
		watch_link = "   [url=%d][color=#d8b060]Watch[/color][/url]" % int(ids[0])
	elif entry.get("where", Vector2i(-1, -1)) != Vector2i(-1, -1):
		watch_link = "   [url=at:%d][color=#d8b060]Look[/color][/url]" % int(entry.get("n", 0))
	toast("[b]%s[/b]%s" % [title, watch_link], 6.0)


func director_caption(text: String) -> void:
	caption_label.text = text
	_caption_left = 5.0


# ---------------------------------------------------------------- notice board

func toggle_board() -> void:
	board.toggle("board")


func open_board() -> void:
	board.open("board")


func toggle_kungfu() -> void:
	kungfu.toggle()


func toggle_inventory() -> void:
	inventory.toggle()


func refresh_inventory() -> void:
	if inventory != null:
		inventory.refresh()


func toggle_journal() -> void:
	board.toggle("journal")


func close_board() -> void:
	board.visible = false


# ---------------------------------------------------------------- saving and loading (scripts/save/)

var _loading_shade: ColorRect
var _loading_label: Label
var _loading_bar: ProgressBar
var _continue: PanelContainer


## The "Returning to the Season..." card while a save replays.
func show_loading(text: String, frac: float) -> void:
	if _loading_shade == null:
		_loading_shade = ColorRect.new()
		_loading_shade.color = Color(0.05, 0.03, 0.02, 0.62)
		_loading_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_loading_shade.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_loading_shade)
		var panel := Style.panel(Color(0.08, 0.05, 0.04, 0.95))
		_loading_shade.add_child(panel)
		panel.set_anchors_preset(Control.PRESET_CENTER)
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		panel.custom_minimum_size = Vector2(460, 0)
		var v := VBoxContainer.new()
		panel.add_child(v)
		_loading_label = Style.label("", 17, Style.GOLD)
		_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_loading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_loading_label)
		_loading_bar = ProgressBar.new()
		_loading_bar.max_value = 1.0
		_loading_bar.show_percentage = true
		_loading_bar.custom_minimum_size = Vector2(0, 14)
		v.add_child(_loading_bar)
		var sub := Style.label("Replaying the Season to restore its state.", 12, Color(1, 1, 1, 0.6))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sub)
		var cancel := Style.button("Cancel and return to title", false)
		cancel.pressed.connect(sim.cancel_load)
		v.add_child(cancel)
	_loading_shade.visible = true
	_loading_label.text = text
	_loading_bar.value = frac


func hide_loading() -> void:
	if _loading_shade != null:
		_loading_shade.visible = false


## On launch, if a Season was saved: offer to carry on with it. The temple waits, paused.
func offer_continue(label: String) -> void:
	sim.set_speed(0)
	_continue = Style.panel(Color(0.08, 0.05, 0.04, 0.95))
	_continue.set_anchors_preset(Control.PRESET_CENTER)
	_continue.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_continue.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	_continue.add_child(v)
	var t := Style.label("A Season is waiting for you", 18, Style.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := Style.label(label, 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var go := Style.button("Continue that Season", false)
	go.pressed.connect(func():
		_continue.queue_free()
		sim.load_season())
	h.add_child(go)
	var fresh := Style.button("Start this new one", false)
	fresh.pressed.connect(func():
		_continue.queue_free()
		sim.set_speed(1))
	h.add_child(fresh)
	var hint := Style.label("(The save stays until a new dawn autosaves over it. Right-click > Season to load it later.)", 11, Color(1, 1, 1, 0.55))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	add_child(_continue)


## Escape closes the topmost popup. Returns true if something was closed.
func close_popups() -> bool:
	if people.visible:
		people.visible = false
		return true
	if kungfu.visible:
		kungfu.toggle()
		return true
	if inventory.visible:
		inventory.visible = false
		return true
	if board.visible:
		board.visible = false
		return true
	return false
