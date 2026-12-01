extends PanelContainer
## The notice board (systems-map.md §25b): read it, post on it, and keep a journal of events
## with a reminder chime an hour before.
##
##   Board    every pinned notice, plus today's events (and duels set for later) with "Remind me".
##   Post     an invitation to tea, a LOST notice, a CHALLENGE, or a free notice. In play mode you
##            have to be standing at the board, because it's a physical object.
##   Journal  the events you've read about, with their reminders.

const Style = preload("res://scripts/ui/ui_style.gd")
const PlayMode = preload("res://scripts/watch/play_mode.gd")

var sim
var ui
var tab := "board"
var tab_buttons := {}
var board_box: VBoxContainer
var post_box: VBoxContainer
var journal_box: VBoxContainer
var notices_text: RichTextLabel
var upcoming_list: VBoxContainer
var journal_list: VBoxContainer
var _seen_version := -1
var _list_stamp := ""

# post form
var kind_pick: OptionButton
var who_pick: OptionButton
var item_pick: OptionButton
var time_pick: OptionButton
var place_pick: OptionButton
var title_edit: LineEdit
var text_edit: TextEdit
var reward_spin: SpinBox
var post_status: Label
var post_button: Button
var _who_ids: Array = []
var _times: Array = []


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.30, 0.20, 0.11, 0.97)
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -360
	offset_right = 360
	offset_top = -320
	offset_bottom = 320
	var v := VBoxContainer.new()
	add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var title := Style.label("The Notice Board", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title)
	for t in [["board", "Board"], ["post", "Post a notice"], ["journal", "Journal"]]:
		var b := Style.button(t[1], true)
		b.pressed.connect(open.bind(t[0]))
		h.add_child(b)
		tab_buttons[t[0]] = b
	var close := Style.button("Close", false)
	close.pressed.connect(func(): visible = false)
	h.add_child(close)

	board_box = VBoxContainer.new()
	board_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(board_box)
	var paper := Style.panel(Style.PAPER)
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_box.add_child(paper)
	notices_text = Style.rich()
	notices_text.add_theme_color_override("default_color", Style.PAPER_INK)
	paper.add_child(notices_text)
	board_box.add_child(Style.label("Coming up (remind me an hour before):", 14))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 150)
	board_box.add_child(scroll)
	upcoming_list = VBoxContainer.new()
	upcoming_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(upcoming_list)

	post_box = VBoxContainer.new()
	post_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(post_box)
	_build_post_form()

	journal_box = VBoxContainer.new()
	journal_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(journal_box)
	journal_box.add_child(Style.label("Your journal: events you've read about. A chime sounds an hour before any you mark.", 13))
	var js := ScrollContainer.new()
	js.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal_box.add_child(js)
	journal_list = VBoxContainer.new()
	journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	js.add_child(journal_list)
	visible = false


