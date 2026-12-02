extends PanelContainer
## The player's inventory (E): coins, tools (a broom from the shed...), belongings and loot.
## Tools gate right-click options: you cannot dust without a broom.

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
	_box.add_child(Style.label("Tools", 15, Color(0.9, 0.8, 0.5)))
	if p.tools.is_empty():
		_box.add_child(Style.label("  nothing. A broom waits in the woodshed (right-click the woodpile).", 13, Color(1, 1, 1, 0.6)))
	for t in p.tools:
		var row := HBoxContainer.new()
		_box.add_child(row)
		var l := Style.label("  %s" % t, 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := Style.button("Put down", false)
		b.pressed.connect(func():
			p.tools.erase(t)
			refresh())
		row.add_child(b)
	_box.add_child(Style.label("Belongings", 15, Color(0.9, 0.8, 0.5)))
	for it in p.items:
		var where: String = "in your chest" if it["location"] == "chest" else str(it["location"])
		_box.add_child(Style.label("  %s (%s), %s" % [it["name"], it["mark"], where], 13))
	if p.carrying != null:
		_box.add_child(Style.label("Hidden in your sleeve", 15, Color(0.95, 0.6, 0.5)))
		_box.add_child(Style.label("  %s (%s), belongs to %s" % [p.carrying["name"], p.carrying["mark"], sim.by_id[p.carrying["owner"]].short_name()], 13))
