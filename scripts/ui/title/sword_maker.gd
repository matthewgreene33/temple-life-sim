extends PanelContainer
## The sword maker: hand-make a sword from exchangeable parts, like the character maker does for
## people. Every setting can be picked by hand or rolled with its own die, and "Roll everything"
## rolls the lot:
##   name · blade shape, length, width, metal and inlay · guard, guard metal, grip, grip colour,
##   tassel, tassel colour · scabbard finish and bands · quality
## A legendary sword also gets a history: its powers, who (if anyone) lives in it, and a lineage
## rolled by the same forge that makes the Season's legendary blades (scripts/items/blade_forge.gd).
##
## Swords ticked on the New Game screen join the Season: everyday ones wait on the weapon rack,
## legendary ones arrive on the back of someone in the cast (scripts/items/gear.gd).

signal saved(sword: Dictionary)
signal cancelled

const Style = preload("res://scripts/ui/ui_style.gd")
const SwordSmith = preload("res://scripts/items/sword_smith.gd")
const SwordArt = preload("res://scripts/items/sword_art.gd")
const BladeForge = preload("res://scripts/items/blade_forge.gd")
const Blade = preload("res://scripts/items/blade.gd")
const SwordSpirit = preload("res://scripts/items/sword_spirit.gd")

## [key, label, table] in the order they are shown, by section.
const SECTIONS := [
	["The blade", [["style", "Shape", "STYLES"], ["length", "Length", "SLIDER"], ["width", "Width", "SLIDER"], ["metal", "Metal", "METALS"],
		["motif", "Inlay motif", "MOTIFS"]]],
	["The hilt", [["guard", "Guard", "GUARDS"], ["guard_metal", "Guard metal", "GUARD_METALS"], ["grip", "Grip", "GRIPS"],
		["wrap", "Grip colour", "WRAPS"], ["tassel", "Tassel", "TASSELS"], ["silk", "Tassel colour", "SILKS"]]],
	["The scabbard (鞘)", [["lacquer", "Finish", "LACQUERS"], ["fittings", "Bands", "GUARD_METALS"]]],
	["Quality", [["grade", "Quality", "GRADES"]]],
]
## Which legendary blade form (blade.gd FORMS) each shape becomes.
const STYLE_BLADE_FORM := {"jian": "jian", "dao": "dao", "liuye": "dao", "dadao": "great", "needle": "needle", "flame": "whip",
	"hook": "fan", "oxtail": "dao", "zhanmadao": "great", "butterfly": "twin", "long_jian": "great", "dragon_spine": "whip",
	"goose_quill": "dao", "slicing": "dao", "straight_dao": "dao", "ring_dao": "dao", "moon_fang": "dao"}

