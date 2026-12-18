extends CanvasLayer
## The battle simulator (F6, or the debug menu): build two teams from the temple's own disciples
## and Great Beasts (Monster Builder beasts first), set their stats, and fight with the new ATB
## rules (atb_rules.gd, atb_battle.gd, docs/battle-system-design.md) in front of wherever you are
## standing. Practice only: it never changes the real people or the Season, and time stands
## still while it is open.
##
## Layout follows the design doc: your side in the lower left facing up and right, enemies in the
## upper right facing down and left. With the lit 3D view on, the fight happens in the live temple:
## the camera flies down low beside you (diorama_view.gd battle_focus) and the fighters stand on
## the real ground as depth sprites (battle_fighter_3d.gd). Otherwise (flat map, tests) it plays
## over a still of the screen: disciples drawn by the real DiscipleSprite2D on stand-in puppets
## (battle_puppet.gd), beasts as real generated Beast nodes on a one-spot map.

const R = preload("res://scripts/battle/atb_rules.gd")
const Battle = preload("res://scripts/battle/atb_battle.gd")
const Puppet = preload("res://scripts/battle/battle_puppet.gd")
const Fighter3D = preload("res://scripts/battle/battle_fighter_3d.gd")
const SwordSmith = preload("res://scripts/items/sword_smith.gd")
const Beast = preload("res://scripts/beast.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const Style = preload("res://scripts/ui/ui_style.gd")

const STAT_LABELS := {"breathing": "Breathing", "body": "Body hardening", "fighting": "Fighting",
	"striking": "Striking", "footwork": "Footwork", "stance": "Stance"}
const STAT_TIPS := {"breathing": "ATB fill speed", "body": "Part HP and total HP", "fighting": "Damage",
	"striking": "Precision and a little damage", "footwork": "Evasiveness and dodging", "stance": "Blocking and starting ATB"}
const SPEEDS := [0.5, 1.0, 3.0, 10.0]
const SPEED_NAMES := ["Slow", "Normal", "Fast", "Very fast"]

var sim                         # main.gd (may be null in tests that build it alone)
var T: Dictionary = R.default_tuning()
var setup := {}                 # {mode, terms, fire, allies: [spec], enemies: [spec]}
var battle = null
var need := {}
var running := true
var speed_i := 1
var _acc := 0.0
var _ev_seen := 0
var _turn := {}
var _nodes := {}                # fighter id -> {node, plate, hp, atb, kind}
var _was_speed := -1
var _hidden_layers: Array = []
var _rng := RandomNumberGenerator.new()
var _builder: Array = []        # Monster Builder specs
var _batch := {}
var _live := false              # the fight stands in the live 3D temple view
var _live_nodes: Array = []     # its fighters (in the 3D view's world, not under this layer)

var _back: TextureRect
var _shade: ColorRect
var _stage: Node2D
var _setup_box: Control
var _battle_ui: Control
var _plates: Control
var _decide: VBoxContainer
var _log: RichTextLabel
var _top_label: Label
var _act_box: HBoxContainer
var _play_btn: Button
var _speed_btn: Button
var _tune_box: Control
var _ally_list: VBoxContainer
var _enemy_list: VBoxContainer
var _mode_opt: OptionButton
var _terms_opt: OptionButton
var _fire_chk: CheckButton
var _batch_label: Label


func _ready() -> void:
	layer = 45
	_rng.randomize()
	T = R.load_tuning()
	_back = TextureRect.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_back)
	_shade = ColorRect.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0.03, 0.02, 0.04, 0.35)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_stage = Node2D.new()
	add_child(_stage)
	_plates = Control.new()
	_plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plates)
	_build_battle_ui()
	_build_setup()
	_build_tuning()
	visible = false


func is_open() -> bool:
	return visible


# ================================================================ open / close

## Opens over the current view: grabs what's on screen (the real spot in the temple) as the
## backdrop, stops time, and shows the team setup.
func open() -> void:
	if visible:
		return
	_was_speed = -1
	if sim != null and sim.get("speed_index") != null:
		_was_speed = sim.speed_index
		sim.speed_index = 0
	await _grab_backdrop()
	_builder = CustomMonsters.list()
	if setup.is_empty():
		setup = _default_setup()
	visible = true
	_show_setup()


func _exit_tree() -> void:
	_clear_stage()


func close() -> void:
	_clear_stage()
	_end_live()
	battle = null
	visible = false
	for l in _hidden_layers:
		if is_instance_valid(l):
			l.visible = true
	_hidden_layers.clear()
	if sim != null and _was_speed >= 0:
		sim.speed_index = _was_speed
		if sim.has_method("set_speed"):
			sim.set_speed(_was_speed)


func _grab_backdrop() -> void:
	_hidden_layers.clear()
	var root = get_tree().root if is_inside_tree() else null
	if root != null and DisplayServer.get_name() != "headless":
		for n in root.find_children("*", "CanvasLayer", true, false):
			if n != self and n.visible and n.layer > 0 and n != _diorama():
				n.visible = false
				_hidden_layers.append(n)
		await RenderingServer.frame_post_draw
		var img = get_viewport().get_texture().get_image()
		_back.texture = ImageTexture.create_from_image(img)
	else:
		var img = Image.create(64, 36, false, Image.FORMAT_RGB8)
		img.fill(Color(0.35, 0.32, 0.28))
		_back.texture = ImageTexture.create_from_image(img)


## The lit HD-2D view of the temple, when it is on: it stays in the backdrop (the UI does not).
func _diorama():
	return sim.get("diorama_view") if sim != null else null


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F6:
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif visible and event.keycode == KEY_ESCAPE:
		if _tune_box.visible:
			_tune_box.visible = false
		elif _battle_ui.visible:
			_show_setup()
		else:
			close()
		get_viewport().set_input_as_handled()


# ================================================================ teams

func _cast() -> Array:
	if sim == null or sim.get("cast") == null:
		return []
	return sim.cast.filter(func(d): return is_instance_valid(d))


func _player():
	if sim != null and sim.get("mode") != null and sim.mode != null:
		return sim.mode.get("player")
	return null


func _disciple_spec(side: String, who, control := "ai") -> Dictionary:
	var st = {}
	var realm = 0
	var nm = "Wandering disciple"
	if who != null:
		var sk: Dictionary = who.skills if who.get("skills") is Dictionary else {}
		st = {"breathing": float(sk.get("breathing", 0.3)), "body": float(sk.get("strength", 0.3)),
			"fighting": float(who.get("fighting") if who.get("fighting") != null else 0.3),
			"striking": float(sk.get("striking", 0.3)), "footwork": float(sk.get("footwork", 0.3)), "stance": float(sk.get("stance", 0.3))}
		realm = clampi(int(who.get("realm") if who.get("realm") != null else 0), 0, 3)
		nm = str(who.short_name()) if who.has_method("short_name") else str(who.get("given_name"))
	else:
		for s in R.STATS:
			st[s] = snappedf(clampf(0.35 + _rng.randf_range(-0.1, 0.1), 0.0, 1.0), 0.01)
	return {"kind": "disciple", "side": side, "who": who, "name": nm, "stats": st, "realm": realm,
		"weapon": "sword", "blade": "plain", "affection": 0.5, "control": control}


func _beast_spec(side: String, builder_i := -1) -> Dictionary:
	if builder_i < 0 and not _builder.is_empty():
		builder_i = _rng.randi_range(0, _builder.size() - 1)
	return {"kind": "beast", "side": side, "builder": builder_i, "seed": _rng.randi_range(1, 1 << 30)}


