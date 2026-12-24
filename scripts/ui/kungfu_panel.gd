extends PanelContainer
## Your kung fu (U): the techniques you know and which you bring to a fight, the lessons you have
## not finished, and a bench for putting together one of your own from pieces you have mastered.
## Everything chosen here goes through play_mode act(), so a save replays it.

const Style = preload("res://scripts/ui/ui_style.gd")
const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Learning = preload("res://scripts/kungfu/learning.gd")
const Stats = preload("res://scripts/kungfu/tech_stats.gd")
const Puppet = preload("res://scripts/battle/battle_puppet.gd")
const Fighter3D = preload("res://scripts/battle/battle_fighter_3d.gd")
const DIM := Color(1, 1, 1, 0.6)
const HEAD := Color(0.9, 0.8, 0.5)
const SLOTS := [["stance", "Stance"], ["step", "Step"], ["strike", "Strike"], ["qi", "Qi"], ["flaw", "What it gives away"]]

var sim
var ui
var pieces := {}              # what is on the bench
var _list: VBoxContainer
var _bench: VBoxContainer
var _choices := {}            # slot -> OptionButton
var _name: LineEdit
var _make: Button
var _about: RichTextLabel
var _why: Label
var _stage: SubViewport
var _model
var _shown := {}              # the technique on the stage
var _armed := false
var _beat := 0.0
var _rng := RandomNumberGenerator.new()
var _incoming := ""           # waiting for you to say which technique it replaces


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Style.INK, 1.0)
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	add_theme_stylebox_override("panel", sb)
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(980, 600)
	offset_left = -490
	offset_right = 490
	offset_top = -300
	offset_bottom = 300
	var all := VBoxContainer.new()
	add_child(all)
	var head := HBoxContainer.new()
	all.add_child(head)
	var title := Style.label("Your kung fu (U to close)", 18, HEAD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Style.button("X", false)
	close.pressed.connect(toggle)
	head.add_child(close)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(cols)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 430.0
	cols.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	right.add_child(top)
	top.add_child(_build_stage())
	_about = Style.rich()
	_about.custom_minimum_size = Vector2(270, 230)
	_about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_about)
	_bench = VBoxContainer.new()
	right.add_child(_bench)
	_build_bench()
	z_index = 1000      # over the passing notices
	visible = false


func toggle() -> void:
	visible = not visible
	_incoming = ""
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if visible:
		move_to_front()
		_dress(_shown.get("blade", false))
		refresh()


func _player():
	return sim.mode.player if sim != null and sim.mode != null else null


# ---------------------------------------------------------------- the stage

## A small lit yard with your own character on it, showing whichever technique is picked.
func _build_stage() -> Control:
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = Vector2(230, 230)
	frame.stretch = true
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.size = Vector2i(230, 230)
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	frame.add_child(_stage)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.13, 0.11, 0.10)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.75, 0.75, 0.85)
	world.environment.ambient_light_energy = 0.7
	_stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.2
	_stage.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.25
	disc.bottom_radius = 1.25
	disc.height = 0.1
	floor_mesh.mesh = disc
	floor_mesh.position.y = -0.06
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.36, 0.33, 0.29)
	floor_mesh.material_override = stone
	_stage.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.5
	cam.rotation_degrees = Vector3(-Fighter3D.PITCH, 0, 0)
	cam.position = Vector3(0, 0.85, 0) + cam.basis.z * 8.0
	_stage.add_child(cam)
	return frame


func _dress(blade: bool) -> void:
	_armed = blade
	if _model != null:
		_model.queue_free()
		_model = null
	var p = _player()
	if p == null:
		return
	var hand = sim.gear.hand_of(p)
	var pu = Puppet.new()
	pu.setup(p, int(sim.season_seed), int(p.id), {})
	if pu.art != null and Fighter3D.has_battle_art(str(pu.art.look.get("body", ""))):
		_model = Fighter3D.new()
		_stage.add_child(_model)
		var layers: Array = pu.art.layers.map(func(l): return {"name": str(l["part"]["name"]), "palette": str(l["palette"])})
		_model.setup_disciple(str(pu.art.look.body), layers, "enemy", blade, hand.get("spec", {}) if hand != null and hand.kind == "sword" else {})
	pu.free()


