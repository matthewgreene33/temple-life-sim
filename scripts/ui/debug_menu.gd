extends CanvasLayer
## Debug testing menu: press F1 (or the ` key) during a Season to open or close it.
## A panel on the left with buttons that spawn things into the world for testing. The game keeps
## running while it is open.
##
## To add a section, call add_section() in _build_sections() (or from anywhere, at runtime):
##     add_section("Beasts", [["Serpent", func(): _spawn_serpent()], ...])
## Each entry is [button text, Callable]; a Callable that returns a String shows it as a toast.

const Style = preload("res://scripts/ui/ui_style.gd")
const Instruments = preload("res://scripts/music/instruments.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")

const KEYS := [KEY_F1, KEY_QUOTELEFT]

var sim
var guide                      # the playtest guide panel (scripts/ui/playtest_guide.gd), set by main
var spawned: Array = []        # [tile, item] for everything this menu put on the ground
var into_hands := false        # held instruments go straight into your hands (or sleeve)
var _root: PanelContainer
var _list: VBoxContainer


func _ready() -> void:
	layer = 40                 # under the Esc menu (50)
	_root = Style.panel(Color(0.06, 0.05, 0.08, 0.95))
	_root.position = Vector2(12, 100)
	_root.custom_minimum_size = Vector2(300, 0)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_root.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Style.label("Debug testing", 18, Style.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := Style.button("Close (F1)", false)
	x.pressed.connect(close)
	head.add_child(x)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	_build_sections()
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open() -> void:
	_root.visible = true


func close() -> void:
	_root.visible = false


func toggle() -> void:
	_root.visible = not _root.visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and KEYS.has(event.keycode):
		if sim != null and sim.get("game_menu") != null and sim.game_menu.is_open():
			return
		toggle()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- sections

## A titled group of buttons. entries: [[text, Callable], ...]. Returns the group's box.
func add_section(title: String, entries: Array, columns := 2) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_child(Style.label(title, 15, Style.PAPER))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for e in entries:
		var b := Style.button(str(e[0]), false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		if e.size() > 2:
			b.tooltip_text = str(e[2])
		var fn: Callable = e[1]
		b.pressed.connect(func(): _run(fn))
		grid.add_child(b)
	_list.add_child(box)
	_list.add_child(HSeparator.new())
	return box


func _run(fn: Callable) -> void:
	var msg = fn.call()
	if msg is String and msg != "":
		_toast(msg)


func _build_sections() -> void:
	_playtest_section()
	_battle_section()
	_monster_section()
	_instrument_section()


# ---------------------------------------------------------------- Playtest guide

func _playtest_section() -> void:
	add_section("Playtest", [["Open the playtest guide", open_guide, "What to go through in this playtest"]], 1)


func open_guide() -> String:
	if guide == null:
		return "No game running."
	close()
	guide.open()
	return ""


# ---------------------------------------------------------------- Battle simulator

func _battle_section() -> void:
	add_section("Battle simulator", [["Open the battle simulator (F6)", open_battle_sim,
		"Practice fights with the new ATB rules, in front of wherever you are standing"]], 1)


func open_battle_sim() -> String:
	if sim == null or sim.get("battle_sim") == null:
		return "No game running."
	close()
	sim.battle_sim.open()
	return ""


# ---------------------------------------------------------------- Monster Builder monsters

var _monster_box: Control
var _monster_sep: Control


## One button per monster sent from the Monster Builder: it comes through the gate at once.
func _monster_section() -> void:
	var entries: Array = [["Reload list", _reload_monsters, "Pick up monsters sent from the builder since the game started"]]
	for m in CustomMonsters.list():
		var nm: String = str(m.get("name", "")) if str(m.get("name", "")) != "" else str(m.get("id", "monster"))
		entries.append(["Summon " + nm, summon_monster.bind(m), "A %s from the Monster Builder" % str(m.get("base", "beast"))])
	if entries.size() == 1:
		entries.append(["(none yet)", func(): return "Make one in the Monster Builder and press Send to game.", ""])
	_monster_box = add_section("Monsters from the builder", entries, 1)
	_monster_sep = _list.get_child(_list.get_child_count() - 1)
	_list.move_child(_monster_box, 0)
	_list.move_child(_monster_sep, 1)


func _reload_monsters() -> String:
	if _monster_box != null:
		_list.remove_child(_monster_box)
		_list.remove_child(_monster_sep)
		_monster_box.queue_free()
		_monster_sep.queue_free()
	_monster_section()
	return "Monster list reloaded."


func summon_monster(m: Dictionary) -> String:
	if sim == null or sim.get("combat") == null:
		return "No Season running."
	if sim.combat.beast != null:
		return "A Great Beast is already in the temple."
	sim.combat._get_encounter().queue_custom(m)
	sim.combat.summon_beast()
	return "%s comes!" % (sim.combat.beast.beast_name if sim.combat.beast != null else "It")


# ---------------------------------------------------------------- instruments

func _instrument_section() -> void:
	var held := []
	var big := []
	for id in Instruments.LIST:
		var info: Dictionary = Instruments.LIST[id]
		var e := ["%s %s" % [str(info["name"]).capitalize(), info["han"]], spawn_instrument.bind(id), str(info["what"])]
		(held if info.get("held", true) else big).append(e)
	var box := add_section("Instruments you hold", held)
	var c := Style.check("Put them straight in my hands")
	c.button_pressed = into_hands
	c.toggled.connect(func(on): into_hands = on)
	box.add_child(c)
	add_section("Big instruments (dragged)", big)
	add_section("Tidy up", [
		["Spawn all fifteen", spawn_all_instruments],
		["Remove what I spawned", clear_spawned],
	], 1)


## Puts a new instrument on the ground next to you (or in your hands, see into_hands).
## In watch mode, next to the middle of the screen. Returns what happened, for a toast.
func spawn_instrument(id: String) -> String:
	if sim == null or sim.get("music") == null or not Instruments.LIST.has(id):
		return "No music system in this Season."
	var it: Dictionary = sim.music.make_item(id)
	var p = _player()
	if into_hands and p != null and not it.get("heavy", false):
		var where: String = sim.gear.receive(p, it)
		if where != "":
			sim.gear._changed()
			return "Debug: the %s is in your %s." % [it["name"], where]
	var t := free_tile_near(_anchor())
	sim.gear._to_ground(t, it)
	spawned.append([t, it])
	return "Debug: spawned a %s beside you." % it["name"]


func spawn_all_instruments() -> String:
	var was := into_hands
	into_hands = false
	for id in Instruments.LIST:
		spawn_instrument(id)
	into_hands = was
	return "Debug: spawned all %d instruments around you." % Instruments.LIST.size()


## Takes back whatever this menu put on the ground that is still lying there.
func clear_spawned() -> String:
	var n := 0
	for pair in spawned:
		var list: Array = sim.gear.ground.get(pair[0], [])
		var i := list.find(pair[1])
		if i >= 0:
			if _player() != null and sim.music.dragging(_player()) == pair[1]:
				sim.music.stop_drag(_player())
			list.remove_at(i)
			n += 1
		if list.is_empty():
			sim.gear.ground.erase(pair[0])
	spawned.clear()
	sim.gear.queue_redraw()
	return "Debug: removed %d spawned thing%s still on the ground." % [n, "" if n == 1 else "s"]


# ---------------------------------------------------------------- where things go

func _player():
	return sim.mode.player if sim != null and sim.get("mode") != null else null


## The player's tile, or (watching) the tile in the middle of the screen.
func _anchor() -> Vector2i:
	var p = _player()
	if p != null and (sim.mode.get("watch") == null or not sim.mode.watch):
		return p.tile
	if sim.get("camera") != null:
		return sim.map.world_to_tile(sim.camera.get_screen_center_position())
	return p.tile if p != null else sim.map.BOARD_FRONT


## The nearest walkable tile to `t` (not `t` itself) with nothing on the ground yet.
func free_tile_near(t: Vector2i) -> Vector2i:
	for r in range(1, 10):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := t + Vector2i(dx, dy)
				if sim.map.walkable(c) and sim.gear.ground_at(c).is_empty():
					return c
	return sim.map.walkable_near(t)


func _toast(text: String) -> void:
	if sim != null and sim.get("ui") != null:
		sim.ui.toast(text, 3.0)