func _default_setup() -> Dictionary:
	var cast = _cast()
	var me = _player()
	var foe = null
	for d in cast:
		if d != me:
			foe = d
			break
	return {"mode": "duel", "terms": "any", "fire": false,
		"allies": [_disciple_spec("ally", me if me != null else (cast[0] if not cast.is_empty() else null), "player")],
		"enemies": [_disciple_spec("enemy", foe)]}


func _build_setup() -> void:
	var p = Style.panel(Color(0.06, 0.05, 0.07, 0.93))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 30
	p.offset_top = 24
	p.offset_right = -30
	p.offset_bottom = -24
	add_child(p)
	_setup_box = p
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var head = HBoxContainer.new()
	v.add_child(head)
	var t = Style.label("Battle simulator", 22, Style.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(Style.label("Practice only: nobody is really hurt and time stands still.  ", 13, Color(1, 1, 1, 0.6)))
	var tb = Style.button("Tuning", false)
	tb.pressed.connect(func(): _tune_box.visible = true; _refresh_tuning())
	head.add_child(tb)
	var cl = Style.button("Close (F6)", false)
	cl.pressed.connect(close)
	head.add_child(cl)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	row.add_child(Style.label("Fight:"))
	_mode_opt = OptionButton.new()
	for m in [["Duel (yield at 35%)", "duel"], ["Spar (yield at 70%)", "spar"], ["Beast hunt (to the death)", "hunt"]]:
		_mode_opt.add_item(m[0])
		_mode_opt.set_item_metadata(_mode_opt.item_count - 1, m[1])
	_mode_opt.item_selected.connect(func(i): setup["mode"] = _mode_opt.get_item_metadata(i); _terms_opt.visible = setup["mode"] == "duel")
	row.add_child(_mode_opt)
	_terms_opt = OptionButton.new()
	for m in [["Anything goes", "any"], ["Kung fu only", "kungfu"], ["Swords only", "sword"]]:
		_terms_opt.add_item(m[0])
		_terms_opt.set_item_metadata(_terms_opt.item_count - 1, m[1])
	_terms_opt.item_selected.connect(func(i): setup["terms"] = _terms_opt.get_item_metadata(i))
	row.add_child(_terms_opt)
	_fire_chk = Style.check("Fighting in a fire")
	_fire_chk.toggled.connect(func(on): setup["fire"] = on)
	row.add_child(_fire_chk)
	var quick = HBoxContainer.new()
	quick.add_theme_constant_override("separation", 6)
	v.add_child(quick)
	quick.add_child(Style.label("Quick setups:", 13, Color(1, 1, 1, 0.6)))
	for q in [["Duel", "duel"], ["Five vs a beast", "hunt5"], ["Core Formation vs a beast", "core"], ["Team attack practice", "team"]]:
		var b = Style.button(q[0], false)
		b.pressed.connect(_preset.bind(q[1]))
		quick.add_child(b)
	var cols = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	v.add_child(cols)
	_ally_list = _team_column(cols, "Your side (lower left)", "ally")
	_enemy_list = _team_column(cols, "Enemies (upper right)", "enemy")
	var foot = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	var go = Style.button("Start the fight", false)
	go.custom_minimum_size = Vector2(200, 40)
	go.pressed.connect(start_fight)
	foot.add_child(go)
	var bb = Style.button("Run 200 AI fights", false)
	bb.tooltip_text = "Both sides AI-controlled, to check balance"
	bb.pressed.connect(run_batch.bind(200))
	foot.add_child(bb)
	_batch_label = Style.label("", 13, Color(1, 1, 1, 0.85))
	_batch_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_batch_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_batch_label)


