extends PanelContainer
## The sword maker: hand-make a sword from exchangeable parts (blade shape, metal, guard, grip,
## tassel, scabbard), like the character maker does for people. Every part comes from the same
## tables the game rolls everyday swords from (scripts/items/sword_smith.gd), so a made sword is
## exactly the kind of thing the temple already holds. Swords ticked on the New Game screen are
## put on the temple's weapon rack when the Season starts.

signal saved(sword: Dictionary)
signal cancelled

const Style = preload("res://scripts/ui/ui_style.gd")
const SwordSmith = preload("res://scripts/items/sword_smith.gd")
const SwordArt = preload("res://scripts/items/sword_art.gd")

const PARTS := [
	["style", "Blade shape", "STYLES"],
	["metal", "Metal", "METALS"],
	["guard", "Guard", "GUARDS"],
	["guard_metal", "Guard metal", "GUARD_METALS"],
	["grip", "Grip", "GRIPS"],
	["wrap", "Grip colour", "WRAPS"],
	["jewel", "Jewel", "JEWELS"],
	["tassel", "Tassel", "TASSELS"],
	["silk", "Tassel colour", "SILKS"],
	["lacquer", "Scabbard", "LACQUERS"],
	["fittings", "Scabbard bands", "GUARD_METALS"],
	["grade", "Quality", "GRADES"],
]

var s: Dictionary = {}          # the sword being made
var _fields := {}
var _name_edit: LineEdit
var _desc: Label
var _preview: Control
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
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	outer.add_child(Style.label("Sword maker", 24, Style.GOLD))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(cols)

	var form := VBoxContainer.new()
	form.custom_minimum_size = Vector2(420, 0)
	form.add_theme_constant_override("separation", 6)
	cols.add_child(form)
	var nrow := HBoxContainer.new()
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (blank: the smith names it)"
	_name_edit.max_length = 40
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(t): s["name"] = t.strip_edges(); _changed())
	nrow.add_child(_name_edit)
	var dice := Button.new()
	dice.text = "Random sword"
	dice.pressed.connect(func(): edit(SwordSmith.forge(_rng, {"grade": str(s.get("grade", "fine"))})))
	nrow.add_child(dice)
	form.add_child(_row("Name", nrow))
	for p in PARTS:
		var o := OptionButton.new()
		var table = _table(p[2])
		var keys: Array = table if table is Array else table.keys()
		if p[0] == "tassel" or p[0] == "jewel":
			keys = [""] + keys
		if p[0] == "grade":
			keys = keys.filter(func(k): return k != "legendary")   # legendary blades come from the forge of history
		for k in keys:
			o.add_item("none" if k == "" else str(k).replace("_", " "))
			o.set_item_metadata(o.item_count - 1, k)
		o.item_selected.connect(_picked.bind(p[0]))
		_fields[p[0]] = o
		form.add_child(_row(p[1], o))
		if p[0] == "style":
			for sl in [["length", "Length"], ["width", "Thickness"]]:
				var h := HSlider.new()
				h.min_value = 0.7
				h.max_value = 1.4
				h.step = 0.01
				h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.value_changed.connect(_slid.bind(sl[0]))
				_fields[sl[0]] = h
				form.add_child(_row(sl[1], h))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_preview = Control.new()
	_preview.custom_minimum_size = Vector2(380, 300)
	_preview.draw.connect(_draw_preview)
	right.add_child(_preview)
	_desc = Style.label("", 14)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(380, 0)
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
	if s.is_empty():
		edit(SwordSmith.forge(_rng, {"grade": "fine"}))
	else:
		edit(s)


## Starts editing a sword (a copy: nothing changes until Save).
func edit(sword: Dictionary) -> void:
	s = sword.duplicate()
	if not is_node_ready():
		return
	_building = true
	for p in PARTS:
		var o: OptionButton = _fields[p[0]]
		o.select(0)
		for i in o.item_count:
			if str(o.get_item_metadata(i)) == str(s.get(p[0], "")):
				o.select(i)
	_name_edit.text = str(s.get("name", ""))
	_fields["length"].value = float(s.get("length", 1.0))
	_fields["width"].value = float(s.get("width", 1.0))
	_building = false
	_changed()


## The sword as saved: a smith's name if it was left blank, and a fresh description.
func finished() -> Dictionary:
	var out := s.duplicate()
	out["glow"] = ""
	if str(out.get("name", "")) == "":
		out["name"] = SwordSmith._name_for(_rng, out)
	out["desc"] = SwordSmith.describe(out)
	return out


func _table(n: String):
	match n:
		"STYLES": return SwordSmith.STYLES
		"GRIPS": return SwordSmith.GRIPS
		"JEWELS": return SwordSmith.JEWELS
		"METALS": return SwordSmith.METALS
		"GUARDS": return SwordSmith.GUARDS
		"GUARD_METALS": return SwordSmith.GUARD_METALS
		"WRAPS": return SwordSmith.WRAPS
		"TASSELS": return SwordSmith.TASSELS
		"SILKS": return SwordSmith.SILKS
		"LACQUERS": return SwordSmith.LACQUERS
	return SwordSmith.GRADES


func _row(title: String, ctl: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	var l := Style.label(title, 14)
	l.custom_minimum_size = Vector2(120, 0)
	r.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(ctl)
	return r


func _slid(v: float, key: String) -> void:
	if _building:
		return
	s[key] = v
	_changed()


func _picked(i: int, key: String) -> void:
	s[key] = _fields[key].get_item_metadata(i)
	if key == "style":
		s["form"] = SwordSmith.STYLES[s["style"]]["form"]   # the sprite-sheet shape closest to it
	_changed()


func _changed() -> void:
	if _building or _desc == null:
		return
	var nm: String = str(s.get("name", ""))
	var d := SwordSmith.describe(s)
	_desc.text = "%s\n%s%s." % [nm if nm != "" else "(the smith will name it)", d.substr(0, 1).to_upper(), d.substr(1)]
	_preview.queue_redraw()


func _process(delta: float) -> void:
	if visible and _preview != null:
		_t += delta
		_preview.queue_redraw()


## The sword drawn bare and in its scabbard, big, from the same drawing code the game uses.
func _draw_preview() -> void:
	var sz := _preview.size
	_preview.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.93, 0.89, 0.8))
	var px: float = minf(sz.x / 30.0, 15.0)
	SwordArt.draw_sword(_preview, s, Vector2(sz.x * 0.3, sz.y * 0.3), 0.0, px, _t)
	var L: float = (SwordArt.blade_len(s) + 0.8) * px
	SwordArt.draw_sheathed(_preview, s, Vector2(sz.x * 0.3, sz.y * 0.72), Vector2(sz.x * 0.3 + L, sz.y * 0.72), _t)
	var font := ThemeDB.fallback_font
	_preview.draw_string(font, Vector2(10, 20), "Drawn", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))
	_preview.draw_string(font, Vector2(10, sz.y * 0.55), "In its scabbard (鞘)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.3, 0.2, 0.1))
