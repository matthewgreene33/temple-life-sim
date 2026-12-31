extends PanelContainer
## The people you know (M): find somebody by name, read what you know of them and how you know it,
## and see where you last saw them. It also opens over a talk, where it can start a question.
## It shows only what your character knows (UnitSheet.known_tabs), and reading it takes no time.

const Style = preload("res://scripts/ui/ui_style.gd")
const UnitSheet = preload("res://scripts/ui/unit_sheet.gd")

var sim
var ui
var chosen := -1
var _title: Label
var _search: LineEdit
var _list: VBoxContainer
var _page: RichTextLabel
var _go: Button
var _ask: Button


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Style.INK, 1.0)
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	add_theme_stylebox_override("panel", sb)
	z_index = 1001   # over an open talk
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 8)
	add_child(all)
	var head := HBoxContainer.new()
	all.add_child(head)
	_title = Style.label("People you know (Esc to close)", 18, Style.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Style.button("X", false)
	close.pressed.connect(toggle)
	head.add_child(close)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	all.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	cols.add_child(left)
	_search = LineEdit.new()
	_search.placeholder_text = "Find a name, rank or room"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t): _fill_list())
	left.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_page = Style.rich(func(meta): if str(meta).is_valid_int(): show_person(int(str(meta))))
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_page)
	var foot := HBoxContainer.new()
	right.add_child(foot)
	_go = Style.button("Go there", false)
	_go.pressed.connect(_walk)
	foot.add_child(_go)
	_ask = Style.button("Ask about them", false)
	_ask.pressed.connect(_ask_about)
	foot.add_child(_ask)
	visible = false


func toggle() -> void:
	if visible:
		visible = false
	else:
		open(chosen)


func open(id := -1) -> void:
	var size_now := Vector2(minf(860.0, get_viewport_rect().size.x - 40.0), minf(600.0, get_viewport_rect().size.y - 40.0))
	custom_minimum_size = size_now
	size = size_now
	position = (get_viewport_rect().size - size_now) * 0.5
	visible = true
	move_to_front()
	_search.text = ""
	var list := people()
	if id < 0 and not list.is_empty():
		id = list[0].id
	show_person(id)
	_search.grab_focus()


## Everybody whose name you know, those you have heard something about first.
func people(words := "") -> Array:
	var k = sim.mode.knowledge
	var out: Array = sim.cast.filter(func(d): return not sim.mode.is_player(d) and k.knows_name(d) and _fits(d, words.strip_edges().to_lower()))
	out.sort_custom(func(a, b):
		var x := heard_about(a)
		var y := heard_about(b)
		return x > y if x != y else a.short_name() < b.short_name())
	return out


func _fits(d, words: String) -> bool:
	return words == "" or words in ("%s %s %s" % [d.full_title(), d.rank, _where(d)]).to_lower()


func heard_about(d) -> int:
	return sim.conversations.facts.known(sim.mode.player).filter(func(c): return int(c.who) == d.id).size()


## Where you last saw them. Never where they really are, unless you can see them now.
func _where(d) -> String:
	if sim.mode.knowledge.can_see_person(d):
		return "here"
	var room: String = sim.mode.knowledge.record(d.id).last_room
	return sim.map.room_name(room) if room != "" else "not seen yet"


func _fill_list() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for d in people(_search.text):
		var n := heard_about(d)
		var b := Style.button("%s%s\n%s" % [d.short_name(), "  (%d heard)" % n if n > 0 else "", _where(d)], false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = d.id == chosen
		b.pressed.connect(show_person.bind(d.id))
		_list.add_child(b)
	if _list.get_child_count() == 0:
		_list.add_child(Style.label("Nobody you know by that name.", 13))


func show_person(id: int) -> void:
	chosen = id
	_fill_list()
	var d = sim.by_id.get(id)
	var talking: bool = not sim.conversations.active.is_empty()
	_go.visible = d != null and not talking
	_ask.visible = d != null and talking and not sim.conversations.is_discipline() and not sim.conversations.active.get("over", false)
	if d == null:
		_page.text = "You have not met anybody yet."
		return
	_go.text = "Walk to them" if sim.mode.knowledge.can_see_person(d) else "Go where you last saw them"
	_go.disabled = _where(d) == "not seen yet"
	var pages: Array = UnitSheet.known_tabs(ui.inspect, d)
	# What you know, and from whom, comes first: it is what a talk needs.
	pages.sort_custom(func(a, b): return a[0] == "Thoughts" and b[0] != "Thoughts")
	_page.text = "[b]%s[/b]  %s\n" % [d.full_title(), d.rank] + UnitSheet.joined(pages.map(func(t): return ["What you know" if t[0] == "Thoughts" else t[0], t[1]]))


func _walk() -> void:
	visible = false
	sim.mode.go_to_person(chosen)


func _ask_about() -> void:
	visible = false
	sim.mode.ask_in_talk(chosen)