func _team_column(parent: Control, title: String, side: String) -> VBoxContainer:
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	var h = HBoxContainer.new()
	col.add_child(h)
	var t = Style.label(title, 17, Style.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var ad = Style.button("+ Disciple", false)
	ad.pressed.connect(func(): _list(side).append(_disciple_spec(side, null)); _refresh_setup())
	h.add_child(ad)
	var ab = Style.button("+ Beast", false)
	ab.pressed.connect(func(): _list(side).append(_beast_spec(side)); _refresh_setup())
	h.add_child(ab)
	var sc = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	sc.add_child(list)
	return list


func _list(side: String) -> Array:
	return setup["allies"] if side == "ally" else setup["enemies"]


func _preset(which: String) -> void:
	var cast = _cast()
	var me = _player()
	var others = cast.filter(func(d): return d != me)
	var mk = func(side, i, ctl := "ai"): return _disciple_spec(side, others[i % others.size()] if not others.is_empty() else null, ctl)
	var you = _disciple_spec("ally", me if me != null else (others[0] if not others.is_empty() else null), "player")
	match which:
		"duel":
			setup = {"mode": "duel", "terms": "any", "fire": false, "allies": [you], "enemies": [mk.call("enemy", 0)]}
		"hunt5":
			var allies = [you]
			for i in 4:
				var s: Dictionary = mk.call("ally", i + 1)
				s["affection"] = 0.7
				allies.append(s)
			setup = {"mode": "hunt", "terms": "any", "fire": false, "allies": allies, "enemies": [_beast_spec("enemy")]}
		"core":
			for s in R.STATS:
				you["stats"][s] = 0.7
			you["realm"] = 3
			you["blade"] = "flying"
			setup = {"mode": "hunt", "terms": "any", "fire": false, "allies": [you], "enemies": [_beast_spec("enemy")]}
		"team":
			var friend: Dictionary = mk.call("ally", 1)
			friend["affection"] = 0.9
			setup = {"mode": "spar", "terms": "any", "fire": false, "allies": [you, friend], "enemies": [mk.call("enemy", 2), mk.call("enemy", 3)]}
	_refresh_setup()


func _show_setup() -> void:
	_clear_stage()
	_end_live()
	battle = null
	_battle_ui.visible = false
	_setup_box.visible = true
	_shade.color = Color(0.03, 0.02, 0.04, 0.35)
	_refresh_setup()


func _refresh_setup() -> void:
	for i in _mode_opt.item_count:
		if _mode_opt.get_item_metadata(i) == setup.get("mode", "duel"):
			_mode_opt.select(i)
	for i in _terms_opt.item_count:
		if _terms_opt.get_item_metadata(i) == setup.get("terms", "any"):
			_terms_opt.select(i)
	_terms_opt.visible = setup.get("mode", "duel") == "duel"
	_fire_chk.set_pressed_no_signal(setup.get("fire", false))
	for pair in [[_ally_list, "ally"], [_enemy_list, "enemy"]]:
		var list: VBoxContainer = pair[0]
		for c in list.get_children():
			c.queue_free()
		var specs = _list(pair[1])
		for i in specs.size():
			list.add_child(_card(specs[i], specs, i))


func _card(s: Dictionary, specs: Array, idx: int) -> Control:
	var p = Style.panel(Color(0.12, 0.1, 0.09, 0.95))
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var top = HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	v.add_child(top)
	if s["kind"] == "beast":
		var opt = OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in _builder.size():
			var m: Dictionary = _builder[i]
			opt.add_item("%s (Monster Builder)" % str(m.get("name", m.get("id", "beast"))))
			opt.set_item_metadata(i, i)
		opt.add_item("A random Great Beast")
		opt.set_item_metadata(opt.item_count - 1, -1)
		opt.select(int(s["builder"]) if int(s["builder"]) >= 0 else opt.item_count - 1)
		opt.item_selected.connect(func(i): s["builder"] = opt.get_item_metadata(i); s["seed"] = _rng.randi_range(1, 1 << 30); _refresh_setup())
		top.add_child(opt)
		var rb = Style.button("Reroll", false)
		rb.pressed.connect(func(): s["seed"] = _rng.randi_range(1, 1 << 30); _refresh_setup())
		top.add_child(rb)
		var x = Style.button("X", false)
		x.pressed.connect(func(): specs.remove_at(idx); _refresh_setup())
		top.add_child(x)
		var b = _make_beast_node(s)
		var f = R.make_beast(b, T)
		var info = Style.label("%s\n%d HP, %s, %s%s\nParts: %s\nMoves: %s" % [b.beast_name, int(f.max_hp), b.temperament, b.intelligence,
			" (fights to the death)" if b.intelligence == "dumb" and b.temperament in R.TO_THE_DEATH else "",
			", ".join(f.parts.map(func(q): return q["name"])), ", ".join(b.base_moves.map(func(m): return str(m.get("name", ""))))], 13, Color(1, 1, 1, 0.75))
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(info)
		b.free()
		return p
	var who_opt = OptionButton.new()
	who_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who_opt.add_item("A made-up disciple")
	who_opt.set_item_metadata(0, null)
	var cast = _cast()
	for d in cast:
		who_opt.add_item(str(d.short_name()) if d.has_method("short_name") else str(d.given_name))
		who_opt.set_item_metadata(who_opt.item_count - 1, d)
		if d == s["who"]:
			who_opt.select(who_opt.item_count - 1)
	who_opt.item_selected.connect(func(i):
		var keep = {"control": s["control"], "side": s["side"]}
		s.merge(_disciple_spec(s["side"], who_opt.get_item_metadata(i)), true)
		s.merge(keep, true)
		_refresh_setup())
	top.add_child(who_opt)
	if s["side"] == "ally":
		var ctl = OptionButton.new()
		ctl.add_item("You")
		ctl.add_item("AI")
		ctl.select(0 if s["control"] == "player" else 1)
		ctl.item_selected.connect(func(i):
			s["control"] = "player" if i == 0 else "ai"
			if i == 0:
				for o in specs:
					if o != s and o.get("control") == "player":
						o["control"] = "ai"
			_refresh_setup())
		top.add_child(ctl)
	var x2 = Style.button("X", false)
	x2.pressed.connect(func(): specs.remove_at(idx); _refresh_setup())
	top.add_child(x2)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	var realm = OptionButton.new()
	for r in R.REALMS:
		realm.add_item(r)
	realm.select(int(s["realm"]))
	realm.item_selected.connect(func(i): s["realm"] = i)
	row.add_child(realm)
	var wp = OptionButton.new()
	wp.add_item("Sword")
	wp.add_item("Bare hands")
	wp.select(0 if s["weapon"] == "sword" else 1)
	wp.item_selected.connect(func(i): s["weapon"] = "sword" if i == 0 else "none")
	row.add_child(wp)
	var fl = Style.check("Flying blade")
	fl.tooltip_text = "Returns to the hand a turn after being knocked away"
	fl.set_pressed_no_signal(s["blade"] == "flying")
	fl.toggled.connect(func(on): s["blade"] = "flying" if on else "plain")
	row.add_child(fl)
	var lg = Style.check("Legendary")
	lg.tooltip_text = "Carries one of the temple's legendary blades (drawn from its recipe)"
	lg.set_pressed_no_signal(bool(s.get("legendary", false)))
	lg.toggled.connect(func(on): s["legendary"] = on; s.erase("sword_look"))
	row.add_child(lg)
	if s["side"] == "ally" and s["control"] != "player":
		row.add_child(Style.label("Likes you", 13))
		var af = HSlider.new()
		af.custom_minimum_size = Vector2(80, 0)
		af.min_value = 0.0
		af.max_value = 1.0
		af.step = 0.05
		af.value = s["affection"]
		af.tooltip_text = "0.6 or more allows team attacks"
		af.value_changed.connect(func(val): s["affection"] = val)
		row.add_child(af)
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	v.add_child(grid)
	for k in R.STATS:
		var cell = VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lab = Style.label("%s %.2f" % [STAT_LABELS[k], s["stats"][k]], 12, Color(1, 1, 1, 0.75))
		lab.tooltip_text = STAT_TIPS[k]
		cell.add_child(lab)
		var sl = HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = s["stats"][k]
		sl.custom_minimum_size = Vector2(110, 0)
		sl.tooltip_text = STAT_TIPS[k]
		sl.value_changed.connect(func(val): s["stats"][k] = val; lab.text = "%s %.2f" % [STAT_LABELS[k], val])
		cell.add_child(sl)
		grid.add_child(cell)
	return p


func _make_beast_node(s: Dictionary):
	var b = Beast.new()
	var bi = int(s.get("builder", -1))
	if bi >= 0 and bi < _builder.size():
		b.generate_custom(_builder[bi])
	else:
		b.generate_from(int(s.get("seed", 1)), false, true)
	return b


# ================================================================ the fight

func _fighters_from(s: Dictionary, force_ai := false) -> Array:
	var out: Array = []
	for spec in s["allies"] + s["enemies"]:
		var f
		if spec["kind"] == "beast":
			var b = _make_beast_node(spec)
			f = R.make_beast(b, T, spec["side"])
		else:
			var d: Dictionary = spec.duplicate()
			d["stats"] = (spec["stats"] as Dictionary).duplicate()
			if force_ai:
				d["control"] = "ai"
			f = R.make_disciple(d, T)
		out.append(f)
	return out


func start_fight() -> void:
	if setup["allies"].is_empty() or setup["enemies"].is_empty():
		_batch_label.text = "Each side needs at least one fighter."
		return
	_clear_stage()
	battle = Battle.new({"fighters": _fighters_from(setup), "mode": setup["mode"], "terms": setup["terms"],
		"fire": setup["fire"], "tuning": T, "seed": _rng.randi()})
	need = {}
	_ev_seen = 0
	running = true
	_setup_box.visible = false
	_battle_ui.visible = true
	_shade.color = Color(0.03, 0.02, 0.04, 0.12)
	_log.clear()
	_clear_decide()
	_build_stage()


func _clear_stage(free_beasts := true) -> void:
	for c in _stage.get_children():
		c.queue_free()
	for n in _live_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_live_nodes.clear()
	for c in _plates.get_children():
		c.queue_free()
	_nodes.clear()
	# a beast the fight made but never put on the stage would outlive the screen
	if battle != null and free_beasts:
		for f in battle.fighters:
			if f.src != null and is_instance_valid(f.src) and not f.src.is_inside_tree():
				f.src.free()
			f.src = null


## Where each fighter stands: allies along the lower left, enemies along the upper right.
func _spot(side: String, i: int, n: int, vs: Vector2, k: float) -> Vector2:
	var ally = side == "ally"
	var base = Vector2(vs.x * (0.22 if ally else 0.7), vs.y * (0.62 if ally else 0.4))
	var step = Vector2(vs.x * 0.11, -vs.y * 0.05) if ally else Vector2(vs.x * 0.1, -vs.y * 0.04)
	var row = i % 3
	var back = i / 3
	var p = base + step * (row - (mini(n, 3) - 1) * 0.5)
	# a second rank stands behind the first: further from the foe, a little up the screen so
	# nobody is lost under the panels at the bottom
	p += Vector2(-vs.x * 0.02, -vs.y * 0.15) * back if ally else Vector2(vs.x * 0.07, -vs.y * 0.1) * back
	return p / k


func _build_stage() -> void:
	_clear_stage(false)
	var dv = _diorama()
	_live = dv != null and dv.visible and dv.get("vp") != null and dv.get("rig") != null and sim.get("map") != null
	_back.visible = not _live
	if _live:
		_build_live(dv)
		return
	var vs = get_viewport().get_visible_rect().size
	var k = clampf(vs.y / 230.0, 2.0, 4.5)
	_stage.scale = Vector2(k, k)
	var by_side = {"ally": [], "enemy": []}
	for f in battle.fighters:
		by_side[f.side].append(f)
	for side in by_side:
		var list: Array = by_side[side]
		for i in list.size():
			var f = list[i]
			var spot = _spot(side, i, list.size(), vs, k)
			var shadow = Polygon2D.new()
			var pts = PackedVector2Array()
			var rx = 26.0 if f.kind == "beast" else 11.0
			for a in 20:
				pts.append(Vector2(cos(a * TAU / 20.0) * rx, sin(a * TAU / 20.0) * rx * 0.32))
			shadow.polygon = pts
			shadow.color = Color(0, 0, 0, 0.35)
			shadow.position = spot
			_stage.add_child(shadow)
			var node: Node2D
			var entry = {"kind": f.kind, "spot": spot}
			if f.kind == "beast":
				var b = f.src if f.src != null and is_instance_valid(f.src) else _make_beast_node(_spec_for(f))
				var m = Puppet.StageMap.new()
				m.spot = spot
				b.map = m
				b.tile = Vector2i.ZERO
				b.position = spot
				# the battle view angle (turned toward the viewer), mirrored on the player's side
				b.battle_pose = true
				b.battle_mirror = side == "ally"
				b.facing4 = "left" if side == "enemy" else "right"
				b.face = -1.0 if side == "enemy" else 1.0
				b.show_plate = false
				# Great Beasts are huge; shrink only as far as it takes to keep one on screen.
				var fit = (0.3 * vs.y / k) / (110.0 * float(b.scale_f))
				b.scale = Vector2.ONE * clampf(fit, 0.35, 1.0)
				_stage.add_child(b)
				node = b
				entry["beast"] = b
			else:
				var pu = Puppet.new()
				pu.position = spot
				pu.facing = Vector2i(1, 0) if side == "ally" else Vector2i(-1, 0)
				pu.armed = f.weapon == "sword"
				_stage.add_child(pu)
				pu.setup(f.who, int(sim.season_seed) if sim != null else 1, 9000 + f.id, _sword_for(f))
				node = pu
			entry["node"] = node
			_nodes[f.id] = entry
			_make_plate(f, entry, k)
	for f in battle.fighters:
		var e: Dictionary = _nodes[f.id]
		var foes: Array = battle.foes(f)
		if not foes.is_empty() and e["node"] is Puppet:
			e["node"].foe_point = _nodes[foes[0].id]["spot"]


# ---------------------------------------------------------------- the live 3D stage

## The fight in the live temple: the camera flies down to an open spot beside you and the
## fighters stand on the real ground, allies nearer the camera on the left, enemies across.
func _build_live(dv) -> void:
	_shade.color = Color(0, 0, 0, 0)
	var spot: Array = _battle_spot()
	var focus: Vector3 = spot[0]
	var yaw: float = spot[1]
	var by_side = {"ally": [], "enemy": []}
	var big := false
	for f in battle.fighters:
		by_side[f.side].append(f)
		big = big or f.kind == "beast"
	var most := maxi(by_side["ally"].size(), by_side["enemy"].size())
	dv.battle_yaw = yaw
	dv.battle_pitch = Fighter3D.PITCH
	dv.battle_distance = 10.0 + 1.0 * maxi(0, most - 2) + (2.0 if big else 0.0)
	dv.battle_hide_radius = 7.0
	dv.battle_focus = focus
	if dv.get("diorama") != null and dv.diorama.has_method("set_clear_area"):
		dv.diorama.set_clear_area(Vector2(focus.x, focus.z), 5.0)    # the furniture steps aside too
	for side in by_side:
		var list: Array = by_side[side]
		for i in list.size():
			var f = list[i]
			var n := Fighter3D.new()
			var ok := false
			if f.kind == "beast":
				var b = f.src if f.src != null and is_instance_valid(f.src) else _make_beast_node(_spec_for(f))
				f.src = b
				ok = n.setup_beast(str(b.art_dir), float(b.scale_f), side, b)
				if not ok:
					var m = Puppet.StageMap.new()
					b.map = m
					b.tile = Vector2i.ZERO
					b.battle_pose = true
					b.battle_mirror = side == "ally"
					b.facing4 = "left" if side == "enemy" else "right"
					b.face = -1.0 if side == "enemy" else 1.0
					b.show_plate = false
					n.setup_flat(b, side)
					m.spot = b.position
					ok = true
			else:
				ok = _setup_live_disciple(n, f, side)
			if not ok:
				n.free()
				continue
			n.position = focus + _live_offset(side, i, list.size(), big, yaw)
			dv.vp.add_child(n)
			_live_nodes.append(n)
			var entry = {"kind": f.kind, "spot": Vector2.ZERO, "f3d": n}
			_nodes[f.id] = entry
			_make_plate(f, entry, 1.0)
	for f in battle.fighters:
		var e: Dictionary = _nodes.get(f.id, {})
		var foes: Array = battle.foes(f)
		if e.has("f3d") and not foes.is_empty() and _nodes.has(foes[0].id):
			e["f3d"].face_toward(_nodes[foes[0].id]["f3d"].position)
	_update_live_plates()


## Where each fighter stands, relative to the battle spot and the camera (x: to the camera's
## right, z: toward the camera). Each side stands in a short line, a second rank behind.
func _live_offset(side: String, i: int, n: int, big: bool, yaw: float) -> Vector3:
	var ally := side == "ally"
	var row := i % 3
	var back := i / 3
	var c := float(row) - (mini(n, 3) - 1) * 0.5
	var p: Vector2
	if ally:
		p = Vector2(-1.5, 1.0) + Vector2(-1.1, 0.5) * c + Vector2(-0.7, -0.9) * back
		if big:
			p += Vector2(-0.6, 0.6)
	else:
		p = Vector2(1.5, -1.0) + Vector2(1.1, -0.5) * c + Vector2(0.7, -0.9) * back
		if big:
			p += Vector2(0.8, -1.2)
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(p.x, 0.0, p.y)


## The sword a fighter holds: {kind, spec}. A temple disciple's own (the one in hand, or the one
## they start the Season with); a legendary blade when the setup asks for one (kept on the setup,
## so Restart brings the same blade); otherwise a sword forged for them. The spec is the sword's
## recipe (sword_smith.gd): the battle view draws the blade from it, as its portrait is drawn.
func _sword_for(f) -> Dictionary:
	var setup_spec: Dictionary = _spec_for(f)
	var look = setup_spec.get("sword_look")
	if not look is Dictionary or (look as Dictionary).is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([int(sim.season_seed) if sim != null else 1, f.id, f.name, "battle_sword"])
		look = {}
		if bool(setup_spec.get("legendary", false)):
			var Forge = load("res://scripts/items/blade_forge.gd")
			var it = Forge.generate(rng, 0, {"tier": "great" if rng.randf() < 0.5 else "lesser"})
			look = SwordSmith.for_blade(it.blade, rng)
		elif f.who != null and sim != null and sim.get("gear") != null and sim.gear.holds_sword(f.who):
			var h = sim.gear.hand_of(f.who)
			look = h.get("spec", {}) if h is Dictionary else {}
		if (look as Dictionary).is_empty() and f.who != null and "blade" in f.who:
			look = SwordSmith.starting_spec(f.who)
		if (look as Dictionary).is_empty():
			look = SwordSmith.forge(rng, {})
		if not setup_spec.is_empty():
			setup_spec["sword_look"] = look
	return {"kind": "sword", "name": str(look.get("name", "sword")), "spec": look}


## A disciple's own look (from the overworld sprite the puppet builds), as battle-angle layers.
func _setup_live_disciple(n, f, side: String) -> bool:
	var pu = Puppet.new()
	pu.armed = f.weapon == "sword"
	var sword := _sword_for(f)
	pu.setup(f.who, int(sim.season_seed) if sim != null else 1, 9000 + f.id, sword)
	var ok := false
	if pu.art != null:
		var body: String = str(pu.art.look.get("body", ""))
		var layers: Array = []
		for l in pu.art.layers:
			layers.append({"name": str(l["part"]["name"]), "palette": str(l["palette"])})
		if Fighter3D.has_battle_art(body):
			ok = n.setup_disciple(body, layers, side, pu.armed, sword.get("spec", {}))
	if not ok:
		# no battle-angle art for this body: its flat sprite, held in front of its spot
		pu.facing = Vector2i(1, 0) if side == "ally" else Vector2i(-1, 0)
		n.setup_flat(pu, side)
		return true
	pu.free()
	return true


## The open outdoor spot near you with the clearest view, and which of four sides to film it
## from (yaw 0: from the south, 90 east, 180 north, 270 west). A summed-area table of open
## ground keeps the search quick.
func _battle_spot() -> Array:
	var map = sim.map
	var me := Vector2i.ZERO
	var pl = sim.get("mode").get("player") if sim.get("mode") != null else null
	if pl != null:
		me = pl.tile
	elif sim.get("camera") != null:
		me = Vector2i((sim.camera.position / 32.0).floor())
	var R := 40
	var N := 2 * R + 1
	var sat := PackedInt32Array()
	sat.resize((N + 1) * (N + 1))
	for y in N:
		var run := 0
		for x in N:
			var t := me + Vector2i(x - R, y - R)
			run += 1 if map.walkable(t) and map.room_at(t) in ["", "courtyard"] and not map.objects.has(t) else 0
			sat[(y + 1) * (N + 1) + x + 1] = sat[y * (N + 1) + x + 1] + run
	var box := func(x0: int, y0: int, x1: int, y1: int) -> int:
		x0 = clampi(x0, 0, N - 1); y0 = clampi(y0, 0, N - 1); x1 = clampi(x1, 0, N - 1); y1 = clampi(y1, 0, N - 1)
		return sat[(y1 + 1) * (N + 1) + x1 + 1] - sat[y0 * (N + 1) + x1 + 1] - sat[(y1 + 1) * (N + 1) + x0] + sat[y0 * (N + 1) + x0]
	var best := me
	var best_yaw := 0.0
	var best_score := -1.0
	for y in range(12, N - 12):
		for x in range(12, N - 12):
			if box.call(x - 3, y - 3, x + 3, y + 3) < 49:     # clear ground (no furniture) all round
				continue
			var wins := {0.0: [x - 5, y - 4, x + 5, y + 11], 90.0: [x - 4, y - 5, x + 11, y + 5],
				180.0: [x - 5, y - 11, x + 5, y + 4], 270.0: [x - 11, y - 5, x + 4, y + 5]}
			for yaw in wins:
				var w: Array = wins[yaw]
				var score := float(box.call(w[0], w[1], w[2], w[3])) - Vector2(x - R, y - R).length() * 0.05
				if score > best_score:
					best_score = score
					best = me + Vector2i(x - R, y - R)
					best_yaw = yaw
	var p: Vector2 = map.tile_center(best)
	return [Vector3(p.x / 32.0, 0.0, p.y / 32.0), best_yaw]


## The camera goes back to the overworld view.
func _end_live() -> void:
	var dv = _diorama()
	if dv != null and dv.get("battle_focus") != null:
		dv.battle_focus = null
	if dv != null and dv.get("diorama") != null and dv.diorama.has_method("set_clear_area"):
		dv.diorama.set_clear_area(null, 0.0)
	_live = false
	_back.visible = true


func _update_live_plates() -> void:
	var dv = _diorama()
	if dv == null or dv.rig == null or dv.rig.camera == null:
		return
	var cam: Camera3D = dv.rig.camera
	for id in _nodes:
		var e: Dictionary = _nodes[id]
		if not e.has("f3d") or not is_instance_valid(e["f3d"]) or e.get("plate") == null:
			continue
		var n = e["f3d"]
		if e["kind"] == "beast":
			var feet := cam.unproject_position(n.global_position)
			e["plate"].position = feet + Vector2(-75, 14)
		else:
			var head := cam.unproject_position(n.global_position + Vector3(0, n.head_height, 0))
			e["plate"].position = head + Vector2(-70, -62)
		e["spot"] = e["plate"].position
	# a crowd's name plates would cover each other: lift each one clear of those already placed
	var placed: Array = []
	var order: Array = _nodes.values().filter(func(e): return e.has("f3d") and e.get("plate") != null)
	order.sort_custom(func(a, b): return a["plate"].position.y > b["plate"].position.y)
	for e in order:
		var r := Rect2(e["plate"].position, e["plate"].size)
		var moved := true
		while moved:
			moved = false
			for q in placed:
				if r.intersects(q):
					r.position.y = q.position.y - r.size.y - 2.0
					moved = true
		e["plate"].position = r.position
		placed.append(r)
	# keep the stack on screen, under the top bar
	var top := 1e9
	for e in order:
		top = minf(top, e["plate"].position.y)
	if top < 48.0:
		for e in order:
			e["plate"].position.y += 48.0 - top


## The spec a fighter was made from (beasts are rebuilt for the stage from it).
func _spec_for(f) -> Dictionary:
	var specs: Array = setup["allies"] + setup["enemies"]
	var i = battle.fighters.find(f)
	return specs[i] if i >= 0 and i < specs.size() else {}


func _make_plate(f, entry: Dictionary, k: float) -> void:
	var p = Style.panel(Color(0.05, 0.04, 0.04, 0.82))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var nm = Style.label(f.name + (" (you)" if f.control == "player" else ""), 13, Style.GOLD if f.control == "player" else Color(1, 1, 1, 0.95))
	nm.clip_text = true
	nm.custom_minimum_size = Vector2(130, 0)
	v.add_child(nm)
	var hp = ProgressBar.new()
	hp.show_percentage = false
	hp.custom_minimum_size = Vector2(130, 8)
	hp.max_value = f.max_hp
	_bar_style(hp, Color(0.3, 0.7, 0.35))
	v.add_child(hp)
	var atb = ProgressBar.new()
	atb.show_percentage = false
	atb.custom_minimum_size = Vector2(130, 6)
	atb.max_value = f.cap
	_bar_style(atb, Color(0.25, 0.55, 0.9))
	v.add_child(atb)
	var st = Style.label("", 11, Color(1, 1, 1, 0.7))
	v.add_child(st)
	_plates.add_child(p)
	var top = 90.0 if f.kind == "beast" else 30.0
	if f.kind == "beast" and entry.get("beast") != null:
		top *= float(entry["beast"].scale_f) * entry["beast"].scale.x
	# disciples: a name plate over the head; beasts (whose heads may reach the top of the
	# screen): under the feet
	p.position = entry["spot"] * k + (Vector2(-75, 14) if f.kind == "beast" else Vector2(-70, -top * k - 62))
	entry["plate"] = p
	entry["hp"] = hp
	entry["atb"] = atb
	entry["status"] = st
	entry["head"] = top


func _bar_style(bar: ProgressBar, col: Color) -> void:
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.15)
	bg.set_corner_radius_all(3)
	var fg = StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)