func _process(delta: float) -> void:
	if not visible or _model == null or _shown.is_empty():
		return
	_beat -= delta
	if _beat <= 0.0:
		_beat = 1.9
		_model.strike({"kind": "sword" if _shown.blade else "kungfu", "anim": _shown.anim, "stance": _shown.stance_anim}, _rng)


func show_tech(t: Dictionary, made := true) -> void:
	_shown = t
	_beat = 0.35
	if bool(t.blade) != _armed:
		_dress(t.blade)
	if _model != null and t.has("stance_anim"):
		_model.set_stance(t.stance_anim)
	var tier := Tech.tier_of(t)
	_about.text = "[b][color=%s]%s[/color][/b]  %s\n%s\n\n%s" % [tier.colour if made else "#ffffff", t.name, t.hz,
		("%s %s: %s" % [tier.hz, tier.name, tier.text]) if made else "Not made yet. How good it is depends on you, the moment and luck.", Tech.describe(t)]
	if made and not Learning.find(sim, _player(), t.id).is_empty():
		_about.text += "\n\n[color=#b0a890]%s[/color]" % _origin(t)


func _origin(t: Dictionary) -> String:
	if int(t.get("by", -1)) == _player().id:
		return "You made this."
	if t.has("from") and sim.by_id.has(int(t.from)):
		return "%s taught you this." % sim.by_id[int(t.from)].short_name()
	if t.get("copied", false):
		return "You copied this by watching. The flaw is wider than it should be."
	return "Taught by your school, the %s." % Tech.pool(int(sim.season_seed), Learning._style(_player())).school


# ---------------------------------------------------------------- what you know

func refresh() -> void:
	var p = _player()
	if not visible or p == null:
		return
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var known: Array = Learning.knows(sim, p)
	var brought: Array = Learning.carried(sim, p).map(func(t): return t.id)
	var room := Tech.room(float(p.skills.get("scripture", 0.3)))
	var coming := Learning.find(sim, p, _incoming)
	for blade in [false, true]:
		var mine := known.filter(func(t): return t.blade == blade)
		var used: int = mine.filter(func(t): return brought.has(t.id)).size()
		mine.sort_custom(func(a, b): return [int(a.tier), a.name] > [int(b.tier), b.name])
		_list.add_child(Style.label("%s: %d of %d places used" % ["With a blade" if blade else "Bare hands", used, room], 15, HEAD))
		if not coming.is_empty() and coming.blade == blade:
			_list.add_child(_wrapped("All %d places are full. Which one should %s replace?" % [room, coming.name], Color(1, 0.75, 0.5)))
		for t in mine:
			var row := HBoxContainer.new()
			_list.add_child(row)
			row.add_child(_slot_button(t, brought.has(t.id), used >= room, coming))
			var pick := Style.button("%s  %s" % [Tech.tier_of(t).hz, t.name], false)
			pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
			pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pick.clip_text = true
			pick.tooltip_text = t.name
			pick.add_theme_color_override("font_color", Color(Tech.tier_of(t).colour))
			pick.pressed.connect(show_tech.bind(t))
			row.add_child(pick)
			var c := Stats.card(t)
			_list.add_child(_wrapped("%s%s, %d%% damage, %d qi" % [c.type, "" if c.effect == "" else ", %s" % c.effect.to_lower(), c.damage, c.cost], DIM))
	if not p.kungfu_half.is_empty():
		_list.add_child(Style.label("Half learned", 15, HEAD))
		for id in p.kungfu_half:
			var h: Dictionary = p.kungfu_half[id]
			_list.add_child(_wrapped("%s: %d%%" % [h.tech.name, int(float(h.p) * 100.0)], Color(Tech.tier_of(h.tech).colour)))
	_list.add_child(_wrapped("To learn one, talk to somebody: Get action, Request, Teach a technique. To teach one: Terms, Offer, Teach a technique. Coins, favours and a technique of your own all help. Training finishes what you half know.", DIM))
	_fill_bench()
	if _shown.is_empty() and not known.is_empty():
		known.sort_custom(func(a, b): return [int(a.tier), a.name] > [int(b.tier), b.name])
		show_tech(known[0])


