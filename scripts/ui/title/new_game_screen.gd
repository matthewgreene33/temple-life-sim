extends Control
## The New Game screen: temple size, how many disciples and Elders, years of history before the
## Season starts, play or watch, the Season seed (with a picture of the temple that seed grows),
## and hand-made characters from the character maker.
## "Begin" copies everything into GameSetup and the title screen starts the Season.

signal back
signal begin

const Style = preload("res://scripts/ui/ui_style.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
const TempleMinimap = preload("res://scripts/ui/title/temple_minimap.gd")
const CharacterMaker = preload("res://scripts/ui/title/character_maker.gd")
const SwordMaker = preload("res://scripts/ui/title/sword_maker.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")

var library: Array = []         # every hand-made character (user://characters.json)
var included := {}              # library index -> true: in this game
var play_as := -1               # library index of the one the player plays, or -1
var seed_value := 0
var size_id := "medium"

var _seed_edit: LineEdit
var _size_opt: OptionButton
var _size_desc: Label
var _dis_fate: CheckBox
var _dis_slider: HSlider
var _dis_label: Label
var _eld_fate: CheckBox
var _eld_slider: HSlider
var _eld_label: Label
var _years: HSlider
var _years_label: Label
var _mode_opt: OptionButton
var _player_summary: Label
var _minimap
var _temple_text: RichTextLabel
var _chars_box: VBoxContainer
var _maker
var _maker_index := -1
var _play_new_character := false
var _main: Control
var _preview_queued := false
var sword_library: Array = []   # every hand-made sword (user://swords.json)
var swords_in := {}             # sword_library index -> true: on the weapon rack this Season
var _swords_box: VBoxContainer
var _sword_maker
var _sword_index := -1
var monster_list: Array = []    # Monster Builder monsters in user://monsters (custom_monsters.gd)
var monsters_in := {}           # monster id -> true: comes to this Season
var _monsters_box: VBoxContainer


func _ready() -> void:
	library = GameSetup.load_library()
	seed_value = GameSetup.season_seed if GameSetup.season_seed != 0 else randi() % 1000000 + 1
	size_id = GameSetup.temple_size
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	_main = Style.panel(Color(0.08, 0.05, 0.04, 0.95))
	margin.add_child(_main)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	_main.add_child(outer)
	outer.add_child(Style.label("A New Season", 28, Style.GOLD))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(cols)

	# ---- the temple and its people
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(430, 0)
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	left.add_child(Style.label("The temple", 18, Style.GOLD))
	_size_opt = OptionButton.new()
	for k in ["small", "medium", "large"]:
		_size_opt.add_item(GameSetup.SIZES[k]["name"])
		_size_opt.set_item_metadata(_size_opt.item_count - 1, k)
	_size_opt.select(["small", "medium", "large"].find(size_id))
	_size_opt.item_selected.connect(_size_picked)
	left.add_child(_row("Size", _size_opt))
	_size_desc = Style.label("", 13, Color(1, 1, 1, 0.65))
	left.add_child(_size_desc)
	var seed_row := HBoxContainer.new()
	_seed_edit = LineEdit.new()
	_seed_edit.text = str(seed_value)
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_edit.text_submitted.connect(func(_t): _seed_typed())
	_seed_edit.focus_exited.connect(_seed_typed)
	seed_row.add_child(_seed_edit)
	var reroll := Button.new()
	reroll.text = "Another temple"
	reroll.pressed.connect(_reroll)
	seed_row.add_child(reroll)
	left.add_child(_row("Seed", seed_row))

	left.add_child(Style.label("The people", 18, Style.GOLD))
	var dis := _count_row("Disciples", GameSetup.MIN_DISCIPLES, GameSetup.MAX_DISCIPLES, GameSetup.disciples, 9)
	_dis_fate = dis[0]
	_dis_slider = dis[1]
	_dis_label = dis[2]
	left.add_child(dis[3])
	left.add_child(Style.label("Everyone below the Elders: the cook, the incense keeper and the disciples.", 12, Color(1, 1, 1, 0.55)))
	var eld := _count_row("Elders", 0, GameSetup.MAX_ELDERS, GameSetup.elders, 1)
	_eld_fate = eld[0]
	_eld_slider = eld[1]
	_eld_label = eld[2]
	left.add_child(eld[3])
	left.add_child(Style.label("Elders besides the Prior, who is always there.", 12, Color(1, 1, 1, 0.55)))

	left.add_child(Style.label("History", 18, Style.GOLD))
	var yrow := HBoxContainer.new()
	_years = HSlider.new()
	_years.min_value = 0
	_years.max_value = GameSetup.MAX_HISTORY_YEARS
	_years.value = GameSetup.history_years if GameSetup.active else 20
	_years.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_years.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_years_label = Style.label("", 14)
	_years_label.custom_minimum_size = Vector2(90, 0)
	_years.value_changed.connect(func(_v): _update_labels())
	yrow.add_child(_years)
	yrow.add_child(_years_label)
	left.add_child(_row("Years", yrow))
	left.add_child(Style.label("Years lived before the Season starts: friendships, grudges, duels,\ndisasters and promotions, written in the temple's annals (T).", 12, Color(1, 1, 1, 0.55)))
	_mode_opt = OptionButton.new()
	_mode_opt.add_item("Play: control your starting character")
	_mode_opt.add_item("Watch: see the whole temple from above")
	_mode_opt.select(1 if GameSetup.start_watch else 0)
	_mode_opt.item_selected.connect(func(_index): _update_player_summary())
	left.add_child(_row("Start", _mode_opt))
	var elder := Button.new()
	elder.text = "Create an Elder to play..."
	elder.pressed.connect(open_maker.bind(-1, true))
	left.add_child(elder)

	# ---- the temple this seed grows
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(360, 0)
	cols.add_child(mid)
	mid.add_child(Style.label("This seed's temple", 18, Style.GOLD))
	_minimap = TempleMinimap.new()
	_minimap.custom_minimum_size = Vector2(360, 300)
	mid.add_child(_minimap)
	_temple_text = Style.rich()
	_temple_text.custom_minimum_size = Vector2(360, 120)
	mid.add_child(_temple_text)

	# ---- hand-made characters
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(Style.label("Hand-made characters", 18, Style.GOLD))
	right.add_child(Style.label("Tick to add to the cast. Use Play as to choose your starting character.", 12, Color(1, 1, 1, 0.6)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)
	_chars_box = VBoxContainer.new()
	_chars_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_chars_box)
	var make := Button.new()
	make.text = "Make a character..."
	make.custom_minimum_size = Vector2(0, 36)
	make.pressed.connect(open_maker.bind(-1))
	right.add_child(make)

	right.add_child(Style.label("Hand-made swords", 18, Style.GOLD))
	right.add_child(Style.label("Ticked swords wait on the temple's weapon rack.", 12, Color(1, 1, 1, 0.6)))
	var sscroll := ScrollContainer.new()
	sscroll.custom_minimum_size = Vector2(0, 110)
	right.add_child(sscroll)
	_swords_box = VBoxContainer.new()
	_swords_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sscroll.add_child(_swords_box)
	var smake := Button.new()
	smake.text = "Make a sword..."
	smake.custom_minimum_size = Vector2(0, 36)
	smake.pressed.connect(open_sword_maker.bind(-1))
	right.add_child(smake)

	right.add_child(Style.label("Monsters from the Monster Builder", 18, Style.GOLD))
	right.add_child(Style.label("Ticked monsters come as this Season's Great Beasts, top first, before any wild ones.", 12, Color(1, 1, 1, 0.6)))
	var mscroll := ScrollContainer.new()
	mscroll.custom_minimum_size = Vector2(0, 90)
	right.add_child(mscroll)
	_monsters_box = VBoxContainer.new()
	_monsters_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mscroll.add_child(_monsters_box)
	var mreload := Button.new()
	mreload.text = "Reload monsters"
	mreload.tooltip_text = "Pick up monsters sent from the Monster Builder while this screen was open"
	mreload.pressed.connect(reload_monsters)
	right.add_child(mreload)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 12)
	_player_summary = Style.label("", 16, Style.GOLD)
	_player_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_player_summary)
	var b_back := Button.new()
	b_back.text = "Back"
	b_back.custom_minimum_size = Vector2(120, 42)
	b_back.pressed.connect(func(): back.emit())
	bottom.add_child(b_back)
	var b_go := Button.new()
	b_go.text = "Begin the Season"
	b_go.custom_minimum_size = Vector2(220, 42)
	b_go.pressed.connect(_begin)
	bottom.add_child(b_go)
	outer.add_child(bottom)

	_maker = CharacterMaker.new()
	_maker.visible = false
	_maker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_maker.offset_left = 60
	_maker.offset_top = 40
	_maker.offset_right = -60
	_maker.offset_bottom = -40
	_maker.saved.connect(_maker_saved)
	_maker.cancelled.connect(_close_maker)
	add_child(_maker)

	sword_library = GameSetup.load_swords()
	for i in sword_library.size():
		for sw in GameSetup.swords:
			if sw == sword_library[i]:
				swords_in[i] = true
	_sword_maker = SwordMaker.new()
	_sword_maker.visible = false
	_sword_maker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sword_maker.offset_left = 60
	_sword_maker.offset_top = 40
	_sword_maker.offset_right = -60
	_sword_maker.offset_bottom = -40
	_sword_maker.saved.connect(_sword_saved)
	_sword_maker.cancelled.connect(_close_maker)
	add_child(_sword_maker)
	_rebuild_swords()
	for m in GameSetup.monsters:
		monsters_in[str(m.get("id", ""))] = true
	reload_monsters()

	# Characters picked last time stay picked.
	for ch in GameSetup.characters:
		for i in library.size():
			if library[i]["surname"] == ch["surname"] and library[i]["given_name"] == ch["given_name"]:
				included[i] = true
				if GameSetup.player_character() == ch:
					play_as = i
	_update_labels()
	_rebuild_chars()
	_queue_preview()