func _process(delta: float) -> void:
	if not visible or battle == null or not _battle_ui.visible:
		return
	if running and need.is_empty():
		_acc += SPEEDS[speed_i] * 60.0 * delta * 1.6
		var n = int(_acc)
		_acc -= n
		if n > 0:
			var r: Dictionary = battle.step(n)
			if r["need"] != "tick":
				_on_need(r)
	_flush_events()
	_update_plates()
	if _live:
		_update_live_plates()
	_update_act_buttons()


func _update_plates() -> void:
	for f in battle.fighters:
		var e: Dictionary = _nodes.get(f.id, {})
		if e.is_empty():
			continue
		e["hp"].value = f.hp
		e["atb"].value = maxf(0.0, f.atb)
		(e["atb"].get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(1, 0.8, 0.3) if f.atb >= 100.0 else Color(0.25, 0.55, 0.9)
		var tags: Array = []
		if f.out != "":
			tags.append(f.out)
		if f.disarmed:
			tags.append("disarmed")
		if f.team != null:
			tags.append("team attack ready" if f.team.get("waiting", false) else "team partner")
		var crip = f.parts.filter(func(p): return p["crippled"] and not p["severed"]).size()
		var sev = f.parts.filter(func(p): return p["severed"]).size()
		if crip:
			tags.append("%d crippled" % crip)
		if sev:
			tags.append("%d severed" % sev)
		e["status"].text = "  ".join(tags)
		if e.has("f3d"):
			if is_instance_valid(e["f3d"]):
				if e["f3d"].out != f.out:
					e["f3d"].set_out(f.out)
				e["f3d"].set_sword_visible(not f.disarmed)
			continue
		var node: Node2D = e["node"]
		if f.out != "" and is_instance_valid(node):
			node.modulate = Color(0.45, 0.45, 0.45, 0.6) if f.out != "fled" else Color(1, 1, 1, maxf(0.0, node.modulate.a - 0.02))
			if f.out == "fled":
				node.position.x += 3.0
	_top_label.text = "Minute %d%s" % [battle.minute, "  ·  over" if not battle.result.is_empty() else ("" if running else "  ·  paused")]


func _flush_events() -> void:
	while _ev_seen < battle.events.size():
		var e: Dictionary = battle.events[_ev_seen]
		_ev_seen += 1
		var col = {"attack": "#f0e6d0", "team": "#7fd6b8", "crit": "#ff7a5a", "sever": "#ff5a4a", "death": "#ff5a4a",
			"cripple": "#f0a040", "crime": "#ff8a7a", "end": "#ffd24a", "miss": "#a8a090", "dodge": "#a8c8ff", "block": "#c8d0ff"}.get(e["kind"], "#d8d0c0")
		_log.append_text("[color=#8a8070]%d′[/color] [color=%s]%s[/color]\n" % [e["t"], col, e["text"]])
		if e.has("att") and e["kind"] in ["attack", "team"]:
			_animate_attack(e)
		if e.has("target") and _nodes.has(e["target"]):
			if e.get("miss", false):
				_float(e["target"], "Dodged" if e["kind"] == "dodge" else "Miss", Color(0.8, 0.9, 1.0))
			elif e.has("dmg"):
				_float(e["target"], str(e["dmg"]), Color(1, 0.85, 0.3) if e["kind"] == "crit" else Color.WHITE)
				_animate_hit(e)


func _animate_attack(e: Dictionary) -> void:
	var a: Dictionary = _nodes.get(e["att"], {})
	var d: Dictionary = _nodes.get(e.get("def", -1), {})
	if a.is_empty():
		return
	if a.has("f3d"):
		if not d.is_empty() and d.has("f3d"):
			a["f3d"].face_toward(d["f3d"].position)
		a["f3d"].strike(e.get("move") if e.get("move") is Dictionary else {}, _rng)
		return
	var node = a["node"]
	var tgt = d.get("node", null)
	if node is Puppet and node.art != null:
		var mv: Dictionary = e.get("move") if e.get("move") is Dictionary else {}
		node.art.play_attack(tgt, mv, _rng)
	elif a.get("beast") != null:
		a["beast"].play_attack(tgt)


func _animate_hit(e: Dictionary) -> void:
	var d: Dictionary = _nodes.get(e["target"], {})
	var a: Dictionary = _nodes.get(e.get("att", -1), {})
	if d.has("f3d"):
		d["f3d"].hit(clampf(float(e["dmg"]) / 60.0, 0.2, 1.0))
		return
	var from_x: float = a["spot"].x if not a.is_empty() else 0.0
	if d["node"] is Puppet and d["node"].art != null:
		d["node"].art.react_hit(from_x, clampf(float(e["dmg"]) / 60.0, 0.2, 1.0))
	elif d.get("beast") != null:
		d["beast"].hit_flash = 0.25


func _float(id: int, text: String, col: Color) -> void:
	var e: Dictionary = _nodes[id]
	var l = Style.label(text, 22, col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.position = e["plate"].position + Vector2(60, -40 - float(e.get("head", 50.0)) * _stage.scale.y * 0.9)
	_plates.add_child(l)
	var tw = create_tween()
	tw.tween_property(l, "position:y", l.position.y - 40.0, 0.9)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9)
	tw.tween_callback(l.queue_free)


# ================================================================ battle UI and decisions

func _build_battle_ui() -> void:
	_battle_ui = Control.new()
	_battle_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_battle_ui)
	var top = HBoxContainer.new()
	top.position = Vector2(14, 10)
	top.add_theme_constant_override("separation", 8)
	_battle_ui.add_child(top)
	var tp = Style.panel()
	_top_label = Style.label("Minute 0", 14, Style.GOLD)
	tp.add_child(_top_label)
	top.add_child(tp)
	_play_btn = Style.button("Pause", false)
	_play_btn.pressed.connect(func(): running = not running; _play_btn.text = "Pause" if running else "Play")
	top.add_child(_play_btn)
	_speed_btn = Style.button("Speed: Normal", false)
	_speed_btn.pressed.connect(func(): speed_i = (speed_i + 1) % SPEEDS.size(); _speed_btn.text = "Speed: " + SPEED_NAMES[speed_i])
	top.add_child(_speed_btn)
	var again = Style.button("Restart", false)
	again.pressed.connect(start_fight)
	top.add_child(again)
	var teams = Style.button("Change teams", false)
	teams.pressed.connect(_show_setup)
	top.add_child(teams)
	var cl = Style.button("Close (F6)", false)
	cl.pressed.connect(close)
	top.add_child(cl)
	_act_box = HBoxContainer.new()
	top.add_child(_act_box)
	var bottom = HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -210
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_bottom = -10
	bottom.add_theme_constant_override("separation", 10)
	_battle_ui.add_child(bottom)
	var dp = Style.panel(Color(0.06, 0.05, 0.05, 0.9))
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dp.size_flags_stretch_ratio = 1.4
	bottom.add_child(dp)
	var dsc = ScrollContainer.new()
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dp.add_child(dsc)
	_decide = VBoxContainer.new()
	_decide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_decide.add_theme_constant_override("separation", 6)
	dsc.add_child(_decide)
	var lp = Style.panel(Color(0.06, 0.05, 0.05, 0.9))
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(lp)
	_log = Style.rich()
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 13)
	lp.add_child(_log)
	_battle_ui.visible = false