func _wrapped(text: String, color: Color) -> Label:
	var l := Style.label(text, 13, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 400.0
	return l


## Equip, Unequip, or Replace while another technique waits for a place.
func _slot_button(t: Dictionary, on: bool, full: bool, coming: Dictionary) -> Button:
	var b: Button
	if not coming.is_empty() and coming.blade == t.blade and on:
		b = Style.button("Replace", false)
		b.pressed.connect(_equip.bind(coming.id, t.id))
	elif t.id == _incoming:
		b = Style.button("Cancel", false)
		b.pressed.connect(_wait_for.bind(""))
	elif on:
		b = Style.button("Unequip", false)
		b.tooltip_text = "You bring this to a fight. Leave it at home instead."
		b.add_theme_color_override("font_color", HEAD)
		b.pressed.connect(func(): sim.mode.act("kungfu_unequip", [t.id]); refresh())
	else:
		b = Style.button("Equip", false)
		b.tooltip_text = "Every place is full: you choose which one it replaces." if full else "Bring this to a fight."
		b.pressed.connect(_wait_for.bind(t.id) if full else _equip.bind(t.id, ""))
	b.custom_minimum_size.x = 84.0
	return b


func _wait_for(id: String) -> void:
	_incoming = id
	refresh()


func _equip(id: String, instead: String) -> void:
	sim.mode.act("kungfu_equip", [id, instead])
	_wait_for("")


# ---------------------------------------------------------------- making your own

func _build_bench() -> void:
	_bench.add_child(Style.label("Put one together", 15, HEAD))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	_bench.add_child(grid)
	for s in SLOTS:
		grid.add_child(Style.label(s[1], 14))
		var o := OptionButton.new()
		o.focus_mode = Control.FOCUS_NONE
		o.custom_minimum_size.x = 340.0
		o.clip_text = true
		o.item_selected.connect(func(i): _pick(s[0], str(o.get_item_metadata(i))))
		grid.add_child(o)
		_choices[s[0]] = o
	grid.add_child(Style.label("Its name", 14))
	_name = LineEdit.new()
	_name.max_length = 40
	_name.text_changed.connect(func(_t): _preview())
	grid.add_child(_name)
	_why = _wrapped("", Color(1, 0.75, 0.5))
	_bench.add_child(_why)
	_make = Style.button("Work on it for an hour", false)
	_make.pressed.connect(_begin)
	_bench.add_child(_make)


## What the piece is called, and what it really does.
func _label_for(slot: String, id: String) -> String:
	var r := Data.row(Learning.LISTS.get(slot, "flaws"), id)
	var title: String = {"flaw": str(r.get("text", "")), "qi": id}.get(slot, str(r.get("name", "")))
	if slot == "strike":
		title += " (%s)" % ("blade" if r.hands == "blade" else "hands")
	return "%s: %s" % [title.left(1).to_upper() + title.substr(1), Stats.piece_text(slot, id)]


func _fill_bench() -> void:
	var have := Learning.mastered(sim, _player())
	for s in SLOTS:
		var ids: Array = Learning.flaws_for(pieces) if s[0] == "flaw" else have[s[0]]
		var o: OptionButton = _choices[s[0]]
		o.clear()
		if not pieces.get(s[0], "") in ids:
			pieces[s[0]] = ids[0] if not ids.is_empty() else ""
		for id in ids:
			o.add_item(_label_for(s[0], id))
			o.set_item_metadata(o.item_count - 1, id)
			if id == pieces[s[0]]:
				o.select(o.item_count - 1)
	_check()


func _pick(slot: String, id: String) -> void:
	pieces[slot] = id
	_fill_bench()
	_preview()


func _check() -> void:
	var p = _player()
	var wrong := Learning.problem(sim, p, pieces)
	if wrong == "" and (p.is_down() or p.fight != null):
		wrong = "Not now."
	_why.text = wrong
	_make.disabled = wrong != ""
	if not pieces.values().has(""):
		_name.placeholder_text = Learning.draft(pieces).name


func _preview() -> void:
	if not pieces.values().has(""):
		show_tech(Learning.draft(pieces, _name.text), false)


func _begin() -> void:
	sim.mode.act("kungfu_make", [pieces.duplicate(), _name.text])
	_name.text = ""
	toggle()
