extends PanelContainer
## Click-to-inspect (systems-map.md §24c), with a portrait slot and knowledge-limited text.
##
##   Watch mode: main.describe() (the fair view, or everything with All-seeing on).
##   Play mode:  only what your character knows (§24d), built from knowledge.gd:
##               names you've learned, traits you've noticed, how they treat you, rumours.
##   Yourself:   you know your own heart, so your sheet is complete.

const Style = preload("res://scripts/ui/ui_style.gd")
const PortraitSlot = preload("res://scripts/ui/portrait_slot.gd")
const Knowledge = preload("res://scripts/watch/knowledge.gd")
const UnitSheet = preload("res://scripts/ui/unit_sheet.gd")
const SwordSpirit = preload("res://scripts/items/sword_spirit.gd")

var sim
var ui
var portrait
var name_label: Label
var sub_label: Label
var body: RichTextLabel
var follow_button: Button
var seeing_button: CheckButton
var back_button: Button
var tabs: TabBar
var tab_index := 0        # remembered between people, like Dwarf Fortress's unit sheet
var _tab_texts: Array = []
var _showing_sword := false


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Style.INK
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 10
	offset_right = 550
	offset_top = -540
	offset_bottom = -40
	var v := VBoxContainer.new()
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	portrait = PortraitSlot.new()
	portrait.clip_contents = true
	head.add_child(portrait)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	name_label = Style.label("", 17)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(name_label)
	sub_label = Style.label("", 12, Color(0.85, 0.8, 0.7))
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(sub_label)
	var buttons := HBoxContainer.new()
	names.add_child(buttons)
	follow_button = Style.button("Follow (F)", true)
	follow_button.toggled.connect(func(on): sim.follow = on and sim.selected != null)
	buttons.add_child(follow_button)
	seeing_button = Style.check("All-seeing")
	seeing_button.toggled.connect(func(on): sim.set_all_seeing(on))
	buttons.add_child(seeing_button)
	back_button = Style.button("Back", false)
	back_button.pressed.connect(func():
		clear_sword()
		refresh())
	buttons.add_child(back_button)
	var close := Style.button("X", false)
	close.pressed.connect(func(): sim.select(null))
	buttons.add_child(close)
	tabs = TabBar.new()
	tabs.focus_mode = Control.FOCUS_NONE
	tabs.clip_tabs = false
	tabs.add_theme_font_size_override("font_size", 13)
	for n in UnitSheet.TAB_NAMES:
		tabs.add_tab(n)
	tabs.tab_changed.connect(_on_tab)
	v.add_child(tabs)
	body = Style.rich(func(meta): ui.on_meta_clicked(meta))
	v.add_child(body)
	visible = false


func refresh() -> void:
	var d = sim.selected
	if d != null and not is_instance_valid(d):
		d = null
	if d == null and sim.selected_tile.x < 0 and sim.info.is_empty():
		visible = false
		return
	visible = true
	_showing_sword = _showing_sword and d != null and d.blade != null
	back_button.visible = _showing_sword
	if back_button.visible:
		follow_button.visible = false
		seeing_button.visible = sim.mode.watch
		seeing_button.set_pressed_no_signal(sim.all_seeing)
		_show_sword(d.blade)
		return
	if d == null and not sim.info.is_empty():
		portrait.visible = false
		follow_button.visible = false
		seeing_button.visible = false
		name_label.text = sim.info["title"]
		sub_label.text = sim.info["sub"]
		_plain(sim.info["body"])
		return
	follow_button.set_pressed_no_signal(sim.follow)
	seeing_button.visible = sim.mode.watch
	seeing_button.set_pressed_no_signal(sim.all_seeing)
	if d == null:
		portrait.visible = false
		follow_button.visible = false
		name_label.text = "Looking at the ground"
		sub_label.text = ""
		_plain(sim.describe_tile(sim.selected_tile))
		return
	portrait.visible = true
	follow_button.visible = true
	var mode = sim.mode
	if mode.watch:
		portrait.set_subject(d)
		name_label.text = d.full_title()
		sub_label.text = "%s, %d · %s" % [d.rank, d.age, d.hall]
		_sheet(UnitSheet.tabs(sim, d, sim.all_seeing))
	elif mode.is_player(d):
		portrait.set_subject(d)
		name_label.text = "%s (you)" % d.full_title()
		sub_label.text = "%s, %d · %s" % [d.rank, d.age, d.hall]
		# You know your own heart: the full sheet.
		var was: bool = sim.all_seeing
		sim.all_seeing = true
		_sheet(UnitSheet.tabs(sim, d, true))
		sim.all_seeing = was
	else:
		var k = mode.knowledge
		var known: bool = k.knows_name(d)
		portrait.set_subject(d, not k.can_see_person(d) and not known)
		name_label.text = d.full_title() if known else "Someone you haven't met"
		sub_label.text = "%s · %s" % [d.rank, d.hall] if known else d.rank
		_sheet(UnitSheet.known_tabs(self, d))
	portrait.queue_redraw()


