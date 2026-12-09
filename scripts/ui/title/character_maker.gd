extends PanelContainer
## The character maker: hand-make a person to put in the next Season's cast (or to play as).
## The preview uses the game's own layered sprite (render/disciple_sprite_2d.gd), so what you
## see is what walks around the temple. Small extras (a satchel, a hat, earrings, a sword's
## fittings) are still left to fate.

signal saved(character: Dictionary)
signal cancelled

const Style = preload("res://scripts/ui/ui_style.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const DiscipleSprite2D = preload("res://scripts/render/disciple_sprite_2d.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const PreviewPerson = preload("res://scripts/ui/title/preview_person.gd")

const SHAPES := ["child", "slim", "average", "broad", "heavy", "elder"]
const HAIRS := ["topknot", "ponytail", "cropped", "long", "twin_buns", "braid", "shaved"]
const HAIR_COLS := ["black", "blue_black", "dark_brown", "brown", "chestnut", "auburn", "ginger", "copper",
	"dirty_blond", "golden", "ash_blond", "grey", "salt_pepper", "white", "indigo_dye", "crimson_dye",
	"jade_dye", "plum_dye", "sky_dye", "rose_dye"]
const BEARDS := ["", "moustache", "goatee", "full", "long"]
const ROLE_ORDER := ["outer", "inner", "core", "cook", "incense", "elder", "prior"]
const ROLE_AGES := {"outer": Vector2i(13, 22), "inner": Vector2i(18, 30), "core": Vector2i(22, 40),
	"cook": Vector2i(22, 34), "incense": Vector2i(20, 30), "elder": Vector2i(46, 74), "prior": Vector2i(48, 70)}

var c: Dictionary = {}          # the character being made
var _fields := {}               # key -> control
var _trait_rows := {}           # trait -> [CheckBox, HSlider]
var _preview_box: Control
var _big
var _walker
var _facing_i := 0
var _title_label: Label
var _rng := RandomNumberGenerator.new()
var _building := false


func _ready() -> void:
	_rng.randomize()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.04, 0.97)
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	_title_label = Style.label("Character maker", 24, Style.GOLD)
	outer.add_child(_title_label)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(cols)

	# Left: who they are.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(470, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(scroll)
	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 6)
	scroll.add_child(form)
	var names := HBoxContainer.new()
	names.add_child(_line("surname", "Surname", 120))
	names.add_child(_line("given_name", "Given name", 120))
	var dice := Button.new()
	dice.text = "Random name"
	dice.pressed.connect(_random_name)
	names.add_child(dice)
	form.add_child(_row("Name", names))
	form.add_child(_row("Called", _options("sister", ["Brother (he)", "Sister (she)"])))
	form.add_child(_row("Place", _options("role", ROLE_ORDER.map(func(r): return GameSetup.ROLES[r]["name"]))))
	form.add_child(_row("Age", _slider("age", 12, 90, 1)))
	form.add_child(_row("From", _options("home", ["(fate decides)"] + CastGenerator.HOMES)))
	form.add_child(_row("Quirk", _options("quirk0", ["(fate decides)"] + CastGenerator.QUIRKS)))
	form.add_child(_row("Quirk", _options("quirk1", ["(fate decides)"] + CastGenerator.QUIRKS)))
	form.add_child(_row("Copes by", _options("coping", ["(fate decides)"] + CastGenerator.COPING)))
	var story := TextEdit.new()
	story.custom_minimum_size = Vector2(300, 64)
	story.placeholder_text = "A line or two of backstory (optional)"
	story.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story.text_changed.connect(func(): c["backstory"] = story.text)
	_fields["backstory"] = story
	form.add_child(_row("Story", story))
	form.add_child(_row("Fighting", _slider("fighting", 0, 100, 1)))
	var blade := CheckBox.new()
	blade.text = "Carries a legendary blade"
	blade.toggled.connect(func(on): c["blade"] = on; _refresh_preview())
	_fields["blade"] = blade
	form.add_child(blade)
	form.add_child(Style.label("Nature (tick a trait to set it; the rest are rolled)", 15, Style.GOLD))
	var tgrid := GridContainer.new()
	tgrid.columns = 2
	tgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(tgrid)
	var traits: Array = MindData.personality().get("traits", CastGenerator.TRAITS)
	for t in traits:
		var cb := CheckBox.new()
		cb.text = str(t).capitalize()
		cb.custom_minimum_size = Vector2(130, 0)
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 100
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.editable = false
		s.tooltip_text = "low ... high"
		cb.toggled.connect(_trait_toggled.bind(t))
		s.value_changed.connect(_trait_moved.bind(t))
		tgrid.add_child(cb)
		tgrid.add_child(s)
		_trait_rows[t] = [cb, s]

	# Right: how they look.
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(380, 0)
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	_preview_box = Control.new()
	_preview_box.custom_minimum_size = Vector2(380, 260)
	_preview_box.clip_contents = true
	_preview_box.draw.connect(_draw_preview_bg)
	right.add_child(_preview_box)
	var turn := HBoxContainer.new()
	var tb := Button.new()
	tb.text = "Turn"
	tb.pressed.connect(func(): _facing_i = (_facing_i + 1) % 4; _big.face(["down", "left", "up", "right"][_facing_i]))
	turn.add_child(tb)
	var rl := Button.new()
	rl.text = "Random look"
	rl.pressed.connect(_random_look)
	turn.add_child(rl)
	right.add_child(turn)
	right.add_child(_row("Build", _options("shape", SHAPES), true))
	right.add_child(_row("Skin", _options("skin", DiscipleLook.SKINS), true))
	right.add_child(_row("Eyes", _options("eye", DiscipleLook.EYES), true))
	right.add_child(_row("Face", _options("face", DiscipleLook.FACES), true))
	right.add_child(_row("Hair", _options("hair", HAIRS), true))
	right.add_child(_row("Hair colour", _options("hair_col", HAIR_COLS), true))
	right.add_child(_row("Beard", _options("beard", ["none"] + BEARDS.slice(1)), true))
	right.add_child(_row("Hall sash", _options("sash", DiscipleLook.HALLS), true))
	if not DiscipleSprite2D.available():
		right.add_child(Style.label("(The generated sprite art is missing, so there is no preview.)", 13))

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(110, 38)
	cancel.pressed.connect(func(): cancelled.emit())
	bottom.add_child(cancel)
	var ok := Button.new()
	ok.text = "Save character"
	ok.custom_minimum_size = Vector2(160, 38)
	ok.pressed.connect(_save)
	bottom.add_child(ok)
	outer.add_child(bottom)

	_big = PreviewPerson.new()
	_big.scale = Vector2(4.5, 4.5)
	_preview_box.add_child(_big)
	_walker = PreviewPerson.new()
	_walker.scale = Vector2(2.5, 2.5)
	_walker.walk_velocity = Vector2(34, 0)
	_preview_box.add_child(_walker)
	_preview_box.resized.connect(_place_preview)
	if c.is_empty():
		edit(GameSetup.blank_character())


