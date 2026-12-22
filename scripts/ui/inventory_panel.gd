extends PanelContainer
## The player's inventory (E): coins, what's in your hands, your scabbard, your sleeve pockets,
## belongings and loot. No bag: see scripts/items/gear.gd. You cannot dust without a broom in hand.

const Style = preload("res://scripts/ui/ui_style.gd")

var sim
var ui
var _box: VBoxContainer
var _chest_owner = null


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
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 270.0
	add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	visible = false


func toggle() -> void:
	visible = not visible
	if visible:
		_chest_owner = null
		refresh()


func open_chest(owner) -> void:
	_chest_owner = owner
	visible = true
	refresh()


func refresh() -> void:
	if not visible or sim == null or sim.mode == null or sim.mode.player == null:
		return
	var p = sim.mode.player
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	_box.add_child(head)
	var heading := "Your things (E to close)"
	if _chest_owner != null:
		heading = "Your chest" if _chest_owner == p else "%s's chest" % _chest_owner.short_name()
	var title := Style.label(heading, 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Style.button("X", false)
	close.pressed.connect(func(): visible = false)
	head.add_child(close)
	if _chest_owner != null:
		_show_chest(p, _chest_owner)
		return
	_box.add_child(Style.label("Coins: %d" % p.coins, 14))
	var g = sim.gear
	var h = g.hand_of(p)
	_box.add_child(Style.label("In your hands", 15, Color(0.9, 0.8, 0.5)))
	if h == null:
		_box.add_child(Style.label("  nothing. Brooms are in the cabinets in the woodshed.", 13, Color(1, 1, 1, 0.6)))
	else:
		var label: String = h.name
		if h.kind=="bucket":
			label += " · %d/3 water" % h.get("garden_water",0)
		_row("  " + label, "Drop", _move_item.bind("gear", ["drop", "hand"]))
	if g.offhand_of(p) != null:
		_row("  Other hand · " + g.offhand_of(p).name, "Ready", _move_item.bind("gear", ["swap"]))
	var sc = g.scabbard_of(p)
	if sc != null:
		_box.add_child(Style.label("On your back", 15, Color(0.9, 0.8, 0.5)))
		_row("  scabbard, %s" % (("holding the " + sc["sword"]["name"]) if sc["sword"] != null else "empty"), "Drop", _move_item.bind("gear", ["drop", "scabbard"]))
	var robe = g.robe_on(p)
	_box.add_child(Style.label("Wearing · " + ("undergarments" if robe.is_empty() else sim.wardrobe.describe(robe)),14))
	var sl: Array = g.sleeve_of(p)
	_box.add_child(Style.label("Sleeve pockets (%d of %d)" % [sl.size(), 0 if robe.is_empty() else g.SLEEVE_SLOTS], 15, Color(0.9, 0.8, 0.5)))
	if sl.is_empty():
		_box.add_child(Style.label("  empty", 13, Color(1, 1, 1, 0.6)))
	for it in sl:
		var uid: int = it["uid"]
		_row("  %s" % it["name"], "Drop", _move_item.bind("gear", ["drop", "sleeve:%d" % uid]))
	_box.add_child(Style.label("Belongings", 15, Color(0.9, 0.8, 0.5)))
	for it in p.items:
		var where: String = "in your chest" if it["location"] == "chest" else str(it["location"])
		_box.add_child(Style.label("  %s (%s), %s" % [it["name"], it["mark"], where], 13))
	if p.carrying != null:
		_box.add_child(Style.label("Keepsake pouch (1 of 1)", 15, Color(0.95, 0.6, 0.5)))
		var item: Dictionary = p.carrying
		_row(_valuable_label(item), "Drop here", _move_item.bind("valuables_drop", [item["id"]]))
		var chest := Style.button("Go to your chest", false)
		chest.pressed.connect(sim.mode.order_own_chest)
		_box.add_child(chest)


func _valuable_label(item: Dictionary) -> String:
	var owner = sim.by_id[item["owner"]]
	return "%s (%s) · %s" % [item["name"], item["mark"], owner.short_name()]


func _show_chest(player, owner) -> void:
	if player.tile != owner.bed_tile or player.gone:
		_box.add_child(Style.label("Stand at the chest to use it.", 13))
		return
	var contents: Array = sim.mode.chest_contents(owner)
	var w = sim.wardrobe
	_box.add_child(Style.label("Chest space · %d / %d" % [w.used(owner),w.CAPACITY],14))
	if player == owner:
		var worn: Dictionary = sim.gear.robe_on(player)
		if not worn.is_empty():
			_row(w.describe(worn),"Undress",_move_item.bind("wardrobe",["wear",-1]))
		else:
			_box.add_child(Style.label("Wearing undergarments",14))
		var gear = sim.gear
		for hand in ["hand","offhand"]:
			var held = gear.hand_of(player) if hand == "hand" else gear.offhand_of(player)
			if held != null:
				var label := "Main hand" if hand == "hand" else "Other hand"
				_row(label + " · " + held.name,"Store",_move_item.bind("wardrobe",["store:"+hand,held.uid]))
		var sc = gear.scabbard_of(player)
		if sc != null:
			if sc.sword != null:
				_row("Sheathed · " + sc.sword.name,"Store",_move_item.bind("wardrobe",["store:sword",sc.sword.uid]))
			_row(sc.item.name,"Store both" if sc.sword != null else "Store",_move_item.bind("wardrobe",["store:scabbard",sc.item.uid]))
		for pocket in gear.sleeve_of(player):
			_row("Sleeve · " + pocket.name,"Store",_move_item.bind("wardrobe",["store:sleeve",pocket.uid]))
		for entry in w.stored[owner.id]:
			if entry.kind != "robe":
				_row(entry.name,"Take",_move_item.bind("wardrobe",["take",entry.uid]))
				continue
			_row(w.describe(entry),"Wear",_move_item.bind("wardrobe",["wear",entry.uid]))
			if not entry.pockets.is_empty():
				_row(", ".join(entry.pockets.map(func(i): return i.name)),"Empty into chest",_move_item.bind("wardrobe",["empty",entry.uid]))
			elif entry.wear >= w.WEAR_MINUTES:
				_row("Queued for laundry duty","Take to wash",_move_item.bind("wardrobe",["collect",entry.uid]))
	else:
		for entry in w.stored.get(owner.id,[]):
			_box.add_child(Style.label(w.describe(entry),14))
			for pocket in entry.get("pockets",[]):
				_box.add_child(Style.label("  In the sleeve · " + pocket.name,13))
	if contents.is_empty() and w.stored.get(owner.id,[]).is_empty():
		_box.add_child(Style.label("Empty", 13))
	for item in contents:
		var item_id: int = item["id"]
		if player.carrying == null and (owner == player or item["owner"] == owner.id):
			var verb := "Take" if owner == player else "Steal"
			_row(_valuable_label(item), verb, _move_item.bind("chest_take", [owner.id, item_id]))
		else:
			_box.add_child(Style.label(_valuable_label(item), 13))
	if player.carrying != null:
		_box.add_child(Style.label("In your waist pouch", 15, Color(0.95, 0.6, 0.5)))
		var held: Dictionary = player.carrying
		if owner == player:
			_row(_valuable_label(held), "Put in chest", _move_item.bind("chest_put", [held["id"]]))
		else:
			_box.add_child(Style.label(_valuable_label(held), 13))


func _move_item(command: String, args: Array) -> void:
	if sim.mode._can_move_items():
		sim.mode.act(command, args)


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