func open_sword(carrier_id: int) -> void:
	var d = sim.selected
	if not is_instance_valid(d) or d.id != carrier_id or d.blade == null:
		return
	portrait.set_sword(d.sword_look())
	_showing_sword = true
	refresh()
	body.scroll_to_line(0)


func clear_sword() -> void:
	_showing_sword = false


func _show_sword(blade: Dictionary) -> void:
	portrait.visible = true
	name_label.text = str(blade["name"])
	sub_label.text = "Legendary blade"
	var text := str(blade.get("desc", ""))
	if sim.all_seeing:
		text += "\n\n[b]History[/b]\n" + _sword_history(blade)
	_plain(text)


func _sword_history(blade: Dictionary) -> String:
	var item = blade.get("item")
	var data = blade.get("data")
	if data == null and item != null:
		data = item.blade
	var lineage := PackedStringArray()
	if data != null:
		for event in data.lineage:
			lineage.append(str(event["text"]))
		if lineage.is_empty() and not data.legend_true.is_empty():
			lineage.append(data.legend_true)
	var events := lineage.duplicate()
	var spirit := SwordSpirit.spirit_text(data)
	if not spirit.is_empty():
		events.append(spirit)
	if item != null:
		for event in item.history:
			var text: String = event["text"]
			var season: int = event["season"]
			var day: int = event["day"]
			if season < 0 and lineage.has(text): # the item also stores a copy of the generated lineage
				continue
			if season >= 0:
				var date := "Season %d" % season
				if day > 0:
					date += ", day %d" % day
				text = "%s — %s" % [date, text]
			events.append(text)
	return "No history recorded." if events.is_empty() else "\n\n".join(events).replace("[", "[lb]")


## Shows a person's sheet as tabs, keeping the tab you were on.
func _sheet(tab_list: Array) -> void:
	_tab_texts = tab_list
	tabs.visible = true
	for i in tab_list.size():
		var empty: bool = String(tab_list[i][1]).strip_edges() == ""
		tabs.set_tab_disabled(i, empty)
	if tabs.is_tab_disabled(tab_index):
		tab_index = 0
	if tabs.current_tab != tab_index:
		tabs.set_block_signals(true)
		tabs.current_tab = tab_index
		tabs.set_block_signals(false)
	_show_tab()


func _plain(text: String) -> void:
	tabs.visible = false
	_tab_texts = []
	if body.text != text:
		body.text = text


func _show_tab() -> void:
	if tab_index >= _tab_texts.size():
		return
	var text: String = _tab_texts[tab_index][1]
	if body.text != text:   # refresh runs 5 times a second: don't reset the scroll for nothing
		body.text = text


func _on_tab(i: int) -> void:
	tab_index = i
	_show_tab()


## Opens a tab by name (the right-click menu uses this: "Inspect: relationships"...).
func open_tab(tab_name: String) -> void:
	var i: int = UnitSheet.TAB_NAMES.find(tab_name)
	if i >= 0:
		tab_index = i
		if tabs.current_tab != i and not tabs.is_tab_disabled(i):
			tabs.current_tab = i
		_show_tab()


## The inspect text in play mode, as one string: only what the player's character could know.
func describe_known(d) -> String:
	return UnitSheet.joined(UnitSheet.known_tabs(self, d))


func _visible_mood(d) -> String:
	if d.is_down():
		return "down on the ground"
	if d.asleep:
		return "asleep"
	if d.mood > 0.4:
		return "cheerful"
	if d.mood > 0.1:
		return "content"
	if d.mood > -0.1:
		return "calm"
	if d.mood > -0.4:
		return "a bit low"
	return "miserable"


func _ago(t: float) -> String:
	if t < 0.0:
		return "a while ago"
	var mins := int(sim.total_minutes - t)
	if mins < 5:
		return "just now"
	if mins < 60:
		return "%d minutes ago" % mins
	return "%d hours ago" % (mins / 60)