var s: Dictionary = {}          # the sword being made
var _fields := {}
var _name_edit: LineEdit
var _desc: RichTextLabel
var _preview: Control
var _gem_picker: OptionButton
var _gem_status: Label
var _dragged_gem := -1
var _history_box: VBoxContainer
var _rng := RandomNumberGenerator.new()
var _building := false
var _t := 0.0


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
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)
	var head := HBoxContainer.new()
	head.add_child(Style.label("Sword maker", 24, Style.GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var all := Button.new()
	all.text = "Roll everything"
	all.pressed.connect(_roll_all)
	head.add_child(all)
	outer.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(cols)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(scroll)
	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 4)
	scroll.add_child(form)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (or roll one)"
	_name_edit.max_length = 60
	_name_edit.text_changed.connect(func(t): s["name"] = t.strip_edges(); _changed())
	form.add_child(_row("Name", _name_edit, _roll_name))
	for sec in SECTIONS:
		form.add_child(Style.label(sec[0], 16, Style.GOLD))
		for p in sec[1]:
			var key: String = p[0]
			var ctl: Control
			if p[2] == "SLIDER":
				var h := HSlider.new()
				h.min_value = SwordSmith.MIN_SIZE
				h.max_value = SwordSmith.MAX_LENGTH if key == "length" else SwordSmith.MAX_WIDTH
				h.step = 0.01
				h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.value_changed.connect(_slid.bind(key))
				ctl = h
			else:
				var o := OptionButton.new()
				var keys: Array = _keys(p[2])
				if key == "tassel":
					keys = [""] + keys
				for k in keys:
					var label := "None" if k == "" else str(k).replace("_", " ").capitalize()
					if key == "style":
						label = SwordSmith.STYLES[k]["name"]
					o.add_item(label)
					o.set_item_metadata(o.item_count - 1, k)
				o.item_selected.connect(_picked.bind(key))
				ctl = o
			_fields[key] = ctl
			form.add_child(_row(p[1], ctl, _roll_one.bind(key)))

	# History (legendary swords only).
	_history_box = VBoxContainer.new()
	_history_box.add_theme_constant_override("separation", 4)
	form.add_child(_history_box)
	_history_box.add_child(Style.label("History (legendary blades)", 16, Style.GOLD))
	for k in ["power", "power2"]:
		var o := OptionButton.new()
		for a in [""] + Blade.ASPECTS.keys():
			o.add_item("(fate decides)" if a == "" else str(a) + ": " + str(Blade.ASPECTS[a]["desc"]))
			o.set_item_metadata(o.item_count - 1, a)
		_fields[k] = o
		o.item_selected.connect(func(_i): _roll_history())
		_history_box.add_child(_row("Power" if k == "power" else "Second power", o, _roll_hist_field.bind(k)))
	var sk := OptionButton.new()
	for k in ["", "none", "beast", "master"]:
		sk.add_item({"": "(fate decides)", "none": "nobody", "beast": "a sealed creature", "master": "an old master's memory"}[k])
		sk.set_item_metadata(sk.item_count - 1, k)
	_fields["spirit_kind"] = sk
	sk.item_selected.connect(func(_i): _roll_history())
	_history_box.add_child(_row("Lives in it", sk, _roll_hist_field.bind("spirit_kind")))
	var sn := OptionButton.new()
	for k in [""] + SwordSpirit.NATURES.keys():
		sn.add_item("(fate decides)" if k == "" else str(SwordSpirit.NATURES[k]["desc"]))
		sn.set_item_metadata(sn.item_count - 1, k)
	_fields["spirit_nature"] = sn
	sn.item_selected.connect(func(_i): _roll_history())
	_history_box.add_child(_row("Its nature", sn, _roll_hist_field.bind("spirit_nature")))
	var rh := Button.new()
	rh.text = "Roll a new history"
	rh.pressed.connect(_roll_history)
	_history_box.add_child(rh)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var gem_row := HBoxContainer.new()
	gem_row.add_child(Style.label("Gem", 14))
	_gem_picker = OptionButton.new()
	for stone in SwordSmith.JEWELS:
		_gem_picker.add_item(stone.replace("_", " ").capitalize())
		_gem_picker.set_item_metadata(_gem_picker.item_count - 1, stone)
	gem_row.add_child(_gem_picker)
	var clear_gems := Button.new()
	clear_gems.text = "Clear gems"
	clear_gems.pressed.connect(func():
		s["gems"] = []
		_changed())
	gem_row.add_child(clear_gems)
	right.add_child(gem_row)
	_gem_status = Style.label("Click the sword to add a gem. Drag to move it. Right-click to remove it.", 12)
	_gem_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_gem_status)
	_preview = Control.new()
	_preview.custom_minimum_size = Vector2(420, 260)
	_preview.draw.connect(_draw_preview)
	_preview.gui_input.connect(_gem_input)
	right.add_child(_preview)
	_desc = Style.rich()
	_desc.custom_minimum_size = Vector2(420, 220)
	_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_desc)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(110, 38)
	cancel.pressed.connect(func(): cancelled.emit())
	bottom.add_child(cancel)
	var ok := Button.new()
	ok.text = "Save sword"
	ok.custom_minimum_size = Vector2(160, 38)
	ok.pressed.connect(func(): saved.emit(finished()))
	bottom.add_child(ok)
	outer.add_child(bottom)
	edit(s if not s.is_empty() else SwordSmith.forge(_rng, {"grade": "fine"}))


func _keys(table: String) -> Array:
	match table:
		"STYLES": return SwordSmith.STYLES.keys()
		"METALS": return SwordSmith.METALS.keys()
		"GUARDS": return SwordSmith.GUARDS.keys()
		"GUARD_METALS": return SwordSmith.GUARD_METALS.keys()
		"GRIPS": return SwordSmith.GRIPS.keys()
		"WRAPS": return SwordSmith.WRAPS.keys()
		"MOTIFS": return SwordSmith.MOTIFS
		"TASSELS": return SwordSmith.TASSELS
		"SILKS": return SwordSmith.SILKS.keys()
		"LACQUERS": return SwordSmith.LACQUERS.keys()
	return SwordSmith.GRADES.keys()


## Starts editing a sword (a copy: nothing changes until Save).
func edit(sword: Dictionary) -> void:
	s = SwordSmith.normalised(sword)
	_dragged_gem = -1
	if not s.has("style"):
		s["style"] = SwordSmith.FORM_STYLE.get(str(s.get("form", "jian")), "jian")
	if not is_node_ready():
		return
	_building = true
	for sec in SECTIONS:
		for p in sec[1]:
			_show(p[0])
	_name_edit.text = str(s.get("name", ""))
	_building = false
	_changed()


