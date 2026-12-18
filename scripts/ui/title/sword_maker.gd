extends PanelContainer
## The sword maker: hand-make a sword from exchangeable parts, like the character maker does for
## people. Every setting can be picked by hand or rolled with its own die, and "Roll everything"
## rolls the lot:
##   name · blade shape, length, thickness, metal · guard, guard metal, grip, grip colour, jewel,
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
const BladeShapes = preload("res://scripts/items/blade_shapes.gd")

## [key, label, table] in the order they are shown, by section.
const SECTIONS := [
	["The blade", [["style", "Kind", "STYLES"], ["body", "Body", "BODIES"], ["tip", "Tip", "TIPS"], ["length", "Length", "SLIDER"],
		["width", "Thickness", "SLIDER"], ["metal", "Metal", "METALS"]]],
	["The hilt", [["guard", "Guard", "GUARDS"], ["guard_metal", "Guard metal", "GUARD_METALS"], ["grip", "Grip", "GRIPS"],
		["wrap", "Grip colour", "WRAPS"], ["jewel", "Jewel", "JEWELS"], ["tassel", "Tassel", "TASSELS"], ["silk", "Tassel colour", "SILKS"]]],
	["The scabbard (鞘)", [["lacquer", "Finish", "LACQUERS"], ["fittings", "Bands", "GUARD_METALS"]]],
	["Quality", [["grade", "Quality", "GRADES"]]],
]
## Which legendary blade form (blade.gd FORMS) each shape becomes.
const STYLE_BLADE_FORM := {"jian": "jian", "dao": "dao", "liuye": "liuye", "dadao": "great", "needle": "needle", "flame": "whip",
	"hook": "hook", "oxtail": "dao", "zhanmadao": "great", "butterfly": "twin"}

var s: Dictionary = {}          # the sword being made
var _fields := {}
var _name_edit: LineEdit
var _desc: RichTextLabel
var _preview: Control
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
				h.min_value = 0.7
				h.max_value = 1.4
				h.step = 0.01
				h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.value_changed.connect(_slid.bind(key))
				ctl = h
			else:
				var o := OptionButton.new()
				var keys: Array = _keys(p[2])
				if key in ["tassel", "jewel"]:
					keys = [""] + keys
				for k in keys:
					var label: String = "none" if k == "" else str(k).replace("_", " ")
					if p[2] == "BODIES":
						label = BladeShapes.body_name(k)
					elif p[2] == "TIPS":
						label = BladeShapes.tip_name(k)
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
	var rk := OptionButton.new()
	for k in ["", "lesser", "great", "heaven"]:
		rk.add_item("(fate decides)" if k == "" else str(Blade.RANKS[k]["name"]))
		rk.set_item_metadata(rk.item_count - 1, k)
	_fields["rank"] = rk
	rk.item_selected.connect(func(_i): _roll_history())
	_history_box.add_child(_row("Rank", rk, _roll_hist_field.bind("rank")))
	for k in ["extra", "extra2"]:
		var ox := OptionButton.new()
		for x in [""] + Blade.EXTRAS.keys():
			ox.add_item("(fate decides)" if x == "" else str(Blade.EXTRAS[x]["word"]))
			ox.set_item_metadata(ox.item_count - 1, x)
			if x != "":
				ox.set_item_tooltip(ox.item_count - 1, str(Blade.EXTRAS[x]["note"]))
		_fields[k] = ox
		ox.item_selected.connect(func(_i): _roll_history())
		_history_box.add_child(_row("Oddity" if k == "extra" else "Second oddity", ox, _roll_hist_field.bind(k)))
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
	_preview = Control.new()
	_preview.custom_minimum_size = Vector2(420, 260)
	_preview.draw.connect(_draw_preview)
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
		"JEWELS": return SwordSmith.JEWELS.keys()
		"TASSELS": return SwordSmith.TASSELS
		"SILKS": return SwordSmith.SILKS.keys()
		"LACQUERS": return SwordSmith.LACQUERS.keys()
		"BODIES": return BladeShapes.body_ids()
		"TIPS": return BladeShapes.tip_ids()
	return SwordSmith.GRADES.keys()


## Starts editing a sword (a copy: nothing changes until Save).
func edit(sword: Dictionary) -> void:
	s = sword.duplicate(true)
	if not s.has("style"):
		s["style"] = SwordSmith.FORM_STYLE.get(str(s.get("form", "jian")), "jian")
	if str(s.get("body", "")) == "":
		_default_shape()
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


## A kind of sword's usual body and tip (sword_smith.gd STYLE_SHAPES).
func _default_shape() -> void:
	var st: Dictionary = SwordSmith.STYLE_SHAPES.get(str(s.get("style", "jian")), {})
	s["body"] = str(st.get("body", ""))
	s["tip"] = str(st.get("tip", ""))


func _slid(v: float, key: String) -> void:
	if _building:
		return
	s[key] = v
	_changed()


func _picked(i: int, key: String) -> void:
	s[key] = _fields[key].get_item_metadata(i)
	if key == "style":
		_default_shape()
		_building = true
		_show("body")
		_show("tip")
		_building = false
	if key in ["body", "tip"] and s.has("legend"):
		_roll_history()   # a new body or tip fights differently: the blade's story is rolled again
		return
	if key == "grade":
		if s["grade"] == "legendary" and not s.has("legend"):
			_roll_history()
			return
		if s["grade"] != "legendary":
			s.erase("legend")
			s["glow"] = ""
			s.erase("broken")
			s.erase("kind_name")
	_changed()


