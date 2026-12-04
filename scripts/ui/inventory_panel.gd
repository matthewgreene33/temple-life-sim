extends PanelContainer
## The player's inventory (E): coins, what's in your hands, your scabbard, your sleeve pockets,
## belongings and loot. No bag: see scripts/items/gear.gd. You cannot dust without a broom in hand.

const Style = preload("res://scripts/ui/ui_style.gd")

var sim
var ui
var _box: VBoxContainer


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Style.INK
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(360, 0)
	offset_left = -180
	offset_right = 180
	offset_top = -150
	offset_bottom = 150
	_box = VBoxContainer.new()
	add_child(_box)
	visible = false


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


func refresh() -> void:
	if not visible or sim == null or sim.mode == null or sim.mode.player == null:
		return
	var p = sim.mode.player
	for c in _box.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	_box.add_child(head)
	var title := Style.label("Your things (E to close)", 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Style.button("X", false)
	close.pressed.connect(func(): visible = false)
	head.add_child(close)
	_box.add_child(Style.label("Coins: %d" % p.coins, 14))
	var g = sim.gear
	var h = g.hand_of(p)
	_box.add_child(Style.label("In your hands", 15, Color(0.9, 0.8, 0.5)))
	if h == null:
		_box.add_child(Style.label("  nothing. Brooms are in the cabinets in the woodshed.", 13, Color(1, 1, 1, 0.6)))
	else:
		_row("  %s" % h["name"], "Drop", func(): g.drop(p, "hand"))
	var sc = g.scabbard_of(p)
	if sc != null:
		_box.add_child(Style.label("On your back", 15, Color(0.9, 0.8, 0.5)))
		_row("  scabbard, %s" % (("holding the " + sc["sword"]["name"]) if sc["sword"] != null else "empty"), "Drop", func(): g.drop(p, "scabbard"))
	var sl: Array = g.sleeve_of(p)
	_box.add_child(Style.label("Sleeve pockets (%d of %d)" % [sl.size(), g.SLEEVE_SLOTS], 15, Color(0.9, 0.8, 0.5)))
	if sl.is_empty():
		_box.add_child(Style.label("  empty", 13, Color(1, 1, 1, 0.6)))
	for it in sl:
		var uid: int = it["uid"]
		_row("  %s" % it["name"], "Drop", func(): g.drop(p, "sleeve:%d" % uid))
	_box.add_child(Style.label("Belongings", 15, Color(0.9, 0.8, 0.5)))
	for it in p.items:
		var where: String = "in your chest" if it["location"] == "chest" else str(it["location"])
		_box.add_child(Style.label("  %s (%s), %s" % [it["name"], it["mark"], where], 13))
	if p.carrying != null:
		_box.add_child(Style.label("Hidden in your sleeve", 15, Color(0.95, 0.6, 0.5)))
		_box.add_child(Style.label("  %s (%s), belongs to %s" % [p.carrying["name"], p.carrying["mark"], sim.by_id[p.carrying["owner"]].short_name()], 13))


func _row(text: String, button: String, fn: Callable) -> void:
	var row := HBoxContainer.new()
	_box.add_child(row)
	var l := Style.label(text, 14)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b := Style.button(button, false)
	b.pressed.connect(func():
		fn.call()
		refresh())
	row.add_child(b)