func _show(key: String) -> void:
	var c = _fields.get(key)
	if c is HSlider:
		c.value = float(s.get(key, 1.0))
		c.tooltip_text = "%.0f%%" % (c.value * 100.0)
	elif c is OptionButton:
		c.select(0)
		for i in c.item_count:
			if str(c.get_item_metadata(i)) == str(s.get(key, "")):
				c.select(i)


## The sword as saved: a name if it was left blank, and a fresh description.
func finished() -> Dictionary:
	var out := s.duplicate(true)
	if str(out.get("name", "")) == "":
		out["name"] = SwordSmith._name_for(_rng, out)
	if out.has("legend"):
		out["legend"]["name"] = out["name"]
	out["form"] = SwordSmith.STYLES.get(str(out.get("style", "jian")), SwordSmith.STYLES["jian"])["form"]
	out["desc"] = SwordSmith.describe(out)
	return out


func _row(title: String, ctl: Control, roll: Callable) -> HBoxContainer:
	var r := HBoxContainer.new()
	var l := Style.label(title, 14)
	l.custom_minimum_size = Vector2(110, 0)
	r.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(ctl)
	var dice := Button.new()
	dice.text = "Roll"
	dice.tooltip_text = "Roll this one"
	dice.custom_minimum_size = Vector2(44, 0)
	dice.pressed.connect(roll)
	r.add_child(dice)
	return r


func _slid(v: float, key: String) -> void:
	if _building:
		return
	s[key] = v
	_fields[key].tooltip_text = "%.0f%%" % (v * 100.0)
	_changed()


func _picked(i: int, key: String) -> void:
	s[key] = _fields[key].get_item_metadata(i)
	if key == "grade":
		if s["grade"] == "legendary" and not s.has("legend"):
			_roll_history()
			return
		if s["grade"] != "legendary":
			s.erase("legend")
			s["glow"] = ""
	elif key in ["style", "metal"] and s.has("legend"):
		_roll_history()
		return
	_changed()


## One die: a fresh random value for one setting (the rest stay as they are).
func _roll_one(key: String) -> void:
	match key:
		"length", "width":
			var slider: HSlider = _fields[key]
			s[key] = snappedf(_rng.randf_range(slider.min_value, slider.max_value), 0.01)
		"grade":
			s["grade"] = str(SwordSmith._pick(_rng, SwordSmith.GRADES))
		"tassel":
			var ks: Array = _keys("TASSELS")
			s[key] = "" if _rng.randf() < 0.25 else str(SwordSmith._pick(_rng, ks))
		_:
			var o: OptionButton = _fields[key]
			s[key] = str(o.get_item_metadata(_rng.randi_range(0, o.item_count - 1)))
	_building = true
	_show(key)
	_building = false
	if key == "grade":
		_picked(_fields["grade"].selected, "grade")
		return
	if key in ["style", "metal"] and s.has("legend"):
		_roll_history()   # a new shape or metal is a different blade, with its own story
		return
	_changed()


func _roll_name() -> void:
	if s.has("legend"):
		var b = Blade.from_dict(s["legend"])
		s["name"] = BladeForge._make_name(_rng, b)
		s["legend"]["name"] = s["name"]
	else:
		var tmp := s.duplicate()
		if _rng.randf() < 0.6:
			tmp["grade"] = "masterwork"   # anyone may give their sword a proper name
		s["name"] = SwordSmith._name_for(_rng, tmp)
	_name_edit.text = s["name"]
	_changed()


func _roll_all() -> void:
	var r := _rng.randf()
	var grade := "legendary" if str(s.get("grade", "")) == "legendary" or r < 0.3 else ("masterwork" if r < 0.6 else "fine")
	edit(SwordSmith.forge(_rng, {"grade": grade}))
	if grade == "legendary":
		for k in ["power", "power2", "spirit_kind", "spirit_nature"]:
			_fields[k].select(0)
		_roll_history()


func _roll_hist_field(key: String) -> void:
	var o: OptionButton = _fields[key]
	o.select(_rng.randi_range(1, o.item_count - 1))
	_roll_history()


func _opt(key: String) -> String:
	var o: OptionButton = _fields[key]
	return str(o.get_item_metadata(o.selected)) if o.selected >= 0 else ""