func _clear_decide() -> void:
	for c in _decide.get_children():
		c.queue_free()


func _say_decide(text: String, size := 16, col := Style.GOLD) -> Label:
	var l = Style.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_decide.add_child(l)
	return l


func _flow() -> HFlowContainer:
	var h = HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	h.add_theme_constant_override("v_separation", 6)
	_decide.add_child(h)
	return h


func _opt_button(parent: Control, text: String, sub: String, ok: bool, cb: Callable) -> Button:
	var b = Style.button(text + ("\n" + sub if sub != "" else ""), false)
	b.disabled = not ok
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _on_need(r: Dictionary) -> void:
	need = r
	match r["need"]:
		"turn":
			_turn = {"f": r["f"], "step": "action"}
			_draw_turn()
		"react":
			_draw_react(r["pending"])
		"done":
			_draw_done(r["result"])


## Lets the AI make the choice the game is waiting on (the "Let the AI decide" button, and tests).
func _auto_answer() -> void:
	match need.get("need", ""):
		"turn":
			var f = battle.wait_turn
			battle.wait_turn = null
			if f != null:
				battle.ai_turn(f)
		"react":
			battle.choose_reaction(battle.ai_reaction(battle.pending))
		_:
			return
	_resume()


func _resume() -> void:
	need = {}
	_clear_decide()