func _row(title: String, ctl: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	var l := Style.label(title, 15)
	l.custom_minimum_size = Vector2(80, 0)
	r.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(ctl)
	return r


## [fate CheckBox, HSlider, value Label, row]
func _count_row(title: String, lo: int, hi: int, current: int, default_value: int) -> Array:
	var fate := CheckBox.new()
	fate.text = "Fate decides"
	fate.button_pressed = current < 0
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.value = current if current >= 0 else default_value
	s.editable = current >= 0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := Style.label("", 15)
	v.custom_minimum_size = Vector2(30, 0)
	fate.toggled.connect(func(on): s.editable = not on; _update_labels())
	s.value_changed.connect(func(_x): _update_labels())
	var box := HBoxContainer.new()
	box.add_child(s)
	box.add_child(v)
	box.add_child(fate)
	return [fate, s, v, _row(title, box)]


func _update_labels() -> void:
	_size_desc.text = GameSetup.SIZES[size_id]["desc"]
	_dis_label.text = "?" if _dis_fate.button_pressed else str(int(_dis_slider.value))
	_eld_label.text = "?" if _eld_fate.button_pressed else str(int(_eld_slider.value))
	var y := int(_years.value)
	_years_label.text = "none" if y == 0 else ("1 year" if y == 1 else "%d years" % y)


func _size_picked(i: int) -> void:
	size_id = str(_size_opt.get_item_metadata(i))
	_update_labels()
	_queue_preview()


func _seed_typed() -> void:
	var t := _seed_edit.text.strip_edges()
	var v := int(t) if t.is_valid_int() else (absi(hash(t)) % 1000000 + 1 if t != "" else 0)
	if v <= 0:
		v = randi() % 1000000 + 1
	_seed_edit.text = str(v)
	if v != seed_value:
		seed_value = v
		_queue_preview()


func _reroll() -> void:
	seed_value = randi() % 1000000 + 1
	_seed_edit.text = str(seed_value)
	_queue_preview()


## Generating a temple takes about half a second, so show "drawing" first and do it next frame.
func _queue_preview() -> void:
	_temple_text.text = "[i]Drawing the temple...[/i]"
	if _preview_queued:
		return
	_preview_queued = true
	await get_tree().process_frame
	await get_tree().process_frame
	_preview_queued = false
	var t: Dictionary = _minimap.show_temple(seed_value, float(GameSetup.SIZES[size_id]["scale"]))
	if t.is_empty() or t["layout"].is_empty():
		_temple_text.text = "This seed grows the old hand-made temple."
		return
	var L: Dictionary = t["layout"]
	_temple_text.text = "[b]%s, %s[/b]\nThe temple of %s, on %s; %s.\nIts holy focus: %s.\n%d halls and buildings, %s plan." % [
		t["god"]["name"], t["god"]["title"], t["god"]["name"], L["site_name"], t["condition"], t["focus"]["name"],
		L["rooms"].size(), str(L["plan"])]


# ---------------------------------------------------------------- characters

func _rebuild_chars() -> void:
	_update_player_summary()
	if _swords_box != null:
		_rebuild_swords.call_deferred()   # who can carry a sword follows who is in the game
	for ch in _chars_box.get_children():
		ch.queue_free()
	if library.is_empty():
		_chars_box.add_child(Style.label("No characters yet.", 14, Color(1, 1, 1, 0.6)))
	for i in library.size():
		var ch: Dictionary = library[i]
		var row := HBoxContainer.new()
		var inc := CheckBox.new()
		inc.button_pressed = included.has(i)
		inc.tooltip_text = "Joins this Season"
		inc.toggled.connect(_include.bind(i))
		row.add_child(inc)
		var name := "%s %s" % [ch["surname"], ch["given_name"]]
		if name.strip_edges() == "":
			name = "(nameless)"
		var l := Style.label("%s\n%s, %d" % [name, GameSetup.ROLES[ch["role"]]["name"], int(ch["age"])], 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var me := Button.new()
		me.toggle_mode = true
		me.custom_minimum_size.x = 96.0
		me.text = "Playing as" if play_as == i else "Play as"
		me.button_pressed = play_as == i
		me.toggled.connect(_play_as.bind(i))
		row.add_child(me)
		var ed := Button.new()
		ed.text = "Edit"
		ed.pressed.connect(open_maker.bind(i))
		row.add_child(ed)
		var del := Button.new()
		del.text = "Delete"
		del.pressed.connect(_delete.bind(i))
		row.add_child(del)
		_chars_box.add_child(row)


func _update_player_summary() -> void:
	if _mode_opt.selected == 1:
		_player_summary.text = "Starting in Watch mode"
	elif play_as >= 0 and play_as < library.size():
		var ch: Dictionary = library[play_as]
		var name := ("%s %s" % [ch["surname"], ch["given_name"]]).strip_edges()
		var role_id: String = ch["role"] if ch["role"] in ["outer", "inner", "core", "elder"] else "outer"
		var role: String = GameSetup.ROLES[role_id]["name"]
		_player_summary.text = "You will play as %s · %s" % [name if not name.is_empty() else "your character", role]
	else:
		_player_summary.text = "You will play as a new Outer disciple"


func _include(on: bool, i: int) -> void:
	if on:
		included[i] = true
	else:
		included.erase(i)
		if play_as == i:
			play_as = -1
	_rebuild_chars()


func _play_as(on: bool, i: int) -> void:
	play_as = i if on else (-1 if play_as == i else play_as)
	if on:
		included[i] = true
		_mode_opt.select(0)
	_rebuild_chars()


func _delete(i: int) -> void:
	library.remove_at(i)
	var inc2 := {}
	for k in included.keys():
		if k != i:
			inc2[k if k < i else k - 1] = true
	included = inc2
	play_as = -1 if play_as == i else (play_as if play_as < i else play_as - 1)
	GameSetup.save_library(library)
	_rebuild_chars()


func open_maker(i: int, play_as_elder := false) -> void:
	_maker_index = i
	_play_new_character = play_as_elder
	var character: Dictionary = library[i] if i >= 0 else GameSetup.blank_character()
	if play_as_elder:
		character["role"] = "elder"
		character["age"] = 55
	_maker.edit(character)
	_main.visible = false
	_maker.visible = true


func _maker_saved(ch: Dictionary) -> void:
	if _maker_index >= 0:
		library[_maker_index] = ch
	else:
		library.append(ch)
		var index := library.size() - 1
		included[index] = true
		if _play_new_character:
			play_as = index
			_mode_opt.select(0)
	GameSetup.save_library(library)
	_rebuild_chars()
	_close_maker()


func _close_maker() -> void:
	_play_new_character = false
	_maker.visible = false
	_sword_maker.visible = false
	_main.visible = true


## Esc closes the character maker first. Returns true if it did.
func handle_escape() -> bool:
	if _maker.visible or _sword_maker.visible:
		_close_maker()
		return true
	return false


# ---------------------------------------------------------------- swords

func _rebuild_swords() -> void:
	for ch in _swords_box.get_children():
		ch.queue_free()
	if sword_library.is_empty():
		_swords_box.add_child(Style.label("No swords yet.", 14, Color(1, 1, 1, 0.6)))
	for i in sword_library.size():
		var sw: Dictionary = sword_library[i]
		var row := HBoxContainer.new()
		var inc := CheckBox.new()
		inc.button_pressed = swords_in.has(i)
		inc.tooltip_text = "On the weapon rack this Season"
		inc.toggled.connect(_sword_in.bind(i))
		row.add_child(inc)
		var l := Style.label(str(sw.get("name", "a sword")), 14)
		l.tooltip_text = str(sw.get("desc", ""))
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_place_picker(i))
		var ed := Button.new()
		ed.text = "Edit"
		ed.pressed.connect(open_sword_maker.bind(i))
		row.add_child(ed)
		var del := Button.new()
		del.text = "Delete"
		del.pressed.connect(_delete_sword.bind(i))
		row.add_child(del)
		_swords_box.add_child(row)


## Where a made sword starts the Season: "rack", "hall" (the Hall of Swords, which then always
## stands), "char:<Surname Given>" (on that hand-made character's back) or "" (left to fate).
func sword_places() -> Array:
	var out: Array = [["", "Let fate decide"], ["rack", "Weapon rack"], ["hall", "Hall of Swords"]]
	for k in included.keys():
		if k < library.size():
			var c: Dictionary = library[k]
			var nm := ("%s %s" % [c.get("surname", ""), c.get("given_name", "")]).strip_edges()
			if nm != "":
				out.append(["char:" + nm, "On %s's back" % nm])
	return out


func _place_picker(i: int) -> OptionButton:
	var opt := OptionButton.new()
	opt.tooltip_text = "Where this sword starts the Season"
	var cur: String = str(sword_library[i].get("place", ""))
	var places := sword_places()
	var sel := 0
	for k in places.size():
		opt.add_item(places[k][1], k)
		opt.set_item_metadata(k, places[k][0])
		if places[k][0] == cur:
			sel = k
	opt.select(sel)
	opt.item_selected.connect(func(k): set_sword_place(i, str(opt.get_item_metadata(k))))
	return opt


func set_sword_place(i: int, place: String) -> void:
	if i < 0 or i >= sword_library.size():
		return
	sword_library[i]["place"] = place
	if place != "":
		swords_in[i] = true   # placing a sword brings it into the Season
	GameSetup.save_swords(sword_library)
	_rebuild_swords()


func _sword_in(on: bool, i: int) -> void:
	if on:
		swords_in[i] = true
	else:
		swords_in.erase(i)


func open_sword_maker(i: int) -> void:
	_sword_index = i
	if i >= 0:
		_sword_maker.edit(sword_library[i])
	else:
		var r := RandomNumberGenerator.new()
		r.randomize()
		_sword_maker.edit(SwordMaker.SwordSmith.forge(r, {"grade": "fine"}))
	_main.visible = false
	_sword_maker.visible = true


func _sword_saved(sw: Dictionary) -> void:
	if _sword_index >= 0:
		sword_library[_sword_index] = sw
	else:
		sword_library.append(sw)
		swords_in[sword_library.size() - 1] = true
	GameSetup.save_swords(sword_library)
	_rebuild_swords()
	_close_maker()


func _delete_sword(i: int) -> void:
	sword_library.remove_at(i)
	var inc2 := {}
	for k in swords_in.keys():
		if k != i:
			inc2[k if k < i else k - 1] = true
	swords_in = inc2
	GameSetup.save_swords(sword_library)
	_rebuild_swords()


# ---------------------------------------------------------------- monsters

func reload_monsters() -> void:
	monster_list = CustomMonsters.list()
	for ch in _monsters_box.get_children():
		ch.queue_free()
	if monster_list.is_empty():
		_monsters_box.add_child(Style.label("None yet. Open the Monster Builder and press Send to game.", 14, Color(1, 1, 1, 0.6)))
	for m in monster_list:
		var id: String = str(m["id"])
		# Your own new monsters marked "Comes in my next Season" start ticked; the ones that ship
		# with the game are opt-in, so a Season's beasts are freshly generated unless you force some.
		if not monsters_in.has(id) and not m.get("bundled", false) and bool(m.get("come", true)) and not _seen_monsters.has(id):
			monsters_in[id] = true
		_seen_monsters[id] = true
		var inc := CheckBox.new()
		var nm: String = str(m.get("name", "")) if str(m.get("name", "")) != "" else id
		inc.text = "%s  (%s)" % [nm, str(m.get("base", "beast")).capitalize()]
		inc.button_pressed = monsters_in.has(id)
		inc.toggled.connect(_monster_ticked.bind(id))
		_monsters_box.add_child(inc)


var _seen_monsters := {}


func _monster_ticked(on: bool, id: String) -> void:
	if on:
		monsters_in[id] = true
	else:
		monsters_in.erase(id)


# ---------------------------------------------------------------- begin

## Copies the choices into GameSetup (the title screen then starts the Season).
func apply_to_setup() -> void:
	_seed_typed()
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = seed_value
	GameSetup.temple_size = size_id
	GameSetup.disciples = -1 if _dis_fate.button_pressed else int(_dis_slider.value)
	GameSetup.elders = -1 if _eld_fate.button_pressed else int(_eld_slider.value)
	GameSetup.history_years = int(_years.value)
	GameSetup.start_watch = _mode_opt.selected == 1
	var keys: Array = included.keys()
	keys.sort()
	for i in keys:
		if i < library.size():
			if i == play_as:
				GameSetup.play_as = GameSetup.characters.size()
			GameSetup.characters.append(library[i].duplicate(true))
	var skeys: Array = swords_in.keys()
	skeys.sort()
	for i in skeys:
		if i < sword_library.size():
			GameSetup.swords.append(sword_library[i].duplicate(true))
	for m in monster_list:
		if monsters_in.has(str(m["id"])):
			GameSetup.monsters.append(m.duplicate(true))


func _begin() -> void:
	apply_to_setup()
	begin.emit()