## A legendary sword's story, from the forge of history, with whatever was picked by hand.
func _roll_history() -> void:
	s["grade"] = "legendary"
	var aspects: Array = []
	for k in ["power", "power2"]:
		var a := _opt(k)
		if a != "" and not aspects.has(a):
			aspects.append(a)
	var opts := {"tier": "great", "form": STYLE_BLADE_FORM.get(str(s.get("style", "jian")), "jian"),
		"material": SwordSmith.METALS.get(str(s.get("metal", "steel")), SwordSmith.METALS["steel"])["blade"],
		"aspects": aspects, "spirit_kind": _opt("spirit_kind"), "spirit_nature": _opt("spirit_nature")}
	var it = BladeForge.generate(_rng, 0, opts)
	var b = it.blade
	SwordSpirit.awaken(_rng, b, {"kind": opts["spirit_kind"], "nature": opts["spirit_nature"]})
	s["legend"] = b.to_dict()
	s["name"] = b.blade_name
	s["glow"] = b.glow.to_html(false) if b.primary_aspect() != "" else ""
	_building = true
	_show("grade")
	_name_edit.text = s["name"]
	_building = false
	_changed()


func _changed() -> void:
	if _building or _desc == null:
		return
	_gem_status.text = "%d/%d gems. Click to add, drag to move, right-click to remove." % [s["gems"].size(), SwordSmith.MAX_GEMS]
	_history_box.modulate = Color(1, 1, 1, 1.0 if str(s.get("grade", "")) == "legendary" else 0.55)
	var nm: String = str(s.get("name", ""))
	var d := SwordSmith.describe(s)
	var text := "[b][color=#ffd060]%s[/color][/b]\n%s%s.\n" % [nm.replace("[", "[lb]") if nm != "" else "(the smith will name it)", d.substr(0, 1).to_upper(), d.substr(1)]
	if s.has("legend"):
		var b = Blade.from_dict(s["legend"])
		text += "\n%s\n" % b.describe()
		var sp := SwordSpirit.spirit_text(b)
		text += "\n[color=#c0a0ff]%s[/color]\n" % (sp if sp != "" else "Nobody lives in it.")
		text += "\n%s\n\n[color=#a89a80]What really happened: %s[/color]\n" % [b.legend_told, b.legend_true]
		text += "\n[i]A legendary sword arrives on the back of someone in the cast.[/i]"
	else:
		text += "\n[i]It waits on the temple's weapon rack.[/i]"
	_desc.text = text
	_preview.queue_redraw()


func _process(delta: float) -> void:
	if visible and _preview != null:
		_t += delta
		_preview.queue_redraw()


## The sword drawn bare and in its scabbard, big, from the same drawing code the game uses.
func _draw_preview() -> void:
	var sz := _preview.size
	_preview.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.93, 0.89, 0.8))
	var px := _preview_scale()
	var origin := _preview_origin()
	SwordArt.draw_sword(_preview, s, origin, 0.0, px, _t)
	var L: float = (SwordArt.blade_len(s) + 0.8) * px
	var mouth := Vector2(origin.x, sz.y * 0.75)
	SwordArt.draw_sheathed(_preview, s, mouth, mouth + Vector2(L, 0), _t)
	var font := ThemeDB.fallback_font
	_preview.draw_string(font, Vector2(10, 18), "Drawn", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))
	_preview.draw_string(font, Vector2(10, sz.y * 0.55), "In its scabbard", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))


func _preview_origin() -> Vector2:
	return Vector2(_preview.size.x * 0.19, _preview.size.y * 0.31)


func _preview_scale() -> float:
	return minf(11.0, (_preview.size.x * 0.81 - 14.0) / 52.0)


func _gem_input(event: InputEvent) -> void:
	var gems: Array = s.get("gems", [])
	var scale := _preview_scale()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_dragged_gem = -1
		if not event.pressed or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			return
		var closest := -1
		var distance := 7.0
		for i in gems.size():
			var pos := _preview_origin() + SwordArt.gem_position(s, gems[i]) * scale
			var d: float = event.position.distance_to(pos)
			if d < distance:
				closest = i
				distance = d
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if closest >= 0:
				gems.remove_at(closest)
				_changed()
			return
		if closest >= 0:
			_dragged_gem = closest
		elif gems.size() < SwordSmith.MAX_GEMS:
			var stone: String = _gem_picker.get_selected_metadata()
			var gem := SwordArt.place_gem(s, (event.position - _preview_origin()) / scale, stone)
			if not gem.is_empty():
				gems.append(gem)
				s["gems"] = gems
				_dragged_gem = gems.size() - 1
				_changed()
	elif event is InputEventMouseMotion and _dragged_gem >= 0 and _dragged_gem < gems.size():
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_dragged_gem = -1
			return
		var gem := SwordArt.place_gem(s, (event.position - _preview_origin()) / scale, gems[_dragged_gem]["stone"])
		if not gem.is_empty():
			gems[_dragged_gem] = gem
			_changed()