## Starts editing a character (a copy: nothing changes until Save).
func edit(ch: Dictionary) -> void:
	c = GameSetup.normalised(ch)
	if not is_node_ready():
		return
	_building = true
	_title_label.text = "Character maker" if str(c["surname"]) == "" else "Character maker: %s %s" % [c["surname"], c["given_name"]]
	_fields["surname"].text = str(c["surname"])
	_fields["given_name"].text = str(c["given_name"])
	_fields["sister"].select(1 if bool(c["sister"]) else 0)
	_fields["role"].select(maxi(0, ROLE_ORDER.find(str(c["role"]))))
	_fields["age"].value = int(c["age"])
	_select_text("home", str(c["home"]))
	_select_text("quirk0", str(c["quirks"][0]) if c["quirks"].size() > 0 else "")
	_select_text("quirk1", str(c["quirks"][1]) if c["quirks"].size() > 1 else "")
	_select_text("coping", str(c["coping"]))
	_fields["backstory"].text = str(c["backstory"])
	_fields["fighting"].value = int(round(float(c["fighting"]) * 100.0))
	_fields["blade"].button_pressed = bool(c["blade"])
	for t in _trait_rows.keys():
		var on: bool = c["traits"].has(t)
		_trait_rows[t][0].button_pressed = on
		_trait_rows[t][1].editable = on
		_trait_rows[t][1].value = float(c["traits"].get(t, 0.5)) * 100.0
	var look: Dictionary = c["look"]
	for k in ["shape", "skin", "eye", "face", "hair", "hair_col", "sash"]:
		_select_text(k, str(look.get(k, "")))
	_select_text("beard", str(look.get("beard", "")) if str(look.get("beard", "")) != "" else "none")
	_building = false
	_refresh_preview()


func _row(title: String, ctl: Control, narrow := false) -> HBoxContainer:
	var r := HBoxContainer.new()
	var l := Style.label(title, 14)
	l.custom_minimum_size = Vector2(90 if narrow else 80, 0)
	r.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(ctl)
	return r


func _line(key: String, hint: String, w: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(w, 0)
	e.max_length = 16
	e.text_changed.connect(func(t): c[key] = t.strip_edges(); _refresh_preview())
	_fields[key] = e
	return e


func _options(key: String, items: Array) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it).replace("_", " "))
		o.set_item_metadata(o.item_count - 1, it)
	o.item_selected.connect(_option_picked.bind(key))
	_fields[key] = o
	return o