## One die: a fresh random value for one setting (the rest stay as they are).
func _roll_one(key: String) -> void:
	match key:
		"length", "width":
			s[key] = snappedf(_rng.randf_range(0.75, 1.3), 0.01)
		"grade":
			s["grade"] = str(SwordSmith._pick(_rng, SwordSmith.GRADES))
		"jewel", "tassel":
			var ks: Array = _keys("JEWELS" if key == "jewel" else "TASSELS")
			s[key] = "" if _rng.randf() < 0.25 else str(SwordSmith._pick(_rng, ks))
		_:
			var o: OptionButton = _fields[key]
			s[key] = str(o.get_item_metadata(_rng.randi_range(0, o.item_count - 1)))
	if key == "style":
		_default_shape()
	_building = true
	_show(key)
	_show("body")
	_show("tip")
	_building = false
	if key == "grade":
		_picked(_fields["grade"].selected, "grade")
		return
	if key in ["style", "metal", "body", "tip"] and s.has("legend"):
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
		for k in ["power", "power2", "rank", "extra", "extra2", "spirit_kind", "spirit_nature"]:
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
	var extras: Array = []
	for k in ["extra", "extra2"]:
		var x := _opt(k)
		if x != "" and not extras.has(x):
			extras.append(x)
	var rank := _opt("rank")
	var opts := {"tier": rank if rank != "" else "great", "form": STYLE_BLADE_FORM.get(str(s.get("style", "jian")), "jian"),
		"aspects": aspects, "extras": extras, "spirit_kind": _opt("spirit_kind"), "spirit_nature": _opt("spirit_nature")}
	if str(s.get("body", "")) != "":
		opts["body"] = s["body"]
	if str(s.get("tip", "")) != "":
		opts["tip"] = s["tip"]
	var mat: String = SwordSmith.METALS.get(str(s.get("metal", "steel")), SwordSmith.METALS["steel"])["blade"]
	if mat != "":
		opts["material"] = mat
	var it = BladeForge.generate(_rng, 0, opts)
	var b = it.blade
	s["legend"] = b.to_dict()
	# Its layers show on the sword: rings, a hooked tip, frost along the edge.
	s["deco"] = Array(b.look.get("deco", [])).duplicate()
	s["broken"] = b.broken_parts()
	s["kind_name"] = b.kind_name
	s["body"] = b.body_shape
	s["tip"] = b.tip_shape
	for k in ["guard", "grip", "lacquer"]:
		if b.look.has(k):
			s[k] = b.look[k]
	s["name"] = b.blade_name
	s["glow"] = b.glow.to_html(false) if b.primary_aspect() != "" else ""
	var lj: String = SwordSmith.ASPECT_JEWEL.get(b.primary_aspect(), "")
	if lj != "" and str(s.get("jewel", "")) == "":
		s["jewel"] = lj
	_building = true
	_show("grade")
	_show("jewel")
	_show("body")
	_show("tip")
	_name_edit.text = s["name"]
	_building = false
	_changed()


func _changed() -> void:
	if _building or _desc == null:
		return
	_history_box.modulate = Color(1, 1, 1, 1.0 if str(s.get("grade", "")) == "legendary" else 0.55)
	var nm: String = str(s.get("name", ""))
	var d := SwordSmith.describe(s)
	var text := "[b][color=#ffd060]%s[/color][/b]\n%s%s.\n" % [nm if nm != "" else "(the smith will name it)", d.substr(0, 1).to_upper(), d.substr(1)]
	if s.has("legend"):
		var b = Blade.from_dict(s["legend"])
		text += "\n[color=#ffd060]%s[/color] (%s)\n%s\n" % [b.kind_name, Blade.RANKS[b.rank]["name"], b.describe()]
		text += "\n%s\n" % b.description()
		text += "\n[b]Techniques:[/b] %s\n" % ", ".join(PackedStringArray(b.move_names()))
		if not b.banes.is_empty():
			var bn: Array = []
			for x in b.banes:
				bn.append(Blade.BANES[x]["name"])
			text += "[b]Hidden flaws:[/b] weaker against %s (nobody in the Season knows yet)\n" % ", ".join(PackedStringArray(bn))
		if not b.counters.is_empty():
			text += "[b]Beasts fear it:[/b] it carries %s\n" % ", ".join(PackedStringArray(b.counters.map(func(c): return str(c).replace("_", " "))))
		if b.origin != "":
			text += "[b]Where it came from:[/b] it %s.\n" % b.origin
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
	var px: float = minf(16.0, (sz.x - 130.0) / (SwordArt.blade_len(s) + 1.0))
	SwordArt.draw_sword(_preview, s, Vector2(105, sz.y * 0.3), 0.0, px, _t)
	var L: float = (SwordArt.blade_len(s) + 0.8) * px
	SwordArt.draw_sheathed(_preview, s, Vector2(105, sz.y * 0.75), Vector2(105 + L, sz.y * 0.75), _t)
	var font := ThemeDB.fallback_font
	_preview.draw_string(font, Vector2(10, 18), "Drawn", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))
	_preview.draw_string(font, Vector2(10, sz.y * 0.55), "In its scabbard", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))
