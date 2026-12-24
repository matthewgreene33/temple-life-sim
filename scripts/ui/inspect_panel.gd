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
const SwordArt = preload("res://scripts/items/sword_art.gd")
const Why = preload("res://scripts/why/why.gd")

var sim
var ui
var portrait
var name_label: Label
var sub_label: Label
var body: RichTextLabel
var follow_button: Button
var seeing_button: CheckButton
var tabs: TabBar
var tab_index := 0        # remembered between people, like Dwarf Fortress's unit sheet
var _tab_texts: Array = []
var _shown_id := -1
var why_pages: Array = []   # the Why Scroll: the pages followed, newest last (All-seeing only)
var _why_for := -1
var _why_title := ""   # the page the scroll was opened from, when nobody is selected
var _sword_portrait: AcceptDialog
var _sword_preview: Control
var _sword_spec: Dictionary = {}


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
	body = Style.rich(_on_meta_clicked)
	v.add_child(body)
	visible = false


func _on_meta_clicked(meta) -> void:
	var link := str(meta)
	if link.begins_with("why:"):
		open_why(link)
		return
	why_pages.clear()
	if not link.begins_with("sword:"):
		ui.on_meta_clicked(meta)
		return
	if not is_instance_valid(sim.selected):
		return
	for sword in sim.gear.carried_legendary_swords(sim.selected):
		if int(sword["uid"]) == int(link.substr(6)):
			_show_sword_portrait(sword)
			return


## Follows a link into the Why Scroll, or steps back.
func open_why(link: String) -> void:
	if link == "why:back":
		why_pages.pop_back()
		if why_pages.is_empty():
			_show_tab_again()
	else:
		why_pages.append(link)
		_why_for = sim.selected.id if sim.selected != null else -1
		_why_title = str(sim.info.get("title", ""))
		body.text = ""
	refresh()


func _show_tab_again() -> void:
	body.text = ""
	body.scroll_to_line(0)


## True while the panel is showing a page of the scroll instead of the tabs.
func _showing_why(d) -> bool:
	if why_pages.is_empty():
		return false
	if not sim.all_seeing or (d.id if d != null else -1) != _why_for or d == null and str(sim.info.get("title", "")) != _why_title:
		why_pages.clear()
		return false
	var page: Dictionary = Why.page(sim, why_pages.back())
	if page.is_empty():
		why_pages.clear()
		return false
	_plain("[url=why:back][color=#d8b060]< Back[/color][/url]\n\n[b]%s[/b]\n\n%s" % [page.title, page.text])
	return true


func _show_sword_portrait(sword: Dictionary) -> void:
	if _sword_portrait == null:
		_sword_portrait = AcceptDialog.new()
		_sword_portrait.ok_button_text = "Close"
		_sword_preview = Control.new()
		_sword_preview.custom_minimum_size = Vector2(420, 174)
		_sword_preview.draw.connect(_draw_sword_portrait)
		_sword_portrait.add_child(_sword_preview)
		add_child(_sword_portrait)
	_sword_spec = sword["spec"]
	_sword_portrait.title = str(sword["name"])
	_sword_preview.queue_redraw()
	_sword_portrait.popup_centered()


func _draw_sword_portrait() -> void:
	var preview := _sword_preview
	var sz := preview.size
	var grip := SwordArt.grip_len(_sword_spec)
	var blade := SwordArt.blade_len(_sword_spec)
	var px := minf(16.0, (sz.x - 32.0) / (grip + blade + 2.0))
	var left := 16.0 + px * (grip + 0.5)
	preview.draw_rect(Rect2(Vector2.ZERO, sz), Style.PAPER)
	preview.draw_string(ThemeDB.fallback_font, Vector2(10, 20), "Drawn", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.PAPER_INK)
	SwordArt.draw_sword(preview, _sword_spec, Vector2(left, sz.y * 0.31), 0.0, px, 0.0)
	preview.draw_string(ThemeDB.fallback_font, Vector2(10, sz.y * 0.60), "In its scabbard", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.PAPER_INK)
	var mouth := Vector2(left, sz.y * 0.79)
	SwordArt.draw_sheathed(preview, _sword_spec, mouth, mouth + Vector2((blade + 0.8) * px, 0), 0.0)


func refresh() -> void:
	var d = sim.selected
	if d != null and not is_instance_valid(d):
		d = null
	if d == null and sim.selected_tile.x < 0 and sim.info.is_empty():
		visible = false
		return
	visible = true
	if d == null and not sim.info.is_empty():
		portrait.visible = false
		follow_button.visible = false
		seeing_button.visible = false
		name_label.text = sim.info["title"]
		sub_label.text = sim.info["sub"]
		if not _showing_why(null):
			_plain(sim.info["body"])
		return
	follow_button.set_pressed_no_signal(sim.follow)
	seeing_button.visible = sim.mode.watch
	seeing_button.set_pressed_no_signal(sim.all_seeing)
	if not sim.mode.watch:
		why_pages.clear()
	if d == null:
		portrait.visible = false
		follow_button.visible = false
		name_label.text = sim.tile_title(sim.selected_tile)
		sub_label.text = sim.tile_subtitle(sim.selected_tile)
		if not _showing_why(null):
			_plain(sim.describe_tile(sim.selected_tile))
		return
	portrait.visible = true
	follow_button.visible = true
	var mode = sim.mode
	if mode.watch:
		portrait.set_subject(d)
		name_label.text = d.full_title()
		sub_label.text = "%s, %d · %s" % [d.rank, d.age, d.hall]
		if not _showing_why(d):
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