func _update_act_buttons() -> void:
	var ok: Array = []
	if battle.result.is_empty() and need.is_empty():
		ok = battle.fighters.filter(func(f): return f.control == "player" and f.alive() and f.atb >= T.attackCost and f.atb < f.cap \
			and not (f.team != null and f.team.get("waiting", false)))
	var key = ",".join(ok.map(func(f): return "%d:%d" % [f.id, int(f.atb / 10.0)]))
	if _act_box.get_meta("key", "") == key:
		return
	_act_box.set_meta("key", key)
	for c in _act_box.get_children():
		c.queue_free()
	for f in ok:
		var b = Style.button("Act now (%d/%d)" % [int(f.atb), int(f.cap)], false)
		b.pressed.connect(func(): battle.act_now(f); _on_need(battle.step(1)))
		_act_box.add_child(b)


func _part_state(p: Dictionary) -> String:
	if p["severed"]:
		return "severed"
	if p["crippled"]:
		return "crippled"
	return "%d/%d" % [int(p["hp"]), int(p["max"])]


func _draw_turn() -> void:
	_clear_decide()
	var f = _turn["f"]
	_say_decide("Your turn: %s   ATB %d / %d%s" % [f.name, int(f.atb), int(f.cap), "   (sword on the ground)" if f.disarmed else ""])
	var step: String = _turn["step"]
	if step == "action":
		var row = _flow()
		for a in battle.actions(f):
			var sub = ("%d ATB" % int(a["cost"])) if a["cost"] > 0 else ""
			if a.get("dishonour", false):
				sub += " · breaks the duel's terms!"
			if not a["ok"] and str(a.get("why", "")) != "":
				sub += " · " + str(a["why"])
			_opt_button(row, a["label"], sub, a["ok"], _pick_action.bind(a))
		_opt_button(row, "Let the AI decide", "", true, _auto_answer)
		return
	var back = func(): _turn["step"] = "action"; _draw_turn()
	if step == "partner":
		_say_decide("Who do you ask?", 14, Color.WHITE)
		var row = _flow()
		for g in battle.team_partners(f):
			_opt_button(row, g.name, "likes you %.2f · ATB %d" % [g.affection, int(g.atb)], true, func():
				_turn["partner"] = g
				_turn["foes"] = battle.foes(f)
				_turn["target"] = _turn["foes"][0]
				_turn["step"] = "part" if _turn["foes"].size() == 1 else "target"
				_draw_turn())
	elif step == "target":
		_say_decide("Attack whom?", 14, Color.WHITE)
		var row = _flow()
		for e in _turn["foes"]:
			_opt_button(row, e.name, "%d/%d HP · ATB %d" % [int(e.hp), int(e.max_hp), int(e.atb)], true, func():
				_turn["target"] = e
				_turn["step"] = "confirm" if _turn["type"] == "disarm" else "part"
				_draw_turn())
	elif step == "part":
		var tg = _turn["target"]
		var parts: Array = battle.severable(tg) if _turn["type"] == "sever" else tg.parts.filter(func(p): return not p["severed"])
		var extra: float = T.severBonusAim if _turn["type"] == "sever" else 0.0
		_say_decide("Aim at which part of %s? (chance to hit the part you aim at)" % tg.name, 14, Color.WHITE)
		var row = _flow()
		for p in parts:
			_opt_button(row, "%s  %d%%" % [p["name"], int(R.aim_chance(f, tg, p, T, extra))], _part_state(p), true, func():
				_turn["part"] = p
				_turn["step"] = "confirm"
				_draw_turn())
	elif step == "confirm":
		var tg = _turn["target"]
		if _turn["type"] == "disarm":
			_say_decide("Strike at %s's sword. No damage, but a good roll knocks it out of their hand." % tg.name, 14, Color.WHITE)
		else:
			var tab = R.odds_table(f, tg, _turn["part"], T, T.severBonusAim if _turn["type"] == "sever" else 0.0)
			var rows: Array = tab["rows"].duplicate()
			rows.sort_custom(func(a, b): return a["pct"] > b["pct"])
			var txt = "Where the blow can land:   "
			for r in rows:
				txt += "%s%s %.1f%%   " % [r["part"]["name"], " (aimed)" if r["part"] == _turn["part"] else "", r["pct"] * 100.0]
			txt += "full miss %.1f%%" % (tab["miss"] * 100.0)
			_say_decide(txt, 14, Color.WHITE)
		var row = _flow()
		var verb: String = "Ask %s" % _turn["partner"].name if _turn["type"] == "team" else ("Sever it" if _turn["type"] == "sever" else "Strike")
		_opt_button(row, verb, "", true, func():
			battle.choose_turn({"type": _turn["type"], "target": _turn["target"], "part": _turn.get("part", _turn["target"].parts[0]), "partner": _turn.get("partner")})
			_resume())
		_opt_button(row, "Back", "", true, back)
		return
	var row2 = _flow()
	_opt_button(row2, "Back", "", true, back)