func _row(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Style.label(text, 13)
	l.custom_minimum_size = Vector2(120, 0)
	h.add_child(l)
	return h


func _build_post_form() -> void:
	post_box.add_child(Style.label("Write a notice in your best temple style. Everyone who reads the board will see it.", 13))
	var r := _row("Kind of notice")
	kind_pick = OptionButton.new()
	for k in ["Invitation to tea", "LOST item", "CHALLENGE to a duel", "Free notice"]:
		kind_pick.add_item(k)
	kind_pick.item_selected.connect(func(_i): _update_form())
	r.add_child(kind_pick)
	post_box.add_child(r)

	r = _row("Who")
	r.name = "WhoRow"
	who_pick = OptionButton.new()
	r.add_child(who_pick)
	post_box.add_child(r)

	r = _row("Which item")
	r.name = "ItemRow"
	item_pick = OptionButton.new()
	r.add_child(item_pick)
	reward_spin = SpinBox.new()
	reward_spin.min_value = 0
	reward_spin.max_value = 100
	reward_spin.value = 10
	reward_spin.suffix = "coin reward"
	r.add_child(reward_spin)
	post_box.add_child(r)

	r = _row("When")
	r.name = "TimeRow"
	time_pick = OptionButton.new()
	r.add_child(time_pick)
	place_pick = OptionButton.new()
	for p in PlayMode.TEA_PLACES:
		place_pick.add_item("at " + p["name"])
	r.add_child(place_pick)
	post_box.add_child(r)

	r = _row("Title")
	r.name = "TitleRow"
	title_edit = LineEdit.new()
	title_edit.placeholder_text = "NOTICE"
	title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(title_edit)
	post_box.add_child(r)

	text_edit = TextEdit.new()
	text_edit.name = "Body"
	text_edit.placeholder_text = "Write here. Example: Who is borrow my good broom, please to return. It is know your face."
	text_edit.custom_minimum_size = Vector2(0, 140)
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	post_box.add_child(text_edit)

	post_button = Style.button("Pin it to the board", false)
	post_button.pressed.connect(_post)
	post_box.add_child(post_button)
	post_status = Style.label("", 13, Color(1, 0.85, 0.6))
	post_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	post_box.add_child(post_status)


func _update_form() -> void:
	var k := kind_pick.selected
	post_box.get_node("WhoRow").visible = k == 2
	post_box.get_node("ItemRow").visible = k == 1
	post_box.get_node("TimeRow").visible = k == 0
	post_box.get_node("TitleRow").visible = k == 3
	text_edit.visible = k == 3
	var me = sim.mode.player
	who_pick.clear()
	_who_ids.clear()
	for d in sim.cast:
		if d == me or d.role == "prior":
			continue
		var nm: String = d.short_name() if (sim.mode.watch or sim.mode.knowledge.knows_name(d)) else "(someone whose name you don't know)"
		if nm.begins_with("("):
			continue
		who_pick.add_item(nm)
		_who_ids.append(d.id)
	item_pick.clear()
	for it in me.items:
		item_pick.add_item("%s (%s)" % [it["name"], it["mark"]])
	time_pick.clear()
	_times.clear()
	var m: float = sim.minute_of_day()
	for t in [780.0, 840.0, 900.0, 960.0, 1110.0, 1170.0, 1215.0]:
		if t > m + 20.0:
			time_pick.add_item(sim.fmt_time(t))
			_times.append(t)
	var can: bool = sim.mode.can_post_here()
	post_button.disabled = not can
	if not can:
		post_status.text = "Walk to the notice board in the courtyard to pin something up."
	elif k == 0 and _times.is_empty():
		post_status.text = "Too late for tea today. Try tomorrow."
	elif k == 2 and _who_ids.is_empty():
		post_status.text = "You don't know anyone's name well enough to challenge them yet."
	else:
		post_status.text = ""


func _post() -> void:
	var mode = sim.mode
	if not mode.can_post_here():
		_update_form()
		return
	match kind_pick.selected:
		0:
			if _times.is_empty() or time_pick.selected < 0:
				return
			if mode.post_tea(_times[time_pick.selected], place_pick.selected):
				post_status.text = "Pinned. Now hope somebody comes."
		1:
			if item_pick.selected < 0:
				return
			mode.post_lost(mode.player.items[item_pick.selected], int(reward_spin.value))
			post_status.text = "Pinned. The whole temple will know you lost it."
		2:
			if who_pick.selected < 0:
				return
			mode.post_challenge(sim.by_id[_who_ids[who_pick.selected]])
			post_status.text = "Challenge made. Check the feed to see if they accept. Duels are at the Hour of the Monkey."
		3:
			if text_edit.text.strip_edges() == "":
				post_status.text = "A blank notice is very Zen, but nobody will read it."
				return
			mode.post_free(title_edit.text.strip_edges(), text_edit.text.strip_edges())
			text_edit.text = ""
			title_edit.text = ""
			post_status.text = "Pinned."
	_seen_version = -1


# ---------------------------------------------------------------- opening and refreshing

func open(which: String) -> void:
	tab = which
	visible = true
	if which == "board" and not sim.mode.watch:
		sim.read_board(sim.mode.player)
	if which == "post":
		_update_form()
	_seen_version = -1
	_list_stamp = ""
	refresh()


func toggle(which: String) -> void:
	if visible and tab == which:
		visible = false
	else:
		open(which)


func refresh() -> void:
	for k in tab_buttons.keys():
		tab_buttons[k].set_pressed_no_signal(k == tab)
	board_box.visible = tab == "board"
	post_box.visible = tab == "post"
	journal_box.visible = tab == "journal"
	if tab == "board":
		if _seen_version != sim.notices_version:
			_seen_version = sim.notices_version
			_fill_notices()
		var ups: Array = sim.mode.upcoming_events()
		sim.mode.note_read(ups)
		_fill_events(upcoming_list, ups)
	elif tab == "journal":
		var all: Array = sim.mode.journal.values()
		all.sort_custom(func(a, b): return float(a["day"]) * 1440.0 + float(a["start"]) < float(b["day"]) * 1440.0 + float(b["start"]))
		_fill_events(journal_list, all)


func _fill_notices() -> void:
	var s := ""
	if sim.notices.is_empty():
		s = "(The board is empty. The Prior has not been yet.)"
	for i in range(sim.notices.size() - 1, -1, -1):
		var n: Dictionary = sim.notices[i]
		s += "[b]%s[/b]   [i]posted by %s[/i]\n%s\n\n" % [n["title"], n["by"], n["text"]]
	notices_text.text = s


func _fill_events(box: VBoxContainer, events: Array) -> void:
	var stamp := ""
	for e in events:
		stamp += "%s|%s;" % [e["key"], sim.mode.has_reminder(e["key"])]
	stamp += str(box.get_instance_id())
	if stamp == _list_stamp:
		return
	_list_stamp = stamp
	for c in box.get_children():
		c.queue_free()
	if events.is_empty():
		box.add_child(Style.label("Nothing yet.", 13))
		return
	for e in events:
		var h := HBoxContainer.new()
		var when := "Day %d, %s" % [int(e["day"]), sim.fmt_time(float(e["start"]))]
		var l := Style.label("%s  ·  %s%s" % [when, e["name"], "  ·  " + String(e["where"]) if String(e.get("where", "")) != "" else ""], 13)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
		var on: bool = sim.mode.has_reminder(e["key"])
		var b := Style.button("Reminder set" if on else "Remind me", true)
		b.set_pressed_no_signal(on)
		b.pressed.connect(func():
			sim.mode.toggle_reminder(e)
			_list_stamp = ""
			refresh())
		h.add_child(b)
		box.add_child(h)