func _slider(key: String, lo: int, hi: int, step: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := Style.label("", 14)
	v.custom_minimum_size = Vector2(40, 0)
	s.value_changed.connect(func(x): v.text = str(int(x)); _slid(key, x))
	box.add_child(s)
	box.add_child(v)
	_fields[key] = s
	return box


func _slid(key: String, x: float) -> void:
	if key == "fighting":
		c["fighting"] = x / 100.0
	else:
		c[key] = int(x)
	_refresh_preview()


func _select_text(key: String, value: String) -> void:
	var o: OptionButton = _fields[key]
	o.select(0)
	for i in o.item_count:
		if str(o.get_item_metadata(i)) == value:
			o.select(i)
			return


func _option_picked(i: int, key: String) -> void:
	var o: OptionButton = _fields[key]
	var v: String = str(o.get_item_metadata(i))
	match key:
		"sister":
			c["sister"] = i == 1
			if c["sister"]:
				c["look"]["beard"] = ""
				_select_text("beard", "none")
		"role":
			var old_role := str(c["role"])
			c["role"] = ROLE_ORDER[i]
			var ages: Vector2i = ROLE_AGES[c["role"]]
			if old_role != c["role"] and (int(c["age"]) < ages.x or int(c["age"]) > ages.y):
				_fields["age"].value = clampi(int(c["age"]), ages.x, ages.y)
		"home":
			c["home"] = "" if i == 0 else v
		"quirk0", "quirk1":
			var q: Array = []
			for k in ["quirk0", "quirk1"]:
				var oo: OptionButton = _fields[k]
				if oo.selected > 0:
					q.append(str(oo.get_item_metadata(oo.selected)))
			c["quirks"] = q
		"coping":
			c["coping"] = "" if i == 0 else v
		"beard":
			c["look"]["beard"] = "" if v == "none" else v
		_:
			c["look"][key] = v
	_refresh_preview()


func _trait_toggled(on: bool, t: String) -> void:
	_trait_rows[t][1].editable = on
	if on:
		c["traits"][t] = _trait_rows[t][1].value / 100.0
	else:
		c["traits"].erase(t)


func _trait_moved(x: float, t: String) -> void:
	if _trait_rows[t][0].button_pressed:
		c["traits"][t] = x / 100.0


func _random_name() -> void:
	var nm: Array = CastGenerator._unique_name(_rng, {})
	_fields["surname"].text = nm[0]
	_fields["given_name"].text = nm[1]
	c["surname"] = nm[0]
	c["given_name"] = nm[1]
	_refresh_preview()


func _random_look() -> void:
	var rank: String = {"outer": "outer", "inner": "inner", "core": "core", "cook": "inner", "incense": "inner", "elder": "elder", "prior": "abbot"}[str(c["role"])]
	var l: Dictionary = DiscipleLook.random_look(_rng.randi(), rank)
	var body: String = l["body"]
	var look: Dictionary = c["look"]
	look["shape"] = body.substr(0, body.rfind("_"))
	for k in ["skin", "eye", "face", "hair", "sash"]:
		look[k] = l[k]
	if not (rank in ["elder", "abbot"]):
		look["hair_col"] = HAIR_COLS[_rng.randi() % 4] if _rng.randf() < 0.75 else HAIR_COLS[_rng.randi() % HAIR_COLS.size()]
	else:
		look["hair_col"] = l["hair_col"]
	look["beard"] = "" if bool(c["sister"]) else str(l["beard"])
	if bool(c["sister"]) and look["hair"] in ["cropped"]:
		look["hair"] = "long"
	edit(c)


func _refresh_preview() -> void:
	if _building or _big == null:
		return
	var rank_level: int = {"outer": 0, "inner": 1, "core": 2, "cook": 1, "incense": 1, "elder": 3, "prior": 3}[str(c["role"])]
	for p in [_big, _walker]:
		p.sister = bool(c["sister"])
		p.role = "prior" if c["role"] == "prior" else str(GameSetup.ROLES[c["role"]]["role"])
		p.rank_level = rank_level
		p.season_seed = 777
		p.id = 3
		p.blade = {"glow": Color.WHITE} if bool(c["blade"]) else null
		p.look_override = CastGenerator.look_override(c)
		p.build()
	_big.face(["down", "left", "up", "right"][_facing_i])
	_place_preview()
	_preview_box.queue_redraw()


func _place_preview() -> void:
	if _big == null:
		return
	var s := _preview_box.size
	_big.position = Vector2(s.x * 0.55, s.y * 0.86)
	_walker.position.y = s.y * 0.93
	_walker.wrap_x = Vector2(-40, s.x + 40)


func _draw_preview_bg() -> void:
	var s := _preview_box.size
	_preview_box.draw_rect(Rect2(Vector2.ZERO, s), Color(0.93, 0.89, 0.8))
	_preview_box.draw_rect(Rect2(0, s.y * 0.8, s.x, s.y * 0.2), Color(0.8, 0.74, 0.62))
	var font := ThemeDB.fallback_font
	var who := "%s %s" % [c.get("surname", ""), c.get("given_name", "")]
	if who.strip_edges() == "":
		who = "(a name is chosen by fate)"
	_preview_box.draw_string(font, Vector2(10, 22), who, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.12, 0.08, 0.05))
	_preview_box.draw_string(font, Vector2(10, 42), "%s, %d" % [GameSetup.ROLES[c.get("role", "outer")]["name"], int(c.get("age", 17))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))


func _save() -> void:
	saved.emit(GameSetup.normalised(c))