func _pick_action(a: Dictionary) -> void:
	var f = _turn["f"]
	var t: String = a["type"]
	if t == "recover" or t == "wait":
		battle.choose_turn({"type": t})
		_resume()
		return
	_turn["type"] = t
	if t == "team":
		_turn["step"] = "partner"
		_draw_turn()
		return
	var foes: Array = battle.foes(f)
	if t == "sever":
		foes = foes.filter(func(e): return not battle.severable(e).is_empty())
	elif t == "disarm":
		foes = foes.filter(func(e): return R.has_sword(e))
	_turn["foes"] = foes
	if foes.size() == 1:
		_turn["target"] = foes[0]
		_turn["step"] = "confirm" if t == "disarm" else "part"
	else:
		_turn["step"] = "target"
	_draw_turn()


func _draw_react(a: Dictionary) -> void:
	_clear_decide()
	var def = a["def"]
	var mine: bool = def.control == "player"
	var est = int(battle.estimate(a))
	var verb = "strikes at"
	if a["kind"] == "beast":
		verb = str(a["move"].get("verb", "attacks"))
	elif a["kind"] == "sword":
		verb = "slashes at"
	elif a["kind"] == "sever":
		verb = "swings to sever"
	elif a["kind"] == "disarm":
		verb = "strikes at the sword of"
	_say_decide("%s %s %s%s!" % [a["att"].name, verb, "you" if mine else def.name, "" if a["disarm"] else ", aiming at the " + str(a["part"]["name"])])
	var note = "No damage, but the sword could fly." if a["disarm"] else "About %d damage if it lands clean." % est
	if mine and def.team != null and def.team.get("waiting", false):
		note += "  Defending will cancel your team attack."
	_say_decide(note, 13, Color(1, 1, 1, 0.75))
	var row = _flow()
	if mine:
		for o in a["options"]:
			var sub = ("%d ATB" % int(o["cost"])) if o["cost"] > 0 else "keep your bar"
			match o["type"]:
				"dodge":
					sub += " · %d%% to avoid it all; worse crits if it fails" % int(o["chance"])
				"block":
					var m: float = T.blockVsSwordMult if a["kind"] in ["sword", "sever"] else T.blockMult
					sub += " · take about %d, no crit" % int(est * m * (1.0 - def.stats.stance * T.stanceBlockBonus))
				"deflect":
					sub += " · take about %d, no crit" % int(est * T.deflectMult * (1.0 - def.stats.stance * T.stanceBlockBonus))
				"take":
					sub += " · full damage"
			_opt_button(row, o["label"], sub + ("" if o["ok"] else " · not enough ATB"), o["ok"], func(): battle.choose_reaction({"type": o["type"]}); _resume())
	for g in a["guards"]:
		if g["f"].control == "player":
			_opt_button(row, "Guard %s" % def.name, "%d ATB · block it for them" % int(g["cost"]), true,
				func(): battle.choose_reaction({"type": "guard", "guard": g["f"]}); _resume())
	if not mine:
		_opt_button(row, "Let them handle it", "", true, func(): battle.choose_reaction(battle.ai_reaction(a)); _resume())
	else:
		_opt_button(row, "Let the AI decide", "", true, _auto_answer)


func _draw_done(res: Dictionary) -> void:
	_clear_decide()
	var fled: Array = battle.fighters.filter(func(f): return f.out == "fled").map(func(f): return f.name)
	var dead: Array = battle.fighters.filter(func(f): return f.out == "dead").map(func(f): return f.name)
	var head = "Nobody wins"
	if res["winner"] == "ally":
		head = "The beast is driven off" if not fled.is_empty() else "Your side wins"
	elif res["winner"] == "enemy":
		head = "Your side is beaten"
	_say_decide(head, 20)
	var txt = "%d minutes of fighting." % int(res["minutes"])
	if not fled.is_empty():
		txt += " Fled: %s." % ", ".join(fled)
	if not dead.is_empty():
		txt += " Dead: %s." % ", ".join(dead)
	_say_decide(txt, 14, Color.WHITE)
	var row = _flow()
	_opt_button(row, "Fight again", "", true, start_fight)
	_opt_button(row, "Change teams", "", true, _show_setup)


# ================================================================ many fights

func run_batch(n: int) -> void:
	if setup["allies"].is_empty() or setup["enemies"].is_empty():
		return
	_batch = {"n": n, "i": 0, "ally": 0, "enemy": 0, "none": 0, "drove": 0, "minutes": 0, "ally_dead": 0, "severed": 0}
	_batch_label.text = "Running…"
	while _batch["i"] < n:
		for _k in 10:
			if _batch["i"] >= n:
				break
			_batch["i"] += 1
			var fs = _fighters_from(setup, true)
			var b = Battle.new({"fighters": fs, "mode": setup["mode"], "terms": setup["terms"], "fire": setup["fire"], "tuning": T, "seed": _rng.randi()})
			var r: Dictionary = b.step(400000)
			for f in fs:
				if f.src != null and is_instance_valid(f.src):
					f.src.free()
			if r["need"] != "done":
				_batch["none"] += 1
				continue
			_batch[r["result"]["winner"]] += 1
			if r["result"]["winner"] == "ally" and fs.any(func(f): return f.out == "fled"):
				_batch["drove"] += 1
			_batch["minutes"] += r["result"]["minutes"]
			_batch["ally_dead"] += fs.filter(func(f): return f.side == "ally" and f.out == "dead").size()
			for f in fs:
				_batch["severed"] += f.severed_count
		_batch_label.text = "Running… %d / %d" % [_batch["i"], n]
		if is_inside_tree():
			await get_tree().process_frame
	var pct = func(x): return roundi(100.0 * x / n)
	_batch_label.text = "Your side wins %d%% of %d fights%s · enemies win %d%% · %.1f minutes each · %.2f of yours dead, %.2f limbs severed per fight" % [
		pct.call(_batch["ally"]), n, (" (%d%% by driving it off)" % pct.call(_batch["drove"])) if _batch["drove"] > 0 else "",
		pct.call(_batch["enemy"]), float(_batch["minutes"]) / n, float(_batch["ally_dead"]) / n, float(_batch["severed"]) / n]


# ================================================================ tuning

func _build_tuning() -> void:
	var p = Style.panel(Color(0.05, 0.04, 0.06, 0.97))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 60
	p.offset_top = 40
	p.offset_right = -60
	p.offset_bottom = -40
	add_child(p)
	_tune_box = p
	var v = VBoxContainer.new()
	p.add_child(v)
	var h = HBoxContainer.new()
	v.add_child(h)
	var t = Style.label("Tuning: every number the design doc left open (saved for next time)", 18, Style.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var rs = Style.button("Reset all", false)
	rs.pressed.connect(func(): T = R.default_tuning(); R.save_tuning(T); _refresh_tuning())
	h.add_child(rs)
	var cp = Style.button("Copy my changes", false)
	cp.tooltip_text = "Copies the changed values, to paste to Claude"
	cp.pressed.connect(func():
		var d = {}
		for k in T:
			if not is_equal_approx(float(T[k]), float(R.TUNING_DEFS[k][0])):
				d[k] = T[k]
		DisplayServer.clipboard_set(JSON.stringify(d)))
	h.add_child(cp)
	var dn = Style.button("Done", false)
	dn.pressed.connect(func(): _tune_box.visible = false)
	h.add_child(dn)
	var sc = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	sc.add_child(grid)
	p.visible = false


func _refresh_tuning() -> void:
	var grid: GridContainer = _tune_box.find_child("Grid", true, false)
	for c in grid.get_children():
		c.queue_free()
	for k in R.TUNING_DEFS:
		var d: Array = R.TUNING_DEFS[k]
		var changed = not is_equal_approx(float(T[k]), float(d[0]))
		var l = Style.label("%s: %s" % [d[2], d[1]], 13, Color(1, 0.55, 0.45) if changed else Color(1, 1, 1, 0.8))
		l.tooltip_text = "Default %s" % str(d[0])
		l.custom_minimum_size = Vector2(250, 0)
		grid.add_child(l)
		var sb = SpinBox.new()
		sb.step = 0.01
		sb.min_value = -1000
		sb.max_value = 100000
		sb.value = T[k]
		sb.value_changed.connect(func(val): T[k] = val; R.save_tuning(T); l.add_theme_color_override("font_color", Color(1, 0.55, 0.45)))
		grid.add_child(sb)
