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
const SeasonBeasts = preload("res://scripts/season_beasts.gd")
const Style = preload("res://scripts/ui/ui_style.gd")
const H = preload("res://scripts/battle/battle_hud_style.gd")
const Sfx = preload("res://scripts/battle/battle_audio.gd")
const HitFX = preload("res://scripts/combat_view/hit_fx.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")
const KF = preload("res://scripts/kungfu/kungfu_data.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Story = preload("res://scripts/kungfu/story.gd")
const BoutRecord = preload("res://scripts/battle/bout_record.gd")

const STAT_LABELS := {"breathing": "Breathing", "body": "Body hardening", "fighting": "Fighting",
	"striking": "Striking", "footwork": "Footwork", "stance": "Stance"}
const STAT_TIPS := {"breathing": "ATB fill speed", "body": "Part HP and total HP", "fighting": "Damage",
	"striking": "Precision and a little damage", "footwork": "Evasiveness and dodging", "stance": "Blocking and starting ATB"}
const SPEEDS := [0.5, 1.0, 3.0, 10.0]
## Battle ticks a second at Normal speed. A fighter with base fill takes 100 / this seconds to
## fill a bar: slow enough to watch it come and feel the other side's bar racing yours.
const TICKS_PER_SEC := 22.0
## The close-up while you choose a reaction: how near the camera comes (battle_distance).
const CLASH_DISTANCE := 5.0
## The beat each attack gets on screen (real seconds at Normal speed): the camera closes in and
## the attacker holds the wind-up, swings, time slows through the impact, then it settles.
const BEAT_WINDUP := 0.55
const BEAT_IMPACT := 0.16       # after the release, when the blow lands
const BEAT_SETTLE := 0.55       # after the impact, before the fight runs on
const SLOWMO := 0.3             # Engine.time_scale through the impact
const LETTERBOX := 0.1          # black bar height, as a share of the screen
## Furniture this close to the middle steps aside; beyond it the pond, the trees and the walls
## are part of the fight.
const CLEAR_RADIUS := 0.0      # the furniture stays: people fight round it, over it and with it
const DECIDE_TALL := 330.0      # how high the choices may grow above the bottom edge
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
## A real fight (open_real_beast_fight): the Season's own Great Beast and the disciples fighting
## it, not a practice. When it ends the result is written back to them (_apply_real). {} otherwise.
var real := {}
var _batch := {}
var _stage_spot: Array = []     # [middle of the fight, camera yaw]
var _reframe := false           # people have moved: fit the whole fight in view again
var _build := {}                # the response being built: {feet, hands, scene, voice}
var _read := "real"              # whether you answer the blow you see, or wait for the one behind it
var _live := false              # the fight stands in the live 3D temple view
var _live_nodes: Array = []     # its fighters (in the 3D view's world, not under this layer)
var _clash := {}                # the close-up on an incoming blow: {att, def, focus, dist}
var _target_mark: Label         # "TARGET · head" over whoever is about to be hit
var _my_atb: Control            # the big ATB bar for your own fighter
var _my_atb_bar: ProgressBar
var _my_atb_label: Label
var _strike_btn: Button        # beside your qi bar: strike before it is full (cultivators' bars hold more than 100)
var _notch: ColorRect           # the 100-qi mark on a bar that holds more
var _pulse := 0.0
var _beat := {}                 # the attack being played out: {att, def, t0, phase, focus, dist}
var _bars: Array = []           # the two letterbox bars
var _cine: Control
var _aim_layer: Control
var _aim_tip: Label
var _aim_zones_now: Array = []
var _aim_hover := {}
var _aim_cam := {}
var aim_mouse = null             # tests and screenshots point here instead of the mouse
var _flash_rect: ColorRect
var _flash_k := 0.0
var _bars_k := 0.0
var _shake := 0.0
var _last_bark := {}            # fighter id -> msec of their last line
var _music: AudioStreamPlayer
var _was_ready := false
var _last_move := {}            # attacker id -> the move of their latest attack (for hit effects)

var _back: TextureRect
var _shade: ColorRect
var _stage: Node2D
var _setup_box: Control
var _battle_ui: Control
var _plates: Control
var _roster: VBoxContainer   # the ranks panel: one row per fighter, never over the scene
var _hover_id := -1           # the fighter whose row or marker the mouse is over
var _decide_box = null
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
	_shade.gui_input.connect(_on_shade_input)
	add_child(_shade)
	_stage = Node2D.new()
	add_child(_stage)
	_cine = Control.new()          # the letterbox, under the name plates and the HUD
	_cine.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cine)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.modulate.a = 0.0
	_cine.add_child(_flash_rect)
	_plates = Control.new()
	_plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plates)
	_aim_layer = Control.new()
	_aim_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_aim_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_layer.draw.connect(_draw_aim)
	add_child(_aim_layer)
	_aim_tip = H.label("", 15, H.GOLD)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.06, 0.02, 0.02, 0.9)
	tsb.border_color = H.GOLD
	tsb.set_border_width_all(1)
	tsb.set_content_margin_all(5)
	_aim_tip.add_theme_stylebox_override("normal", tsb)
	_aim_tip.visible = false
	_aim_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_battle_ui()
	_build_setup()
	_build_tuning()
	add_child(_aim_tip)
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


## Fights the real Great Beast with the new battle rules: you (and whoever else is fighting it)
## against the beast that is in the temple now, at the spot where you are. Unlike the practice
## screen there is no team setup, and what happens counts: wounds, a slain or fleeing beast, a
## beaten side (_apply_real). play_mode.gd calls this when you choose to fight the beast.
func open_real_beast_fight(beast, people: Array) -> void:
	if beast == null:
		return
	open_real_fight("hunt", people, [beast], {})


## A real fight of any kind in the battle view: "hunt" (people against the beast), or your own
## "duel" or "spar" (combat.gd start_fight passes its fight, and gets the winner back through
## end_viewed_fight). allies and enemies are the real disciples (and beast).
func open_real_fight(kind: String, allies_in: Array, enemies_in: Array, fight: Dictionary) -> void:
	if visible or is_real() or allies_in.is_empty() or enemies_in.is_empty():
		return
	_was_speed = -1
	if sim != null and sim.get("speed_index") != null:
		_was_speed = sim.speed_index
		sim.speed_index = 0
	var beast = enemies_in[0] if kind == "hunt" else null
	real = {"beast": beast, "applied": false, "mode": kind, "fight": fight}
	await _grab_backdrop()
	_builder = CustomMonsters.list()
	var me = _player()
	var allies: Array = []
	for d in allies_in:
		var spec := _disciple_spec("ally", d, "player" if d == me else "ai")
		spec["affection"] = clampf(float(me.rel_to(d.id)["affection"]) if me != null and d != me and me.has_method("rel_to") else 0.5, 0.0, 1.0)
		allies.append(spec)
	var enemies: Array = []
	for e in enemies_in:
		if kind == "hunt":
			enemies.append({"kind": "beast", "side": "enemy", "real": e})
		else:
			enemies.append(_disciple_spec("enemy", e, "ai"))
	setup = {"mode": kind, "terms": "any", "fire": false, "allies": allies, "enemies": enemies}
	real["engaged"] = []
	if beast != null:
		var ongoing = sim.combat.beast_battle
		if ongoing != null and not ongoing.over() and ongoing.has(beast):
			real["handoff"] = ongoing
		sim.combat.reset_beast_battle()
		_journal("bout_open", [allies_in.map(func(d): return int(d.id))])
		for d in allies_in:
			_engage(d, beast)
	visible = true
	start_fight()


## Most fighters a side can have in a real fight (the stage has room for two ranks of three).
const MAX_REAL_ALLIES := 6

func _engage(d, beast) -> void:
	d.enter_fight({"kind": "hunt", "viewed": true}, beast)
	real.engaged.append(d)
	beast.attackers[d.id] = true


## Actual arrivals only. The Season's pathfinding and AI decide who comes.
func _join_arrivals() -> void:
	if not is_real() or battle == null or not battle.result.is_empty() or not _beat.is_empty() or not need.is_empty():
		return
	var beast = real.get("beast")
	if not is_instance_valid(beast) or real.applied:
		return
	var came: Array = []
	for d in _cast():
		if battle.side("ally").size() + came.size() >= MAX_REAL_ALLIES:
			break
		if d.fight != null or d.dead or d.gone or d.asleep or d.is_down() or d.activity != "fight_beast":
			continue
		if d in real.engaged or sim.combat._get_encounter().is_peaceful(d):
			continue
		if sim.combat._near(d.tile, beast.tile, 2) and sim.map.in_view(d.tile, beast.tile):
			came.append(d)
	if came.is_empty():
		return
	var me = _player()
	for d in came:
		_journal("bout_join", [int(d.id)])
		_engage(d, beast)
		var spec := _disciple_spec("ally", d, "ai")
		spec["affection"] = clampf(float(me.rel_to(d.id)["affection"]) if me != null and me.has_method("rel_to") else 0.5, 0.0, 1.0)
		var f = R.make_disciple(spec, T)
		R.bind_gear(f)
		f.hp = maxf(1.0, f.max_hp * float(d.health()))
		f.cap = R.cap_of(f, T)
		battle.flow.enter(f)
		battle.arrive(f, beast)
		# allies stand before enemies, in step with setup (see _spec_for)
		battle.fighters.insert(setup["allies"].size(), f)
		setup["allies"].append(spec)

	# The stage is rebuilt with the newcomers; the beasts' nodes carry over, so take them off it first.
	for f in battle.fighters:
		if f.src != null and is_instance_valid(f.src) and f.src.get_parent() != null:
			f.src.get_parent().remove_child(f.src)
	_build_stage()


func is_real() -> bool:
	return not real.is_empty()


func close() -> void:
	if is_real():
		_apply_real()
		real = {}
		setup = {}
	Engine.time_scale = 1.0
	_stop_music()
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
	if sim != null and sim.get("bug_note") != null and sim.bug_note.is_open():
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if is_real() and (event.keycode == KEY_F6 or event.keycode == KEY_ESCAPE):
		# A real fight can't be put down: run (Flee) or see it through. Once over, Esc goes back.
		if battle != null and not battle.result.is_empty():
			close()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_F6:
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif visible and event.keycode == KEY_SPACE and _battle_ui.visible and (_strike_btn.visible or _turn.get("step", "") == "combo"):
		if _turn.get("step", "") == "combo":
			_continue_combo()
		else:
			_strike_now()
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
	_stop_music()
	_clear_stage()
	_end_live()
	battle = null
	_battle_ui.visible = false
	_bars_k = 0.0
	for b in _bars:
		b.visible = false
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
	# The real beast stays in the temple: the fight gets a copy built from the same seed and spec.
	var rb = s.get("real")
	if rb != null and is_instance_valid(rb) and sim != null and sim.get("combat") != null:
		return sim.combat._get_encounter()._build({"seed": int(rb.seed_value)})
	var b = Beast.new()
	var bi = int(s.get("builder", -1))
	if bi >= 0 and bi < _builder.size():
		b.generate_custom(_builder[bi])
	else:
		var seed_value := int(s.get("seed", 1))
		b.generate_from(seed_value, false, true)
		# Serpents, cats and apes wear the new art, never the old drawings.
		# The game's generator never rolls an ape (it has no old drawing), so one random pick in
		# three is a Great Ape here.
		var dressed := SeasonBeasts.dressed(seed_value, "ape" if seed_value % 3 == 0 else b.base_id)
		if not dressed.is_empty():
			b.free()
			b = Beast.new()
			b.generate_custom(dressed)
	return b


# ================================================================ the fight

func _fighters_from(s: Dictionary, force_ai := false) -> Array:
	var out: Array = []
	for spec in s["allies"] + s["enemies"]:
		var f
		if spec["kind"] == "beast":
			var b = _make_beast_node(spec)
			f = R.make_beast(b, T, spec["side"])
			if spec.get("real") != null:
				_carry_beast_wounds(f, spec["real"])
		else:
			var d: Dictionary = spec.duplicate()
			d["stats"] = (spec["stats"] as Dictionary).duplicate()
			if force_ai:
				d["control"] = "ai"
			f = R.make_disciple(d, T)
			if is_real() and d.get("who") != null and is_instance_valid(d["who"]) and d["who"].has_method("health"):
				R.bind_gear(f)
				f.hp = maxf(1.0, f.max_hp * float(d["who"].health()))   # comes in as hurt as they are
				R.carry_limbs(f, d["who"])
		out.append(f)
	return out


func start_fight() -> void:
	if setup["allies"].is_empty() or setup["enemies"].is_empty():
		_batch_label.text = "Each side needs at least one fighter."
		return
	_clear_stage()
	battle = Battle.new({"fighters": _fighters_from(setup), "mode": setup["mode"], "terms": setup["terms"],
		"fire": setup["fire"], "tuning": T, "seed": _rng.randi(), "kungfu": _arena(), "plain": true})
	if is_real():
		battle.flow.watchers = Story.onlookers(sim, battle)
		# Practice tuning must not change the length of a Season minute.
		battle.T.ticksPerMinute = R.default_tuning().ticksPerMinute
		battle.minute_elapsed.connect(_advance_temple)
		if real.beast != null:
			_resume_hunt(real.get("handoff"))
			real.erase("handoff")
	_acc = 0.0
	need = {}
	_ev_seen = 0
	running = true
	_setup_box.visible = false
	_battle_ui.visible = true
	_shade.color = Color(0.03, 0.02, 0.04, 0.12)
	_log.clear()
	_clear_decide()
	_build_stage()
	_start_music()
	Sfx.play(self, "gong", -4.0, 0.0)


## Opening the player view mid-hunt must not refill existing bars or give
## a new arrival a fresh opening roll.
func _resume_hunt(previous) -> void:
	if previous != null:
		battle.entrants = previous.battle.entrants.duplicate()
		battle.last_beast_target = previous.battle.last_beast_target
		battle.last_beast_strike = previous.battle.last_beast_strike - previous.battle.tick
	for f in battle.fighters:
		var node = real.beast if f.kind == "beast" else f.who
		var old = previous.fighter_of(node) if previous != null else null
		if old != null and old.alive():
			f.atb = minf(f.cap, old.atb)
			f.parts = old.parts.duplicate(true)
		elif f.kind == "disciple" and previous != null:
			battle.arrive(f, real.beast)
		if f.kind == "disciple":
			battle.entrants[f.who.id] = true


## The real ground the fight will stand on (scripts/kungfu/arena.gd), or a practice yard.
func _arena():
	if sim == null or sim.get("map") == null or sim.get("weather") == null:
		return Arena.practice()
	_stage_spot = real.get("stage_spot", []) if is_real() else []
	if _stage_spot.is_empty():
		_stage_spot = _battle_spot()
		if is_real():
			real.stage_spot = _stage_spot
	var c: Vector3 = _stage_spot[0]
	var a = Arena.of_map(sim, Vector2(c.x, c.z), CLEAR_RADIUS, 7.5, _toward_camera(float(_stage_spot[1])))
	a.real = is_real()
	return a


## Which way the camera stands from the fight, on the map.
func _toward_camera(yaw: float) -> Vector2:
	var v := Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0, 0, 1)
	return Vector2(v.x, v.z)


func _clear_stage(free_beasts := true) -> void:
	for c in _stage.get_children():
		c.queue_free()
	_clash = {}
	_beat = {}
	Engine.time_scale = 1.0
	_target_mark = null     # it lives in _plates, freed just below
	for n in _live_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_live_nodes.clear()
	for c in _plates.get_children():
		c.queue_free()
	if _roster != null:
		for c in _roster.get_children():
			_roster.remove_child(c)     # at once: the next fight rebuilds the boxes by name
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
	var spot: Array = _stage_spot
	if spot.is_empty():
		spot = _battle_spot()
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
	dv.battle_actor_ids.clear()
	dv.battle_beast = real.get("beast") if is_real() else null
	for f in battle.fighters:
		if is_real() and f.kind == "disciple" and f.who != null:
			dv.battle_actor_ids[f.who.id] = true
	if dv.get("diorama") != null and dv.diorama.has_method("set_clear_area"):
		dv.diorama.set_clear_area(Vector2(focus.x, focus.z), CLEAR_RADIUS, _toward_camera(yaw))    # the furniture steps aside too
	for side in by_side:
		var list: Array = by_side[side]
		for i in list.size():
			var f = list[i]
			var n := Fighter3D.new()
			var ok := false
			if f.kind == "beast":
				var b = f.src if f.src != null and is_instance_valid(f.src) else _make_beast_node(_spec_for(f))
				f.src = b
				ok = n.setup_beast(str(b.art_dir), CustomMonsters.draw_scale(b.base_id, float(b.scale_f)), side, b)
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
			if not f.has_meta("staged"):
				var at: Vector3 = focus + _live_offset(side, i, list.size(), big, yaw)
				f.pos = battle.flow.arena.land(Vector2(at.x, at.z))
				f.set_meta("staged", true)
				f.moved = false
			n.position = Vector3(f.pos.x, 0.0, f.pos.y)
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
	_apply_frame(_frame(_live_nodes, WIDE_MIN_DIST, false))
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
	if f.gear != null:
		var held = f.gear.hand_of(f.who)
		return held if held != null else {}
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
			ok = n.setup_disciple(body, layers, side, pu.armed and f.gear == null, sword.get("spec", {}))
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
	if is_real() and is_instance_valid(real.get("beast")):
		me = real.beast.tile
	elif pl != null:
		me = pl.tile
	elif sim.get("camera") != null:
		me = Vector2i((sim.camera.position / 32.0).floor())
	var R := 40
	var N := 2 * R + 1
	var sat := PackedInt32Array()
	sat.resize((N + 1) * (N + 1))
	var scenery := PackedInt32Array()      # water, trees, walls and furniture: things to fight with
	scenery.resize((N + 1) * (N + 1))
	for y in N:
		var run := 0
		var extra := 0
		for x in N:
			var t := me + Vector2i(x - R, y - R)
			# Low furniture does not spoil a spot: it is something to fight with.
			run += 1 if map.room_at(t) in ["", "courtyard"] and (Arena.LOOSE.has(map.objects.get(t, "")) or (map.walkable(t) and not map.objects.has(t))) else 0
			sat[(y + 1) * (N + 1) + x + 1] = sat[y * (N + 1) + x + 1] + run
			var pond: bool = map.in_bounds(t) and map.kind[map.idx(t)] == map.WATER
			extra += (6 if Arena.LOOSE.has(map.objects.get(t, "")) else 3 if pond else 1) if pond or map.objects.has(t) else 0
			scenery[(y + 1) * (N + 1) + x + 1] = scenery[y * (N + 1) + x + 1] + extra
	var lively := func(x: int, y: int) -> float:
		var x0 := maxi(0, x - 6)
		var y0 := maxi(0, y - 6)
		var x1 := mini(N, x + 7)
		var y1 := mini(N, y + 7)
		return minf(24.0, float(scenery[y1 * (N + 1) + x1] - scenery[y0 * (N + 1) + x1] - scenery[y1 * (N + 1) + x0] + scenery[y0 * (N + 1) + x0]))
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
				var score: float = float(box.call(w[0], w[1], w[2], w[3])) - Vector2(x - R, y - R).length() * (4.0 if is_real() else 1.5) + lively.call(x, y) * 1.2
				if score > best_score:
					best_score = score
					best = me + Vector2i(x - R, y - R)
					best_yaw = yaw
	var p: Vector2 = map.tile_center(best)
	return [Vector3(p.x / 32.0, 0.0, p.y / 32.0), best_yaw]


## The camera goes back to the overworld view.
func _end_live() -> void:
	var dv = _diorama()
	if dv != null:
		dv.battle_actor_ids.clear()
		dv.battle_beast = null
		dv.battle_focus = null
	if dv != null and dv.get("diorama") != null and dv.diorama.has_method("set_clear_area"):
		dv.diorama.set_clear_area(null, 0.0)
	_live = false
	_back.visible = true


func _update_live_plates() -> void:
	_update_markers()


## Head markers follow their fighters; the hovered (or targeted) one shows its name, and its
## row in the ranks panel lights up.
func _update_markers() -> void:
	var mouse := get_viewport().get_mouse_position()
	var hov := -1
	for id in _nodes:
		var e: Dictionary = _nodes[id]
		if e.get("plate") != null and is_instance_valid(e["plate"]) and e["plate"].get_global_rect().has_point(mouse):
			hov = id
	for id in _nodes:
		var e: Dictionary = _nodes[id]
		if hov < 0 and e.get("marker") != null and is_instance_valid(e["marker"]) and e["marker"].visible \
				and mouse.distance_to(e["marker"].position + Vector2(0, -10)) < 14.0:
			hov = id
	_hover_id = hov
	var tid := int(_target_mark.get_meta("id", -1)) if _target_mark != null and is_instance_valid(_target_mark) and _target_mark.visible else -1
	var actor := -1
	if not _beat.is_empty() and _beat.get("att") != null and is_instance_valid(_beat["att"]):
		for id in _nodes:
			if _nodes[id].get("f3d") == _beat["att"]:
				actor = id
	for f in battle.fighters:
		var e: Dictionary = _nodes.get(f.id, {})
		if e.is_empty() or e.get("marker") == null or not is_instance_valid(e["marker"]):
			continue
		var mk: Control = e["marker"]
		mk.visible = f.alive()
		mk.position = _marker_at(e)
		mk.position.y = maxf(mk.position.y, maxf(58.0, _letterbox_h()) + 22.0)   # a tall beast's stays on screen
		var lit: bool = f.id == hov
		mk.scale = Vector2.ONE * (1.35 if lit else 1.0)
		e["tag"].visible = lit
		if lit:
			e["tag"].position = Vector2(-e["tag"].get_minimum_size().x * 0.5, -40)
		var sb: StyleBoxFlat = e["row_box"]
		var c: Color = e["col"]
		if f.id == tid:
			c = Color(1.0, 0.35, 0.25)
		var on: bool = lit or f.id == tid or f.id == actor
		sb.border_color = Color(c, 0.95 if on else 0.0)
		sb.bg_color = Color(c, 0.16) if on else Color(0, 0, 0, 0)
		e["plate"].modulate.a = 1.0 if f.alive() else 0.45


## The spec a fighter was made from (beasts are rebuilt for the stage from it).
func _spec_for(f) -> Dictionary:
	var specs: Array = setup["allies"] + setup["enemies"]
	var i = battle.fighters.find(f)
	return specs[i] if i >= 0 and i < specs.size() else {}


func _make_plate(f, entry: Dictionary, k: float) -> void:
	var ally: bool = battle.fighters.find(f) < setup["allies"].size()
	var col: Color = H.GOLD if f.control == "player" else (H.JADE if ally else H.VERMILION)
	# the row in the ranks panel
	# foes on top (there are usually fewer of them, so they never scroll out of sight), then yours
	if _roster.get_child_count() == 0:
		for nm_ in ["foes", "split", "ours"]:
			var box: Control
			if nm_ == "split":
				box = H.label("— against —", 10, Color(H.PAPER, 0.5))
				box.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			else:
				box = VBoxContainer.new()
				box.add_theme_constant_override("separation", 3)
			box.name = nm_
			_roster.add_child(box)
	var row = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(col, 0.0)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(2)
	sb.set_corner_radius_all(2)
	row.add_theme_stylebox_override("panel", sb)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	# one line per fighter: marker colour, name, blood, qi; wounds on a second line when there are any
	var line = HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	v.add_child(line)
	line.add_child(H.label("◆", 10, col))
	var nm = H.label(f.name + (" (you)" if f.control == "player" else ""), 12, H.GOLD if f.control == "player" else H.PAPER)
	nm.clip_text = true
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.size_flags_stretch_ratio = 1.3
	line.add_child(nm)
	var hp = ProgressBar.new()
	hp.show_percentage = false
	hp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp.custom_minimum_size = Vector2(0, 6)
	hp.max_value = f.max_hp
	_bar_style(hp, H.BLOOD)
	line.add_child(hp)
	var hp_n = H.label("%d" % int(f.hp), 11, H.PAPER)
	line.add_child(hp_n)
	entry["hp_n"] = hp_n
	var atb = ProgressBar.new()
	atb.show_percentage = false
	atb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	atb.custom_minimum_size = Vector2(0, 6)
	atb.max_value = f.cap
	_bar_style(atb, H.QI)
	line.add_child(atb)
	var st = H.label("", 10, Color(H.PAPER, 0.7))
	st.clip_text = true
	st.visible = false
	v.add_child(st)
	_roster.get_node("ours" if ally else "foes").add_child(row)
	# a small marker over the head: no names, no bars, so a crowd can't build a tower of them
	var mk = Control.new()
	mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chev = H.label("▼", 13, col)
	chev.add_theme_color_override("font_outline_color", Color.BLACK)
	chev.add_theme_constant_override("outline_size", 4)
	chev.position = Vector2(-6, -18)
	mk.add_child(chev)
	var tag = H.label(f.name, 12, H.PAPER)        # shown only while hovered
	tag.add_theme_color_override("font_outline_color", Color.BLACK)
	tag.add_theme_constant_override("outline_size", 5)
	tag.visible = false
	mk.add_child(tag)
	_plates.add_child(mk)
	var top = 90.0 if f.kind == "beast" else 30.0
	if f.kind == "beast" and entry.get("beast") != null:
		top *= float(entry["beast"].scale_f) * entry["beast"].scale.x
	entry["head"] = top
	entry["k"] = k
	entry["plate"] = row
	entry["row_box"] = sb
	entry["col"] = col
	entry["marker"] = mk
	entry["tag"] = tag
	entry["hp"] = hp
	entry["atb"] = atb
	entry["status"] = st
	mk.position = _marker_at(entry)


## Where a fighter's head marker sits on screen.
func _marker_at(e: Dictionary) -> Vector2:
	if e.has("f3d") and is_instance_valid(e["f3d"]) and _live:
		var dv = _diorama()
		if dv != null and dv.rig != null and dv.rig.camera != null:
			var n = e["f3d"]
			return dv.rig.camera.unproject_position(n.global_position + Vector3(0, n.head_height * 1.04, 0))
	var k: float = e.get("k", 1.0)
	return e["spot"] * k + Vector2(0, -float(e.get("head", 40.0)) * k)


func _bar_style(bar: ProgressBar, col: Color) -> void:
	H.bar_style(bar, col)


func _process(delta: float) -> void:
	# F2 must freeze the foreground ATB clock as well as the world clock.
	if sim != null and sim.get("bug_note") != null and sim.bug_note.is_open():
		return
	if not visible or battle == null or not _battle_ui.visible:
		return
	_run_beat(delta)
	if running and need.is_empty() and _beat.is_empty():
		_acc += SPEEDS[speed_i] * TICKS_PER_SEC * delta
		var n = int(_acc)
		_acc -= n
		if n > 0:
			var r: Dictionary = battle.step(n)
			if r["need"] != "tick":
				_on_need(r)
	_flush_events()
	_update_plates()
	_update_markers()
	_place_target()
	_update_my_atb()
	_update_act_buttons()
	_update_bars(delta)
	_update_aim()
	_place_barks()
	if _beat.is_empty() and not _beat_keep.is_empty() and _ev_seen >= battle.events.size():
		# a chained beat never came: pull the camera back out
		var dv = _diorama()
		if dv != null:
			dv.battle_focus = _beat_keep["focus"]
			dv.battle_distance = _beat_keep["dist"]
		_beat_keep = {}


func _update_plates() -> void:
	for f in battle.fighters:
		var e: Dictionary = _nodes.get(f.id, {})
		if e.is_empty():
			continue
		if f.gear != null:
			var held = f.gear.hand_of(f.who)
			var uid: int = held.uid if held != null else -1
			if e.get("grip_uid", -2) != uid:
				e.grip_uid = uid
				if e.has("f3d"):
					e.f3d.show_held(held)
				elif e.node is Puppet:
					e.node.show_held(held)
		e["hp"].value = f.hp
		if e.has("hp_n"):
			e["hp_n"].text = "%d" % int(maxf(0.0, f.hp))
		e["atb"].value = maxf(0.0, f.atb)
		(e["atb"].get_theme_stylebox("fill") as StyleBoxFlat).bg_color = H.QI_READY if f.atb >= T.attackCost else H.QI
		var tags: Array = []
		if f.out != "":
			tags.append(f.out)
		if f.disarmed:
			tags.append("disarmed")
		if f.team != null:
			tags.append("team attack ready" if f.team.get("waiting", false) else "team partner")
		# The presentation Beast is a separate copy of the Season beast. When
		# a sever occurs, synchronize it immediately instead of waiting until
		# the world fight closes, so the next pose already lacks the limb.
		if f.kind == "beast" and is_instance_valid(f.src):
			var missing: Array = R._world_part_keys(f.src).keys().filter(func(k): return f.parts.any(func(p): return p.key == k and p.severed))
			if missing != e.get("severed_visual", []):
				e["severed_visual"] = missing
				R.write_beast_parts(f, f.src)
		var crip = f.parts.filter(func(p): return p["crippled"] and not p["severed"]).size()
		var sev = f.parts.filter(func(p): return p["severed"]).size()
		if crip:
			tags.append("%d crippled" % crip)
		if sev:
			tags.append("%d severed" % sev)
		_flow_tags(f, tags)
		if e.has("f3d") and is_instance_valid(e["f3d"]) and f.kind == "disciple":
			e["f3d"].missing = f.parts.filter(func(p): return p["severed"]).map(func(p): return p["key"])
			e["f3d"].veiled = f.status.has("veil")
		e["status"].text = "  ".join(tags)
		e["status"].visible = not tags.is_empty()
		if e.has("f3d"):
			if is_instance_valid(e["f3d"]):
				if e["f3d"].out != f.out:
					e["f3d"].set_out(f.out)
				if f.gear == null:
					e["f3d"].set_sword_visible(R.has_sword(f))
			continue
		var node: Node2D = e["node"]
		if f.out != "" and is_instance_valid(node):
			node.modulate = Color(0.45, 0.45, 0.45, 0.6) if f.out != "fled" else Color(1, 1, 1, maxf(0.0, node.modulate.a - 0.02))
			if f.out == "fled":
				node.position.x += 3.0
	_top_label.text = "Minute %d%s" % [battle.minute, "  ·  over" if not battle.result.is_empty() else ("" if running else "  ·  paused")]


func _flush_events() -> void:
	while _ev_seen < battle.events.size():
		if not _beat.is_empty() and _beat["phase"] != "settle":
			return      # the blow hasn't landed on screen yet
		var e: Dictionary = battle.events[_ev_seen]
		_ev_seen += 1
		if not _beat.is_empty() and e["kind"] in ["attack", "team"]:
			_end_beat(true)
		var col = {"attack": "#f0e6d0", "team": "#7fd6b8", "crit": "#ff7a5a", "sever": "#ff5a4a", "death": "#ff5a4a", "fallen": "#ff5a4a",
			"cripple": "#f0a040", "crime": "#ff8a7a", "end": "#ffd24a", "miss": "#a8a090", "dodge": "#a8c8ff", "block": "#c8d0ff",
			"trick": "#ffd9a0", "answer": "#bfe3ff", "opening": "#ffe28a", "exploit": "#ffb347", "tell": "#ff9a8a", "insight": "#c9f0b0", "secret": "#ff9fe0",
			"topple": "#ffb0a0", "splash": "#9ad0ff", "slam": "#e0b080", "shaken": "#d0a8ff", "blade": "#ffe9a8"}.get(e["kind"], "#d8d0c0")
		_log.append_text("[color=#8a8070]%d′[/color] [color=%s]%s[/color]\n" % [e["t"], col, _story_text(e)])
		_walk(e.get("moves", []))
		_sound_for(e)
		_bark_for(e)
		if e.has("att") and e["kind"] in ["attack", "team"]:
			_last_move[e["att"]] = e.get("move")
			_animate_attack(e)
			if _start_beat(e):
				return
		if e.has("target") and _nodes.has(e["target"]):
			if e.get("miss", false):
				_float(e["target"], "Dodged" if e["kind"] == "dodge" else "Miss", Color(0.8, 0.9, 1.0))
			elif e.has("dmg"):
				var wf = _fighter(e["target"])
				var frac: float = float(e["dmg"]) / maxf(1.0, wf.max_hp if wf != null else 100.0)
				var word := "CRITICAL!" if e["kind"] == "crit" else ("Heavy blow!" if frac >= 0.2 else ("Hit!" if frac >= 0.07 else "Graze"))
				_float(e["target"], "%s · %d" % [word, int(e["dmg"])], Color(1, 0.75, 0.25) if e["kind"] == "crit" else (Color(1, 0.55, 0.45) if frac >= 0.2 else Color.WHITE))
				_animate_hit(e)
				_hit_fx(e)
				_shake = 0.22 if e["kind"] == "crit" else 0.12
		_show_flow(e)
	if battle.flow != null and _beat.is_empty():
		_walk(battle.flow.take_moves())
		_settle_frame()


func _animate_attack(e: Dictionary) -> void:
	var a: Dictionary = _nodes.get(e["att"], {})
	var d: Dictionary = _nodes.get(e.get("def", -1), {})
	if a.is_empty():
		return
	if speed_i <= 1 and _batch.is_empty():
		Sfx.play(self, "swing", -8.0)
	if a.has("f3d"):
		# A reaction prompt already selected and held this precise attack
		# animation. The chronicle event must not restart it underneath.
		if _clash.get("att") == a["f3d"] or _beat.get("att") == a["f3d"]:
			return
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
	var l = H.label(text, 24, col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	_plates.add_child(l)
	var at: Vector2 = _head_screen(id)
	l.position = at + Vector2(-l.get_minimum_size().x * 0.5, -20.0)
	l.position.y = maxf(l.position.y, _letterbox_h() + 50.0)
	l.set_meta("float", id)
	for o in _plates.get_children():        # two words at once stack instead of overprinting
		if o != l and o.has_meta("float") and Rect2(o.position, o.size).grow(4).intersects(Rect2(l.position, l.get_minimum_size())):
			l.position.y = o.position.y + 30.0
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
	# film letterbox: slides in for every close-up, under the rest of the HUD
	for top_bar in [true, false]:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_TOP_WIDE if top_bar else Control.PRESET_BOTTOM_WIDE)
		b.set_meta("top", top_bar)
		_cine.add_child(b)
		_bars.append(b)
	var top = HBoxContainer.new()
	top.position = Vector2(14, 10)
	top.add_theme_constant_override("separation", 8)
	_battle_ui.add_child(top)
	var tp = H.frame(H.LACQUER, 8)
	var th = HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	th.add_child(H.seal("戰", 14))
	_top_label = H.label("Minute 0", 15, H.GOLD)
	th.add_child(_top_label)
	tp.add_child(th)
	top.add_child(tp)
	_play_btn = H.button("Pause")
	_play_btn.pressed.connect(func(): running = not running; _play_btn.text = "Pause" if running else "Play")
	top.add_child(_play_btn)
	_speed_btn = H.button("Speed: Normal")
	_speed_btn.pressed.connect(func(): speed_i = (speed_i + 1) % SPEEDS.size(); _speed_btn.text = "Speed: " + SPEED_NAMES[speed_i])
	top.add_child(_speed_btn)
	var again = H.button("Restart")
	again.pressed.connect(start_fight)
	top.add_child(again)
	var teams = H.button("Change teams")
	teams.pressed.connect(_show_setup)
	top.add_child(teams)
	var cl = H.button("Close (F6)")
	cl.pressed.connect(close)
	top.add_child(cl)
	_act_box = HBoxContainer.new()
	top.add_child(_act_box)
	# your own qi bar, big, just above the panels: when it fills, it's your move
	_my_atb = VBoxContainer.new()
	_my_atb.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)      # over the ranks and chronicle:
	_my_atb.anchor_left = 0.48                                  # the choices grow up beside it
	_my_atb.offset_left = 0
	_my_atb.offset_right = -24
	_my_atb.offset_top = -276
	_my_atb.offset_bottom = -218
	_my_atb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_my_atb.add_theme_constant_override("separation", 3)
	_battle_ui.add_child(_my_atb)
	_my_atb_label = H.label("", 17, H.GOLD)
	_my_atb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_my_atb_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_my_atb_label.add_theme_constant_override("outline_size", 6)
	_my_atb.add_child(_my_atb_label)
	var ab = HBoxContainer.new()
	ab.add_theme_constant_override("separation", 6)
	_my_atb.add_child(ab)
	ab.add_child(H.seal("氣", 16, Color(0.15, 0.3, 0.55)))
	_my_atb_bar = ProgressBar.new()
	_my_atb_bar.show_percentage = false
	_my_atb_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_my_atb_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_my_atb_bar.custom_minimum_size = Vector2(0, 22)
	H.bar_style(_my_atb_bar, H.QI)
	ab.add_child(_my_atb_bar)
	_notch = ColorRect.new()
	_notch.color = H.GOLD
	_notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notch.size = Vector2(2, 30)
	_my_atb_bar.add_child(_notch)
	_strike_btn = H.button("出手 · Strike now  [Space]")
	_strike_btn.visible = false
	_strike_btn.pressed.connect(_strike_now)
	ab.add_child(_strike_btn)
	var bottom = HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -DECIDE_TALL
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_bottom = -10
	bottom.add_theme_constant_override("separation", 10)
	_battle_ui.add_child(bottom)
	var dp = H.frame()
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dp.size_flags_stretch_ratio = 1.4
	dp.size_flags_vertical = Control.SIZE_SHRINK_END
	dp.custom_minimum_size.y = 200
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(dp)
	_decide_box = dp
	var dsc = ScrollContainer.new()
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dp.add_child(dsc)
	_decide = VBoxContainer.new()
	_decide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_decide.add_theme_constant_override("separation", 8)
	dsc.add_child(_decide)
	# the ranks: every fighter's blood and qi in one fixed panel, so nothing floats over the
	# fight or piles up above a crowd
	var rp = H.frame()
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp.size_flags_stretch_ratio = 0.62
	rp.size_flags_vertical = Control.SIZE_SHRINK_END
	rp.custom_minimum_size.y = 200
	bottom.add_child(rp)
	var rv = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	rp.add_child(rv)
	rv.add_child(H.heading("陣", "Ranks", 14))
	var rsc = ScrollContainer.new()
	rsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(rsc)
	_roster = VBoxContainer.new()
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster.add_theme_constant_override("separation", 3)
	rsc.add_child(_roster)
	var lp = H.frame()
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.size_flags_vertical = Control.SIZE_SHRINK_END
	lp.custom_minimum_size.y = 200
	bottom.add_child(lp)
	var lv = VBoxContainer.new()
	lp.add_child(lv)
	lv.add_child(H.heading("錄", "Chronicle", 14))
	_log = Style.rich()
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 13)
	_log.add_theme_color_override("default_color", H.PAPER)
	lv.add_child(_log)
	_battle_ui.visible = false


## The choices take the height they need, up to DECIDE_TALL.
func _fit_decide() -> void:
	if _decide_box == null:
		return
	var want := clampf(_decide.get_combined_minimum_size().y + 28.0, 200.0, DECIDE_TALL - 10.0)
	if _decide_box.custom_minimum_size.y != want:
		_decide_box.custom_minimum_size.y = want


func _update_my_atb() -> void:
	_fit_decide()
	if _my_atb == null:
		return
	var me = null
	for f in battle.fighters:
		if f.control == "player" and f.alive():
			me = f
			break
	_my_atb.visible = me != null and battle.result.is_empty()
	if me == null:
		return
	_my_atb_bar.max_value = me.cap
	_my_atb_bar.value = maxf(0.0, me.atb)
	_notch.visible = me.cap > T.attackCost
	if _notch.visible:
		_notch.position = Vector2(_my_atb_bar.size.x * T.attackCost / me.cap - 1.0, -4.0)
	var ready: bool = me.atb >= T.attackCost
	if ready and not _was_ready:
		Sfx.play(self, "ready", -6.0, 0.0)
	_was_ready = ready
	var footing := "   根 Root %d · 心 Heart %d" % [int(me.root), int(me.heart)] if battle.flow != null and not battle.flow.plain else ""
	var fill := _my_atb_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if ready:
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		fill.bg_color = H.QI_READY.lerp(Color(1.0, 0.96, 0.75), k)
		_my_atb_label.text = ("%s  ·  READY TO STRIKE" % me.name) if me.atb >= me.cap - 0.001 \
			else ("%s  ·  ready: strike now, or keep gathering qi to defend" % me.name)
		_my_atb_label.text += footing
		_my_atb_label.modulate.a = 0.75 + 0.25 * k
	else:
		fill.bg_color = H.QI
		_my_atb_label.text = "%s  ·  gathering qi" % me.name + footing
		_my_atb_label.modulate.a = 0.85


func _clear_decide() -> void:
	for c in _decide.get_children():
		c.queue_free()


func _say_decide(text: String, size := 16, col := H.GOLD) -> Label:
	var l = H.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_decide.add_child(l)
	return l


func _head_decide(ch: String, text: String) -> void:
	_decide.add_child(H.heading(ch, text, 17))


func _flow() -> HFlowContainer:
	var h = HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	h.add_theme_constant_override("v_separation", 6)
	_decide.add_child(h)
	return h


func _opt_button(parent: Control, text: String, sub: String, ok: bool, cb: Callable) -> Button:
	var b = H.button(text + ("\n" + sub if sub != "" else ""))
	b.disabled = not ok
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _on_need(r: Dictionary) -> void:
	need = r
	match r["need"]:
		"turn":
			_turn = {"f": r["f"], "step": "combo" if r.get("combo", false) else "action"}
			_draw_turn()
		"react":
			_draw_react(r["pending"])
			if r.pending.kind not in ["claim", "mercy"]:
				_start_clash(r["pending"])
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
	if battle.pending != null and need.get("need") == "react":
		_draw_react(battle.pending)
		return
	_end_aim_camera()
	need = {}
	_clear_decide()
	_end_clash()


## The blow is coming: the attacker freezes at the top of the swing and the camera closes in on
## the two of them, with the target marked, while you choose how to answer it.
func _start_clash(a: Dictionary) -> void:
	_show_target(a)
	if not _live:
		return
	var ae: Dictionary = _nodes.get(a["att"].id, {})
	var de: Dictionary = _nodes.get(a["def"].id, {})
	if not ae.has("f3d") or not de.has("f3d"):
		return
	var dv = _diorama()
	var an = ae["f3d"]
	var dn = de["f3d"]
	an.face_toward(dn.position)
	an.hold_windup(a.get("move") if a.get("move") is Dictionary else {"kind": a.get("kind", "")}, _rng)
	_clash = {"att": an, "def": dn, "focus": dv.battle_focus, "dist": dv.battle_distance}
	var mid: Vector3 = (an.position + dn.position) * 0.5
	if _apply_frame(_frame([an, dn], CLOSE_MIN_DIST, true)):
		return
	dv.battle_focus = mid + Vector3(0, 0.5, 0)
	var big: bool = an.kind == "beast" or dn.kind == "beast" or an.kind == "flat" or dn.kind == "flat"
	dv.battle_distance = CLASH_DISTANCE + (2.5 if big else 0.0) + an.position.distance_to(dn.position) * 0.6


func _end_clash() -> void:
	if _target_mark != null and is_instance_valid(_target_mark):
		_target_mark.visible = false
	if _clash.is_empty():
		return
	var dv = _diorama()
	if is_instance_valid(_clash["att"]):
		_clash["att"].release_windup()
	if dv != null and _live and speed_i <= 1 and _batch.is_empty() and is_instance_valid(_clash["att"]):
		# Keep the cinematic framing for the impact and reaction rather than
		# zooming back out the instant the player presses Block or Dodge.
		var slow := 2.0 if speed_i == 0 else 1.0
		_beat = {"att":_clash["att"],"def":_clash["def"],"focus":_clash["focus"],"dist":_clash["dist"],
			"phase":"swing","t":BEAT_WINDUP*slow,"slow":slow}
	elif dv != null and _live:
		dv.battle_focus = _clash["focus"]
		dv.battle_distance = _clash["dist"]
	_clash = {}


func _show_target(a: Dictionary) -> void:
	if _target_mark == null or not is_instance_valid(_target_mark):
		_target_mark = H.label("", 20, Color(1.0, 0.35, 0.25))
		_target_mark.add_theme_color_override("font_outline_color", Color.BLACK)
		_target_mark.add_theme_constant_override("outline_size", 6)
		_plates.add_child(_target_mark)
	var what: String = "THE SWORD" if a.get("disarm", false) else str(a["part"]["name"]).to_upper()
	_target_mark.text = "▼ TARGET · %s" % what
	_target_mark.set_meta("id", a["def"].id)
	_target_mark.visible = true
	_place_target()


func _place_target() -> void:
	if _target_mark == null or not is_instance_valid(_target_mark) or not _target_mark.visible:
		return
	var e: Dictionary = _nodes.get(int(_target_mark.get_meta("id", -1)), {})
	if e.is_empty():
		return
	var p: Vector2 = _marker_at(e) + Vector2(0, -20)
	_pulse += get_process_delta_time()
	_target_mark.position = p + Vector2(-_target_mark.size.x * 0.5, -_target_mark.size.y - 4.0 - absf(sin(_pulse * 5.0)) * 6.0)
	_target_mark.modulate.a = 0.75 + 0.25 * sin(_pulse * 10.0)


func _update_act_buttons() -> void:
	var ok: Array = []
	if battle.result.is_empty() and need.is_empty():
		ok = battle.fighters.filter(func(f): return f.control == "player" and f.alive() and f.atb >= T.attackCost and f.atb < f.cap \
			and not (f.team != null and f.team.get("waiting", false)))
	var key = ",".join(ok.map(func(f): return str(f.id)))
	if _act_box.get_meta("key", "") == key:
		return
	_act_box.set_meta("key", key)
	for c in _act_box.get_children():
		c.queue_free()
	var me = null
	for g in battle.fighters:
		if g.control == "player" and g.alive():
			me = g
			break
	_strike_btn.visible = me != null and ok.has(me)
	for f in ok:
		if f == me:
			continue
		var b = H.button("出手 · Act now" if ok.size() == 1 else "出手 · %s acts now" % f.name)
		b.pressed.connect(func(): battle.act_now(f); _on_need(battle.step(1)))
		_act_box.add_child(b)


func _continue_combo() -> void:
	if _turn.get("step", "") == "combo":
		_turn["step"] = "action"
		_draw_turn()


func _pass_turn() -> void:
	if need.get("need", "") != "turn":
		return
	battle.choose_turn({"type": "wait"})
	_turn = {}
	_resume()


func _strike_now() -> void:
	if battle == null or not need.is_empty() or not battle.result.is_empty():
		return
	for f in battle.fighters:
		if f.control == "player" and f.alive():
			if f.atb >= T.attackCost and f.atb < f.cap:
				battle.act_now(f)
				_on_need(battle.step(1))
			return


## A part's condition in words.
func _part_state(p: Dictionary) -> String:
	if p["severed"]:
		return "severed"
	if p["crippled"]:
		return "crippled"
	return H.wound_word(float(p["hp"]) / maxf(1.0, float(p["max"])))


func _draw_turn() -> void:
	_clear_decide()
	var f = _turn["f"]
	_head_decide("攻", "%s, your move%s" % [f.name, "  (your sword lies on the ground)" if f.disarmed else ""])
	var step: String = _turn["step"]
	if step == "combo":
		_say_decide("Qi to spare: %d of %d. Chain another blow, or pass and keep the qi for defence." % [int(f.atb), int(f.cap)], 14, H.PAPER)
		var crow = _flow()
		_opt_button(crow, "連 · Continue the combo  [Space]", "", true, _continue_combo)
		_opt_button(crow, "Pass", "back to gathering qi", true, _pass_turn)
		return
	if step == "action":
		var all: Array = battle.actions(f)
		var main := ["sword", "kungfu", "tool", "sever", "disarm"]
		var row = _flow()
		for a in all.filter(func(x): return x.type in main):
			var sub: String = "%d qi" % int(a["cost"])
			if a.type in ["sword", "kungfu"]:
				sub += " · plain blow, always works the same"
			if a.get("dishonour", false):
				sub += " · breaks the duel's terms!"
			if not a["ok"] and str(a.get("why", "")) != "":
				sub += " · " + str(a["why"])
			_opt_button(row, "Attack (%s)" % {"sword": "sword", "kungfu": "unarmed"}[a.type] if a.type in ["sword", "kungfu"] else a["label"], sub, a["ok"], _pick_action.bind(a))
		_draw_flow_actions(f, all)
		row = _flow()
		for a in all.filter(func(x): return x.type not in main and x.type not in ["tech", "trick", "move"]):
			var sub = ("%d qi" % int(a["cost"])) if a["cost"] > 0 else ""
			if a.get("dishonour", false):
				sub += " · breaks the duel's terms!"
			if not a["ok"] and str(a.get("why", "")) != "":
				sub += " · " + str(a["why"])
			_opt_button(row, a["label"], sub, a["ok"], _pick_action.bind(a))
		_opt_button(row, "Let the AI decide", "", true, _auto_answer)
		return
	var back = func(): _turn["step"] = "action"; _end_aim_camera(); _draw_turn()
	if step == "partner":
		_say_decide("Who do you call on?", 14, H.PAPER)
		var row = _flow()
		for g in battle.team_partners(f):
			_opt_button(row, g.name, H.bond_word(g.affection), true, func():
				_turn["partner"] = g
				_turn["foes"] = battle.foes(f)
				_turn["target"] = _turn["foes"][0]
				_turn["step"] = "part" if _turn["foes"].size() == 1 else "target"
				_draw_turn())
	elif step == "target":
		_say_decide("Strike at whom?" + ("  Or point at a part of any foe and click it." if _live and _turn["type"] not in ["disarm", "trick"] else ""), 14, H.PAPER)
		var row = _flow()
		for e in _turn["foes"]:
			_opt_button(row, e.name, H.wound_word(e.hp / maxf(1.0, e.max_hp)), true, func():
				_turn["target"] = e
				if _turn["type"] == "trick":
					battle.choose_turn({"type": "trick", "id": _turn["id"], "target": e})
					_resume()
					return
				_turn["step"] = "confirm" if _turn["type"] == "disarm" else "part"
				_draw_turn())
	elif step == "part":
		var tg = _turn["target"]
		var parts: Array = battle.severable(tg) if _turn["type"] == "sever" else tg.parts.filter(func(p): return not p["severed"])
		_say_decide("Where on %s do you aim?%s" % [tg.name, "  Point at a part to light it up, then click it." if _live else ""], 14, H.PAPER)
		var row = _flow()
		for p in parts:
			_opt_button(row, p["name"].capitalize(), "%d%% to hit · about %d damage · %s" % [int(_aim_pct(f, tg, p)), int(_est(f, tg, p)), _part_state(p) + _opening_note(f, tg, p)], true, func():
				_turn["part"] = p
				_turn["step"] = "confirm"
				_draw_turn())
		_draw_feint(tg)
	elif step == "confirm":
		var tg = _turn["target"]
		if _turn["type"] == "disarm":
			_say_decide("Strike at %s's sword. It won't wound them, but a good blow sends it flying." % tg.name, 14, H.PAPER)
		else:
			var p: Dictionary = _turn["part"]
			var pct: float = _aim_pct(f, tg, p)
			var txt := "%s's %s: %d%% to hit, about %d damage if they do not block." % [tg.name, p["name"], int(pct), int(_est(f, tg, p))]
			var t = _turn.get("tech")
			var seen: int = battle.flow.stale(f, tg, t) if battle.flow != null else 0
			if seen > 0:
				txt += " You used this %s of your last two: %d%% weaker and easier to dodge." % ["once" if seen == 1 else "both times", int(seen * battle.flow.STALE_DMG * 100.0)]
			txt += R.injury_hint(tg,p)
			if pct < 65.0:
				txt += " A blow that goes astray may land somewhere else, or miss outright."
			_say_decide(txt, 14, H.PAPER)
			_draw_feint(tg)
		var row = _flow()
		var verb: String = "Call on %s" % _turn["partner"].name if _turn["type"] == "team" else ("Sever it" if _turn["type"] == "sever" else "Strike")
		_opt_button(row, verb, "", true, func():
			battle.choose_turn({"type": _turn["type"], "target": _turn["target"], "part": _turn.get("part", _turn["target"].parts[0]), "partner": _turn.get("partner"), "tech": _turn.get("tech"), "feint": _turn.get("feint", false)})
			_resume())
		_opt_button(row, "Back", "", true, back)
		return
	var row2 = _flow()
	_opt_button(row2, "Back", "", true, back)


## An empty blow before the real one (虛招). Only a technique can lie, and only to a person.
func _draw_feint(tg) -> void:
	if battle.flow == null or tg.kind == "beast" or _turn.get("tech") == null or _turn.tech.strike == "":
		_turn["feint"] = false
		return
	if battle.flow.plain:
		_turn["feint"] = false
	var f = _turn["f"]
	var alone: float = battle.flow.tech_cost(f, _turn.tech, tg)
	var both: float = alone + battle.flow.FEINT_COST
	var bill := H.label("", 13, H.PAPER)
	var tell := func(on: bool):
		var cost: float = both if on else alone
		bill.text = "Costs %d qi in all: %d for the technique%s%s. You have %d%s." % [int(cost), int(_turn.tech.cost),
			", %d to reach them" % int(alone - _turn.tech.cost) if alone > float(_turn.tech.cost) else "",
			", %d for the feint" % int(battle.flow.FEINT_COST) if on else "", int(f.atb),
			", so you start your next turn's bar %d behind" % int(cost - f.atb) if cost > f.atb else ""]
	var btn: Button = H.button("虛  Feint first  (%d qi in all)" % int(both))
	if f.atb - both < battle.flow.DEBT:
		_turn["feint"] = false
		btn.disabled = true
	btn.toggle_mode = true
	btn.set_pressed_no_signal(_turn.get("feint", false))
	btn.tooltip_text = "Show one blow and land another. Clever answers miss it, but it hits less hard. Anybody who sees through it catches you wide open, and people learn to expect it from you."
	btn.toggled.connect(func(on): _turn["feint"] = on; tell.call(on))
	tell.call(_turn.get("feint", false))
	if battle.flow.plain:      # nobody feints in a plain fight, but the price still matters
		btn.free()
	else:
		_flow().add_child(btn)
	_decide.add_child(bill)


func _pick_action(a: Dictionary) -> void:
	var f = _turn["f"]
	var t: String = a["type"]
	if t in ["grab", "kick", "surrender", "feign"]:
		battle.choose_turn(a)
		_resume()
		return
	if t in ["recover", "wait", "draw", "clear", "swap"]:
		battle.choose_turn({"type": t})
		_resume()
		return
	if t == "move":
		battle.choose_turn(a)
		_resume()
		return
	_turn["type"] = t
	_turn["tech"] = a.get("tech")
	_turn["feint"] = false
	if t == "trick":
		if a.targets.size() == 1:
			battle.choose_turn({"type": "trick", "id": a.id, "target": a.targets[0]})
			_resume()
			return
		_turn["id"] = a.id
		_turn["foes"] = a.targets
		_turn["step"] = "target"
		_draw_turn()
		return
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


## What the waiting blow does if nothing is done about it.
func estimate_hit(a: Dictionary) -> float:
	var x := float(battle.estimate(a))
	if battle.flow != null:
		x *= battle.flow.dmg_mult(a.att, a.def, a.part, a)
	return maxf(1.0, roundf(x))


func _draw_react(a: Dictionary) -> void:
	_clear_decide()
	if a.kind == "mercy":
		_head_decide("和", "%s demands the %s." % [a.def.name, a.item] if a.terms else "%s offers to surrender." % a.att.name)
		var answers = _flow()
		var labels: Dictionary = battle.Mercy.options(battle, a)
		for response in labels:
			_opt_button(answers, labels[response], "", true, func(): battle.choose_reaction({"type":response}); _resume())
		return
	if a.kind == "claim":
		_head_decide("守", "%s tries to %s" % [a.att.name, a.claim.label])
		_say_decide("Footwork decides the contest. Both attempts cost ATB even if they fail.", 14, H.PAPER)
		var choices = _flow()
		for o in a.options:
			_opt_button(choices, o.label, "%d ATB" % o.cost, o.ok, func():
				battle.choose_reaction(o)
				_resume())
		return
	var def = a["def"]
	var mine: bool = def.control == "player"
	var est := float(battle.estimate(a))
	var verb = "strikes at"
	if a["kind"] == "beast":
		verb = str(a["move"].get("verb", "attacks"))
	elif a["kind"] == "tool":
		verb = "swings a %s at" % a.move.item
	elif a["kind"] == "sword":
		verb = "attempts to execute" if a.get("execution", false) else "slashes at"
	elif a["kind"] == "sever":
		verb = "swings to sever"
	elif a["kind"] == "disarm":
		verb = "strikes at the sword of"
	_head_decide("守", "%s %s %s%s!" % [a["att"].name, verb, "you" if mine else def.name, "" if a["disarm"] else ", at the " + str(a["part"]["name"])])
	var note = "It won't wound, but the sword could fly." if a["disarm"] else H.threat_word(est, def.hp)
	if mine and def.team != null and def.team.get("waiting", false):
		note += "  Defending will cancel your team attack."
	if a.get("tech") != null and battle.flow != null:
		note = "%s  %s.  %s" % [str(a.tech.get("hz", "")), a.tech.name, note]
		if def.flaws.has(a.tech.id) and a.tech.flaw != "":
			note += "  You have seen through this one: it always ends %s." % KF.row("flaws", a.tech.flaw).story
	if a.get("cue", false):
		note += "  虛 Something about this blow is wrong. It may be a feint."
	_read = "real"
	if battle.flow != null and battle.flow.plain and mine and not a["disarm"]:
		var likely := estimate_hit(a)
		note = "About %d damage if it lands; you have %d.  %s" % [int(likely), int(def.hp), note]
		if a.get("tech") != null:
			var c: Dictionary = Tech.Stats.card(a.tech)
			note += "  %s: %s." % [c.type, c.type_text]
		var seen: int = battle.flow.stale(a.att, def, a.get("tech"))
		if seen > 0:
			note += "  They are repeating themselves, so it is easier to slip."
	_say_decide(note, 14, H.PAPER)
	var row = _flow()
	if mine:
		for o in a["options"]:
			if o.type in ["kf", "build"]:
				continue
			var sub = ("%d qi" % int(o["cost"])) if o["cost"] > 0 else "keep your qi"
			match o["type"]:
				"dodge":
					sub += " · %d%% to avoid it all; if it fails, it hits harder" % int(o["chance"])
				"block":
					sub += " · take about %d, no crit" % int(maxf(1.0, roundf(estimate_hit(a) * battle.guard_mult(a, def, "block")))) + _still_gets(a, "block")
				"deflect":
					sub += " · take about %d, no crit" % int(maxf(1.0, roundf(estimate_hit(a) * battle.guard_mult(a, def, "deflect")))) + _still_gets(a, "deflect")
				"take":
					sub += " · take it full, strike back sooner"
			_opt_button(row, o["label"], sub + ("" if o["ok"] else " · not enough qi"), o["ok"], func(): battle.choose_reaction({"type": o["type"]}); _resume())
	var protector = battle.promised_guard(a)
	if mine and protector != null:
		_opt_button(row, "Let %s guard you" % protector.name, "%d qi from your protector" % int(battle.T.guardCost), true,
			func(): battle.choose_reaction({"type":"guard","guard":protector}); _resume())
	for g in a["guards"]:
		if g["f"].control == "player":
			_opt_button(row, "Guard %s" % def.name, "%d qi · step in and block for them" % int(g["cost"]), true,
				func(): battle.choose_reaction({"type": "guard", "guard": g["f"]}); _resume())
	if not mine:
		_opt_button(row, "Let them handle it", "", true, func(): battle.choose_reaction(battle.ai_reaction(a)); _resume())
	else:
		_opt_button(row, "Let the AI decide", "", true, _auto_answer)
		_draw_answers(a)


# ---------------------------------------------------------------- contextual kung fu (docs/kungfu.md)

func _aim_pct(f, tg, p: Dictionary) -> float:
	var kind := str(_turn.get("type", ""))
	var t = _turn.get("tech")
	return float(battle.odds(f, tg, p, kind, t, battle.flow.tags_of(f, kind, null, t) if battle.flow != null else []).rows[0].pct) * 100.0


## Roughly what the blow does if it lands on that part and isn't blocked.
func _est(f, tg, p: Dictionary) -> float:
	var kind := str(_turn.get("type", ""))
	var t = _turn.get("tech")
	if kind == "tech":
		kind = "sword" if t.blade else "kungfu"
	var move = R.tool_move(f) if kind == "tool" else null
	var x: float = battle.raw_damage(f, tg, p, kind, move, null)
	if battle.flow != null:
		x *= battle.flow.dmg_mult(f, tg, p, {"tech": t, "kind": kind, "feint": _turn.get("feint", false)})
	return maxf(1.0, roundf(x))


## The effect you take even though you stopped the blow.
func _still_gets(a: Dictionary, reaction: String) -> String:
	var t = a.get("tech")
	if battle.flow == null or not battle.flow.plain or t == null:
		return ""
	var e: String = Tech.Stats.effect_of(t)
	if e == "":
		return ""
	var word := str(Tech.Stats.CONDITIONS[e].name).to_lower()
	return (" · but you still get: %s" if Tech.Stats.gets_past(t, reaction) else " · stops: %s") % word


## An opening you know about, on the part you are looking at.
func _opening_note(f, tg, p: Dictionary) -> String:
	if battle.flow == null:
		return ""
	var o: Dictionary = battle.flow.opening_at(tg, p)
	if o.is_empty() or not (o.seen or f.flaws.has(o.get("tech", ""))):
		return ""
	return " · ★ %s: %s" % [battle.flow.GRADE_WORD[o.grade], o.text]


func _draw_flow_actions(f, all: Array) -> void:
	for group in [["tech", "招", "Skills"], ["trick", "機", "Of this moment"], ["move", "步", "Move"]]:
		var list: Array = all.filter(func(x): return x.type == group[0])
		if list.is_empty():
			continue
		_decide.add_child(H.heading(group[1], group[2] + ("  ·  " + f.school if group[0] == "tech" else ""), 14))
		var row = _flow()
		for a in list:
			var sub := "%d qi" % int(a.cost)
			var label: String = a.label
			var tier := {}
			if a.type == "tech":
				label = "%s  %s" % [a.hz, a.label]
				var fl := KF.row("flaws", a.tech.flaw)
				tier = Tech.tier_of(a.tech)
				sub = "%s %s  ·  %s" % [tier.hz, tier.name, sub]
				if not battle.flow.plain and not a.tech.get("secrets", []).is_empty():
					var secret: String = Tech.secrets_text(a.tech)
					label += "\n" + secret.left(1).to_upper() + secret.substr(1)
				if battle.flow.plain:
					sub = Tech.Stats.card(a.tech).short
					var foes: Array = battle.foes(f)
					if foes.any(func(g): return Tech.Stats.is_best(g, a.tech)):
						sub += " · GOOD NOW: +%d%% damage" % int(Tech.Stats.BEST * 100.0)
					if foes.any(func(g): return battle.flow.stale(f, g, a.tech) > 0):
						sub += " · REPEAT: weaker, easier to dodge"
				else:
					sub += " · %s · leaves you with %s" % [KF.row("strikes", a.tech.strike).aim, fl.short]
			elif a.type == "trick":
				label = "%s  %s" % [a.hz, a.label]
				if a.chance < 100.0:
					sub += " · " + H.odds_word(a.chance)
				if a.dirty:
					sub += " · not honourable"
			if a.get("dishonour", false):
				sub += " · breaks the duel's terms!"
			if not a.ok:
				sub += " · " + str(a.why)
			var btn = _opt_button(row, label, sub, a.ok, _pick_action.bind(a))
			btn.tooltip_text = str(a.get("hint", ""))
			if not tier.is_empty():
				btn.add_theme_color_override("font_color", Color.html(tier.colour))


func _draw_answers(a: Dictionary) -> void:
	var special: Array = a.options.filter(func(o): return o.type == "kf")
	if a.get("tech") != null and not a.area and a.att.kind != "beast" and not battle.flow.plain:
		_draw_read()
	if not special.is_empty():
		_decide.add_child(H.heading("應", "Answers to this blow", 14))
		var row = _flow()
		for o in special:
			var sub := "%d qi · %s" % [int(o.cost), H.chance_word(o.chance)]
			if o.take >= 0.8:
				sub += " · you take it too"
			elif o.take > 0.0:
				sub += " · some gets through"
			var btn = _opt_button(row, "%s  %s" % [o.hz, o.label], sub + ("" if o.ok else " · not enough qi"), o.ok,
				func(): battle.choose_reaction(o.merged({"read": _read})); _resume())
			var made: Array = [0, 1, 2].map(func(i): return KF.row(battle.flow.PARTS[i], o.pieces[i], "answers"))
			btn.tooltip_text = "A shortcut. Build it yourself from: " + battle.flow.words(" + ".join(made.map(func(r): return r.name)), a.def, a.att, a.fill)
	if a.options.any(func(o): return o.type == "build"):
		_decide.add_child(H.heading("變", "Build a response", 14))
		_draw_builder(a)


## Do you believe the blow you see? It goes for the answers above and for the one you build.
func _draw_read() -> void:
	var line = _flow()
	line.add_child(H.label("觀 Read", 13, H.GOLD))
	var btns := {}
	for r in [["real", "實  It is what it looks like", "Answer the blow you see."],
			["feint", "虛  It is a feint", "Wait for the blow behind this one. If you are right, they are caught wide open. If you are wrong, you are late."]]:
		var btn: Button = H.button(r[1])
		btn.toggle_mode = true
		btn.set_pressed_no_signal(_read == r[0])
		btn.tooltip_text = r[2]
		btn.pressed.connect(func():
			_read = r[0]
			for k in btns:
				btns[k].set_pressed_no_signal(k == _read))
		line.add_child(btn)
		btns[r[0]] = btn


## Feet, hands, what is around you and voice: pick one of each and see what they add up to.
func _draw_builder(a: Dictionary) -> void:
	var rows: Dictionary = battle.flow.builder(a.def, a)
	for part in rows:
		if not rows[part].any(func(r): return r.id == _build.get(part, "")):
			_build[part] = {"feet": "aside", "hands": "cover", "scene": "none", "voice": "silent"}[part]
	var picks := {}
	var result := H.label("", 14, H.PAPER)
	var go: Button
	var refresh := func():
		var x: Dictionary = battle.flow.built(a.def, a, _build)
		result.text = "%s  %s: %d qi · %s%s" % [x.hz, x.label, int(x.cost), H.chance_word(x.chance),
			"" if x.take <= 0.05 else (" · some gets through" if x.take < 0.5 else " · most gets through")]
		for part in picks:
			for id in picks[part]:
				picks[part][id].set_pressed_no_signal(_build[part] == id)
		for b in result.get_meta("go", []):
			b.disabled = not x.ok
	for part in rows:
		var line = _flow()
		line.add_child(H.label({"feet": "足 Feet", "hands": "手 Hands", "scene": "境 Around you", "voice": "聲 Voice"}[part], 13, H.GOLD))
		picks[part] = {}
		for r in rows[part]:
			var btn: Button = H.button(battle.flow.words(r.name, a.def, a.att, a.fill))
			btn.toggle_mode = true
			btn.pressed.connect(func(): _build[part] = r.id; refresh.call())
			line.add_child(btn)
			picks[part][r.id] = btn
	_decide.add_child(result)
	go = _opt_button(_flow(), "出  Do it", "", true, func():
		battle.choose_reaction(_build.merged({"type": "build", "read": _read}))
		_resume())
	result.set_meta("go", [go])
	refresh.call()


## What the ranks panel says about footing, nerve and openings you can see.
func _flow_tags(f, tags: Array) -> void:
	if battle.flow == null or f.out != "":
		return
	if f.high == "ride" and f.mount != null:
		tags.append("riding " + f.mount.name)
	elif f.high != "":
		tags.append("up high")
	if battle.flow.plain:
		for c in f.conditions:
			tags.append(str(Tech.Stats.CONDITIONS[c].name).to_lower())
	elif f.root < 40.0:
		tags.append("off balance")
	if f.heart < 40.0 and not battle.flow.plain:
		tags.append("shaken")
	for s in {"blind": "blinded", "wet": "soaked", "veil": "hard to see", "bait": "drawing it off"}:
		if f.status.has(s):
			tags.append({"blind": "blinded", "wet": "soaked", "veil": "hard to see", "bait": "drawing it off"}[s])
	var mine: Array = battle.fighters.filter(func(g): return g.control == "player")
	for o in f.openings:
		if o.seen or mine.is_empty() or mine.any(func(g): return g.flaws.has(o.get("tech", ""))):
			tags.append("★ %s (%s)" % [o.group, battle.flow.GRADE_WORD[o.grade]])


func _ground_at(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, p.y)


## The top of whatever someone has leapt onto, so their feet meet it.
func _perch_height(perch: Vector2) -> float:
	var t := Arena.tile_of(perch)
	var on: String = battle.flow.arena.at(t)
	if on == Arena.TREE or on == Arena.WALL:
		return 1.5
	var what: String = battle.flow.arena.object_at(t)
	if what == "":
		return 1.5      # nothing under them: a leap held in the air
	if PERCH_TOPS.has(what):
		return PERCH_TOPS[what]
	var mesh: Mesh = _diorama().diorama.prop_mesh(what, t)     # built 0.35 below its footing
	return clampf(mesh.get_aabb().end.y + 0.35, 0.1, 1.5)


func _walk(moves: Array) -> void:
	for m in moves:
		var e: Dictionary = _nodes.get(m.id, {})
		if not e.has("f3d") or not is_instance_valid(e.f3d):
			continue
		var n = e.f3d
		if m.high == "ride" and _nodes.get(m.mount, {}).has("f3d"):
			var beast = _nodes[m.mount].f3d
			# a little toward the camera, or they would be inside it
			var toward_us: Vector3 = Basis(Vector3.UP, deg_to_rad(_diorama().battle_yaw)) * Vector3(0, 0, 0.3)
			n.move_to(_ground_at(m.pos) + toward_us, 1.6, beast.head_height * 0.55)
		elif m.high != "":
			n.move_to(_ground_at(m.perch), 1.4, _perch_height(m.perch))
		else:
			var to := _ground_at(m.pos)
			var far: float = n.position.distance_to(to)
			var wading: bool = battle.flow.arena.at(Arena.tile_of(m.pos)) == Arena.WATER
			n.move_to(to, clampf((far - 1.5) * 0.25, 0.0, 1.1) if n.kind == "disciple" else 0.0, -0.5 if wading else 0.0)
		_reframe = true
	if not moves.is_empty():
		_look_at_foes()


func _look_at_foes() -> void:
	for f in battle.fighters:
		var e: Dictionary = _nodes.get(f.id, {})
		if not e.has("f3d") or not is_instance_valid(e.f3d) or not f.alive():
			continue
		var foe = battle.flow.closest(f, battle.foes(f))
		if foe != null and _nodes.get(foe.id, {}).has("f3d"):
			var from: Vector3 = e.f3d.goal()
			var at: Vector3 = _nodes[foe.id].f3d.goal()
			e.f3d.face_toward(e.f3d.position + (at - from))


func _settle_frame() -> void:
	if not _reframe or not _live or not _beat.is_empty() or not _clash.is_empty() or not _aim_cam.is_empty() or not _beat_keep.is_empty():
		return
	var up: Array = _live_nodes.filter(func(n): return is_instance_valid(n) and n.out != "fled")
	if up.any(func(n): return n.going()):
		return
	_reframe = false
	_apply_frame(_frame(up, WIDE_MIN_DIST, false))


## Poses, words and splashes for what the wuxia layer reports.
func _show_flow(e: Dictionary) -> void:
	if not _batch.is_empty():
		return
	var who: int = int(e.get("att", e.get("target", -1)))
	var node = _nodes.get(who, {}).get("f3d")
	match str(e.kind):
		"attack":
			var mv = e.get("move")
			if mv is Dictionary and mv.get("tech", false):
				_title_card(who, mv)
		"trick", "answer":
			if node != null and is_instance_valid(node):
				node.perform(str(e.get("anim", "")))
			if e.get("speak", false):
				var parts: PackedStringArray = str(e.text).split("\"")
				if parts.size() >= 3:
					_bark(who, parts[1])
			if e.kind == "answer" and e.get("feint", false):
				# The blow you saw stops short, and the real one follows it.
				var liar = _nodes.get(int(e.def), {}).get("f3d")
				if liar != null and is_instance_valid(liar):
					liar.perform("hit" if e.called and e.won else str(e.get("foe_anim", "")))
				_float(int(e.def), "虛 Seen through!" if e.called and e.won else "虛 A feint!", Color(0.82, 0.66, 1.0))
			if e.get("heave", false):
				_rattle(who)
			if e.kind == "answer" and not e.get("miss", false):
				_float(who, "Answered!" if e.won else "Too late!", Color(0.75, 0.9, 1.0) if e.won else Color(1.0, 0.7, 0.6))
			if e.kind == "trick":
				Sfx.play(self, "swing", -10.0)
				var id: String = e.get("trick", "")
				if THROWN.has(id):
					_throw(e)
				if id in ["shake_leaves", "up_tree"]:
					_burst(who, Color(0.45, 0.68, 0.32), 46)
				if id == "glint" and e.won:
					_flash_k = maxf(_flash_k, 0.4)
		"opening":
			if e.grade >= 2:
				_float(e.target, "★ " + ("WIDE OPEN" if e.grade == 3 else "A gap") + " · " + str(e.group), Color(1.0, 0.88, 0.45))
		"exploit":
			_float(e.target, "Opening taken!", Color(1.0, 0.7, 0.25))
			_flash_k = maxf(_flash_k, 0.15 * e.grade)
			_shake = maxf(_shake, 0.08 * e.grade)
		"tell":
			_float(e.target, "!", Color(1.0, 0.4, 0.3))
		"insight":
			if e.has("target"):
				_float(e.target, "悟", Color(0.8, 1.0, 0.7))
		"topple":
			var down = _nodes.get(e.target, {}).get("f3d")
			if down != null:
				down.perform("sit")
			_float(e.target, "Down!", Color(1.0, 0.6, 0.5))
			_shake = 0.2
			_burst(e.target, Color(0.75, 0.66, 0.5), 18)
		"splash":
			_burst(e.target, Color(0.6, 0.82, 1.0), 46)
			_float(e.target, "SPLASH", Color(0.65, 0.88, 1.0))
			Sfx.play(self, "hit", -4.0)
		"slam":
			_burst(e.target, Color(0.55, 0.78, 0.4) if e.get("leaves", false) else Color(0.75, 0.66, 0.5), 30)
			_shake = 0.25
			Sfx.play(self, "crit", -4.0)
		"smash":
			_fly_thing(e)
		"shaken":
			_float(e.target, "Shaken!", Color(0.82, 0.66, 1.0))


## Table tops as temple_props builds them; the teapot and cups on them are not footing.
const PERCH_TOPS := {"table": 0.63, "prop:tea_table": 0.49}


## Things thrown by hand: trick -> [size, colour, how many].
const THROWN := {
	"splash": [0.09, Color(0.62, 0.84, 1.0), 14], "bucket": [0.11, Color(0.62, 0.84, 1.0), 18],
	"sand": [0.06, Color(0.62, 0.50, 0.34), 16], "snowball": [0.2, Color(0.96, 0.98, 1.0), 1],
	"scabbard": [0.8, Color(0.24, 0.12, 0.10), 1], "poke_eye": [0.16, Color(0.55, 0.54, 0.52), 1],
}


## A small thing on its way from one fighter to another, in the scene with them.
func _throw(e: Dictionary) -> void:
	var from = _nodes.get(int(e.att), {}).get("f3d")
	var to = _nodes.get(int(e.def), {}).get("f3d")
	if not _live or from == null or to == null:
		return
	var row: Array = THROWN[e.trick]
	for i in int(row[2]):
		var box := BoxMesh.new()
		box.size = Vector3(row[0], 0.09, 0.09) if e.trick == "scabbard" else Vector3.ONE * float(row[0])
		var loose := Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.35, 0.35)) if int(row[2]) > 1 else Vector3.ZERO
		var past: Vector3 = Vector3.ZERO if e.won else (to.position - from.position).normalized() * 1.6
		_arc(box, row[1], from.position + Vector3(0, 0.8, 0), to.position + Vector3(0, 0.7 if e.won else 0.05, 0) + loose + past, 0.3 + 0.004 * i, 0.5, e.trick == "scabbard" or int(row[2]) == 1)


func _arc(mesh: Mesh, col, from: Vector3, to: Vector3, secs: float, hop: float, spin: bool, then := Callable()) -> void:
	var dv = _diorama()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m: StandardMaterial3D = dv.diorama.prop_material()
	if col != null:
		m.vertex_color_use_as_albedo = false
		m.albedo_color = col
	mi.material_override = m
	mi.position = from
	dv.vp.add_child(mi)
	var tw = mi.create_tween()
	tw.tween_method(func(k: float):
		mi.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * hop, 0)
		if spin:
			mi.rotation = Vector3(k * 7.0, k * 4.0, k * 5.0), 0.0, 1.0, secs)
	tw.tween_callback(func():
		mi.queue_free()
		if then.is_valid():
			then.call())


## The furniture itself: it leaves the place where it stood, crosses the yard, and breaks where it
## lands or stands there. In a real fight the temple changes with it.
func _fly_thing(e: Dictionary) -> void:
	if is_real():
		battle.flow.arena.settle()
	if not _live:
		return
	var d = _diorama().diorama
	d.stage_thing(e.at, "")
	var from := Vector3(e.at.x + 0.5, 0.35, e.at.y + 0.5)
	var to := Vector3(e.to.x + 0.5, 0.35, e.to.y + 0.5)
	var hit = _nodes.get(int(e.get("target", -1)), {}).get("f3d")
	var aim: Vector3 = hit.position + Vector3(0, 0.7, 0) if hit != null and is_instance_valid(hit) else to
	var col: Color = sim.structures.MATERIALS[e.mat]["color"]
	var land := func():
		if not is_instance_valid(d) or not _live:
			return
		if e.broke:
			d.stage_rubble(e.to, col)
			for i in 12:
				var shard := BoxMesh.new()
				shard.size = Vector3(_rng.randf_range(0.06, 0.3), 0.05, 0.08)
				_arc(shard, col.darkened(_rng.randf_range(0.0, 0.35)), aim, to + Vector3(_rng.randf_range(-0.9, 0.9), -0.3, _rng.randf_range(-0.9, 0.9)), _rng.randf_range(0.25, 0.5), 0.6, true)
			Sfx.play(self, "crit", -6.0)
		else:
			_arc(d.prop_mesh(e.what, e.at), null, aim, to, 0.25, 0.3, true, func():
				if is_instance_valid(d) and _live: d.stage_thing(e.to, e.what))
			Sfx.play(self, "hit", -4.0)
		_shake = maxf(_shake, 0.18)
	_arc(d.prop_mesh(e.what, e.at), null, from, aim, clampf(from.distance_to(aim) / 9.0, 0.16, 0.4), 0.7, true, land)


## A kick that fails to shift the thing still jolts it where it stands.
func _rattle(id: int) -> void:
	var f = _fighter(id)
	if f == null or not _live:
		return
	var t = battle.flow.arena.loose_near(f.pos, 1.8)
	if t == null:
		return
	var d = _diorama().diorama
	var what: String = battle.flow.arena.object_at(t)
	var home := Vector3(t.x + 0.5, 0.35, t.y + 0.5)
	var mi := MeshInstance3D.new()
	mi.mesh = d.prop_mesh(what, t)
	mi.material_override = d.prop_material()
	mi.position = home
	_diorama().vp.add_child(mi)
	d.stage_thing(t, "")
	var tw := mi.create_tween()
	tw.tween_method(func(k: float):
		var jolt := sin(k * PI * 5.0) * (1.0 - k)
		mi.position = home + Vector3(jolt * 0.16, absf(jolt) * 0.14, 0)
		mi.rotation.z = jolt * 0.2, 0.0, 1.0, 0.55)
	tw.tween_callback(func():
		mi.queue_free()
		if is_instance_valid(d) and _live:
			d.stage_thing(t, what))
	Sfx.play(self, "hit", -8.0)


## The technique's name, brushed across the screen as it is thrown.
func _title_card(id: int, mv: Dictionary) -> void:
	var f = _fighter(id)
	if f == null or f.last_tech == null and str(mv.get("name", "")) == "":
		return
	var hz := ""
	for t in f.techs:
		if t.name == mv.name:
			hz = t.hz
	for old in _plates.get_children():
		if old.has_meta("title"):
			old.queue_free()
	var col := Color.html(str(KF.row("qi", str(mv.get("qi", "none"))).get("colour", "#d8d0c0")))
	var box := VBoxContainer.new()
	box.set_meta("title", true)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tier := Tech.tier_of(f.last_tech) if f.last_tech != null and hz != "" else {}
	var quality := "%s  %s technique" % [tier.hz, tier.name] if int(tier.get("n", 0)) >= 3 else ""
	for line in [[quality, 18], [hz, 52 + 6 * maxi(0, int(tier.get("n", 1)) - 1)], [str(mv.name), 22]]:
		if line[0] == "":
			continue
		var l := H.label(line[0], line[1], col.lerp(Color.WHITE, 0.25))
		l.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.02))
		l.add_theme_constant_override("outline_size", 12)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if f.side == "ally" else HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(l)
	_plates.add_child(box)
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var w := box.get_combined_minimum_size().x
	var x := 40.0 if f.side == "ally" else vs.x - w - 40.0
	box.position = Vector2(x + (-60.0 if f.side == "ally" else 60.0), vs.y * 0.17)
	box.modulate.a = 0.0
	var tw = create_tween()
	tw.set_speed_scale(1.0)
	tw.tween_property(box, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(box, "position:x", x, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.0)
	tw.tween_property(box, "modulate:a", 0.0, 0.35)
	tw.tween_callback(box.queue_free)


## Water, dust or leaves.
func _burst(id: int, col: Color, n: int) -> void:
	var at := _chest_screen(id)
	if at.x < -500.0:
		return
	var p := CPUParticles2D.new()
	p.position = at + Vector2(0, 30)
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.gravity = Vector2(0, 520)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 330.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	p.color = col
	_plates.add_child(p)
	p.emitting = true
	# a method, not a lambda: the connection drops by itself if the screen closes first
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)


func _draw_done(res: Dictionary) -> void:
	_clear_decide()
	var fled: Array = battle.fighters.filter(func(f): return f.out == "fled").map(func(f): return f.name)
	var dead: Array = battle.fighters.filter(func(f): return f.out == "dead").map(func(f): return f.name)
	var head = "Nobody wins"
	var ch = "和"
	if res["winner"] == "ally":
		head = "The beast is driven off" if not fled.is_empty() else "Your side wins"
		ch = "勝"
	elif res["winner"] == "enemy":
		head = "Your side is beaten"
		ch = "敗"
	_head_decide(ch, head)
	var txt = "%d minutes of fighting." % int(res["minutes"])
	if not fled.is_empty():
		txt += " Fled: %s." % ", ".join(fled)
	if not dead.is_empty():
		txt += (" Fallen: %s." if is_real() else " Dead: %s.") % ", ".join(dead)
	_say_decide(txt, 14, H.PAPER)
	var row = _flow()
	if is_real():
		_apply_real()
		_opt_button(row, "Back to the temple", "", true, close)
		return
	_opt_button(row, "Fight again", "", true, start_fight)
	_opt_button(row, "Change teams", "", true, _show_setup)


# ================================================================ aiming with the mouse

## While you choose where to strike, the part under the mouse lights up; click it to strike there.
## Disciples' parts follow their skeleton (build_battle.py joints); a beast's are laid out over its
## body by kind (head and eyes at the front, legs below, tail behind).
func _aiming() -> bool:
	return _live and not _turn.is_empty() and need.get("need", "") == "turn" and _turn.get("step", "") in ["target", "part"] \
		and _turn.get("type", "") not in ["disarm", "trick"]


func _aim_candidates() -> Array:
	if _turn.get("step", "") == "part":
		return [_turn["target"]]
	return _turn.get("foes", [])


func _aim_parts(tg) -> Array:
	if _turn.get("type", "") == "sever":
		return battle.severable(tg)
	return tg.parts.filter(func(p): return not p["severed"])


func _aim_zones(tg) -> Array:
	var e: Dictionary = _nodes.get(tg.id, {})
	if not e.has("f3d") or not is_instance_valid(e["f3d"]):
		return []
	var dv = _diorama()
	if dv == null or dv.rig == null or dv.rig.camera == null:
		return []
	var g: Dictionary = e["f3d"].aim_geometry(dv.rig.camera)
	if g.is_empty():
		return []
	var out: Array = []
	var px: float = g["px"]
	var js: Dictionary = g.get("joints", {})
	var by_kind := {}
	var parts := _aim_parts(tg)
	for p in tg.parts:
		by_kind[p["kind"]] = by_kind.get(p["kind"], 0) + 1
	for p in parts:
		var k: String = p["kind"]
		var i: int = 0
		for original in tg.parts:
			if original.key == p.key:
				break
			if original.kind == k:
				i += 1
		var z := {"part": p, "f": tg, "segs": []}
		if tg.kind == "beast":
			var anatomical: Dictionary = e["f3d"].anatomical_region(dv.rig.camera, str(p.key))
			if anatomical.get("supported",false):
				var box: Rect2 = anatomical.rect
				if box.has_area():
					z["hit_rect"] = box
					z["segs"] = [[box.get_center(), box.get_center(), maxf(4.0,minf(box.size.x,box.size.y)*0.5)]]
					out.append(z)
				continue # hidden side remains available via the target list, not a fake mouse region
		if not js.is_empty() and tg.kind == "disciple":
			var side := "L" if str(p["key"]).ends_with("_l") else "R"
			match k:
				"head":
					z["segs"] = [[js["head"], js["head"], 4.6 * px]]
				"neck":
					z["segs"] = [[js["neck"], js["neck"].lerp(js["head"], 0.4), 1.9 * px]]
				"body":
					z["segs"] = [[js["chest"], js["pelvis"], 5.2 * px]]
				"arm":
					z["segs"] = [[js["shoulder" + side], js["elbow" + side], 2.3 * px], [js["elbow" + side], js["hand" + side], 2.3 * px]]
				"leg":
					z["segs"] = [[js["hip" + side], js["knee" + side], 2.7 * px], [js["knee" + side], js["ankle" + side], 2.7 * px]]
		elif tg.kind == "beast" and e["f3d"].kind == "flat" and tg.src != null and is_instance_valid(tg.src) \
				and tg.src.get("_art") == null and tg.src.has_method("_body_anchors"):
			z["segs"] = _drawn_beast_zone(e["f3d"], tg.src, k, i, dv.rig.camera)
		else:
			var r: Rect2 = g["rect"]
			var n: int = by_kind[k]
			var lay: Dictionary = BEAST_LAYOUTS.get(str(tg.src.base_id) if tg.src != null and is_instance_valid(tg.src) else "", BEAST_LAYOUTS[""])
			var spot: Vector3 = lay.get(k, lay["body"])     # u (from the front), v, radius (share of the box height)
			match k:
				"eye", "horn", "tusk":
					spot += Vector3(0.05 * i, -0.03 * i, 0.0)
				"arm":
					spot += Vector3(0.05 * i, 0.12 * i, 0.0)
				"leg":
					spot.x = lay["leg"].x + (0.92 - 2.0 * lay["leg"].x + 0.0) * (float(i) / maxf(1.0, n - 1.0)) if n > 1 else spot.x
				"head", "wing", "tail", "fin":
					spot += Vector3(0.06 * i, -0.08 * i, 0.0)
			var x: float = r.position.x + spot.x * r.size.x if float(g["front"]) < 0.0 else r.end.x - spot.x * r.size.x
			var c := Vector2(x, r.position.y + spot.y * r.size.y)
			z["segs"] = [[c, c, spot.z * r.size.y]]
		if not z["segs"].is_empty():
			out.append(z)
	return out


## Where each kind of part sits on a beast's battle art, by species: u (0 = the front, toward its
## foe), v (0 = the top of its art), radius (share of the art's height).
const BEAST_LAYOUTS := {
	"": {"head": Vector3(0.14, 0.35, 0.13), "eye": Vector3(0.1, 0.3, 0.05), "neck": Vector3(0.28, 0.42, 0.08),
		"body": Vector3(0.55, 0.55, 0.2), "arm": Vector3(0.22, 0.5, 0.08), "leg": Vector3(0.22, 0.88, 0.07),
		"tail": Vector3(0.9, 0.6, 0.09), "wing": Vector3(0.5, 0.2, 0.12), "horn": Vector3(0.12, 0.18, 0.05),
		"mouth": Vector3(0.08, 0.42, 0.05), "tusk": Vector3(0.08, 0.46, 0.04), "spines": Vector3(0.55, 0.25, 0.08),
		"mane": Vector3(0.24, 0.3, 0.09), "fin": Vector3(0.5, 0.3, 0.08), "whiskers": Vector3(0.06, 0.4, 0.04),
		"face": Vector3(0.12, 0.36, 0.08)},
	"tortoise": {"head": Vector3(0.07, 0.8, 0.07), "eye": Vector3(0.05, 0.77, 0.03), "neck": Vector3(0.15, 0.83, 0.05),
		"body": Vector3(0.5, 0.62, 0.2), "leg": Vector3(0.2, 0.95, 0.05), "tail": Vector3(0.95, 0.9, 0.04),
		"arm": Vector3(0.2, 0.93, 0.05), "spines": Vector3(0.5, 0.42, 0.08), "horn": Vector3(0.05, 0.72, 0.03),
		"mouth": Vector3(0.03, 0.84, 0.03)},
	"mantis": {"head": Vector3(0.22, 0.12, 0.07), "eye": Vector3(0.18, 0.1, 0.03), "neck": Vector3(0.28, 0.24, 0.05),
		"body": Vector3(0.6, 0.55, 0.15), "arm": Vector3(0.12, 0.36, 0.07), "leg": Vector3(0.3, 0.88, 0.05),
		"tail": Vector3(0.9, 0.6, 0.07), "wing": Vector3(0.62, 0.38, 0.12)},
	"serpent": {"head": Vector3(0.12, 0.3, 0.1), "eye": Vector3(0.08, 0.26, 0.04), "neck": Vector3(0.24, 0.45, 0.07),
		"body": Vector3(0.5, 0.7, 0.16), "tail": Vector3(0.88, 0.78, 0.07)},
}


## A procedurally drawn beast's part from its own body anchors (beast.gd), exactly where it's drawn.
func _drawn_beast_zone(n, b, k: String, i: int, cam: Camera3D) -> Array:
	var a: Dictionary = b._body_anchors(0.0)
	var sf: float = float(b.scale_f)
	var face: float = float(b.face)
	var pv: Vector2 = b.position if b.get_parent() is SubViewport else n.flat_pivot()
	var ns: Vector2 = b.scale
	var to := func(v: Vector2) -> Vector2: return n.cell_point(cam, pv + Vector2(v.x * face, v.y) * sf * ns)
	var one_px: float = to.call(Vector2(10, 0)).distance_to(to.call(Vector2.ZERO)) / 10.0
	var head: Vector2 = a["head"]
	var hr: float = a["head_r"]
	var pick := func(list: Array, j: int) -> Vector2: return list[j % list.size()] if not list.is_empty() else Vector2.ZERO
	match k:
		"head", "face", "mouth", "whiskers":
			return [[to.call(head + Vector2(0, -i * 8.0)), to.call(head + Vector2(0, -i * 8.0)), hr * one_px]]
		"eye":
			var ep: Vector2 = head + Vector2(hr * 0.45 + i * 3.0, -hr * 0.3)
			return [[to.call(ep), to.call(ep), 4.0 * one_px]]
		"horn", "tusk":
			var hp: Vector2 = head + Vector2(hr * 0.2 + i * 4.0, -hr * 0.9)
			return [[to.call(hp), to.call(hp), 5.0 * one_px]]
		"neck":
			return [[to.call(a["center"].lerp(head, 0.55)), to.call(a["center"].lerp(head, 0.8)), hr * 0.5 * one_px]]
		"arm":
			var ap: Vector2 = pick.call(a["arms"], i)
			return [[to.call(ap), to.call(ap + Vector2(8, 8)), 6.0 * one_px]]
		"leg":
			var lp: Vector2 = pick.call(a["legs"], i)
			return [[to.call(lp), to.call(lp + Vector2(0, 10)), 5.0 * one_px]]
		"tail":
			return [[to.call(a["tail"]), to.call(a["tail"] + Vector2(-10, 0)), 6.0 * one_px]]
		"wing", "spines", "mane", "fin":
			return [[to.call(a["back"]), to.call(a["back"] + Vector2(0, -10)), 10.0 * one_px]]
	return [[to.call(a["center"] + Vector2(-6, 0)), to.call(a["center"] + Vector2(6, 0)), 16.0 * one_px]]


func _zone_dist(z: Dictionary, m: Vector2) -> float:
	if z.has("hit_rect"):
		return -1.0 if (z.hit_rect as Rect2).grow(2.0).has_point(m) else INF
	var best := INF
	for s in z["segs"]:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var q := Geometry2D.get_closest_point_to_segment(m, a, b)
		best = minf(best, m.distance_to(q) - float(s[2]))
	return best


func _zone_size(z: Dictionary) -> float:
	if z.has("hit_rect"):
		return (z.hit_rect as Rect2).get_area()
	var t := 0.0
	for s in z["segs"]:
		t += float(s[2]) * (float(s[2]) + (s[0] as Vector2).distance_to(s[1]))
	return t


func _update_aim() -> void:
	var was = _aim_hover
	_aim_zones_now = []
	_aim_hover = {}
	if _aiming():
		for tg in _aim_candidates():
			_aim_zones_now.append_array(_aim_zones(tg))
		var m: Vector2 = aim_mouse if aim_mouse is Vector2 else get_viewport().get_mouse_position()
		var best := INF
		for z in _aim_zones_now:
			if _zone_dist(z, m) <= 0.0:
				var sz := _zone_size(z)       # the smallest part under the mouse wins (an eye over the head)
				if sz < best:
					best = sz
					_aim_hover = z
	if _aim_tip != null:
		_aim_tip.visible = not _aim_hover.is_empty()
		if _aim_tip.visible:
			var p: Dictionary = _aim_hover["part"]
			var tg = _aim_hover["f"]
			_aim_tip.text = "%s%s  ·  %s  ·  %s" % ["" if _turn.get("step", "") == "part" else tg.name + "'s ", p["name"],
				H.aim_word(_aim_pct(_turn["f"], tg, p)), _part_state(p) + _opening_note(_turn["f"], tg, p)]
			_aim_tip.position = (aim_mouse if aim_mouse is Vector2 else get_viewport().get_mouse_position()) + Vector2(18, 14)
			_aim_tip.size = Vector2.ZERO
	if was.get("part") != _aim_hover.get("part") and not _aim_hover.is_empty():
		Sfx.play(self, "dodge", -18.0, 0.1)
	_aim_layer.queue_redraw()


func _draw_aim() -> void:
	var t := Time.get_ticks_msec() * 0.006
	for z in _aim_zones_now:
		var hot: bool = not _aim_hover.is_empty() and z["part"] == _aim_hover["part"] and z["f"] == _aim_hover["f"]
		var col := Color(1.0, 0.82, 0.35, 0.42 + 0.12 * sin(t))
		for s in z["segs"]:
			var a: Vector2 = s[0]
			var b: Vector2 = s[1]
			var r: float = s[2]
			if not hot:
				_aim_layer.draw_arc(a, r, 0, TAU, 20, Color(1.0, 0.85, 0.5, 0.22), 1.0)
				continue
			if a.distance_to(b) > 0.5:
				_aim_layer.draw_line(a, b, col, r * 2.0)
			_aim_layer.draw_circle(a, r, col)
			_aim_layer.draw_circle(b, r, col)
			if hot:
				_aim_layer.draw_arc(a, r + 2.0, 0, TAU, 24, Color(1, 0.95, 0.7, 0.9), 2.0)
				_aim_layer.draw_arc(b, r + 2.0, 0, TAU, 24, Color(1, 0.95, 0.7, 0.9), 2.0)


func _on_shade_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	_update_aim()
	if _aim_hover.is_empty():
		return
	_aim_pick(_aim_hover["f"], _aim_hover["part"])


func _aim_pick(tg, part: Dictionary) -> void:
	Sfx.play(self, "swing", -10.0)
	battle.choose_turn({"type": _turn["type"], "target": tg, "part": part, "partner": _turn.get("partner"), "tech": _turn.get("tech"), "feint": _turn.get("feint", false)})
	_resume()


## While you aim, the camera closes in on the one you're aiming at.
func _aim_camera(tg) -> void:
	if not _live:
		return
	var e: Dictionary = _nodes.get(tg.id, {})
	var dv = _diorama()
	if not e.has("f3d") or dv == null:
		return
	if _aim_cam.is_empty():
		_aim_cam = {"focus": dv.battle_focus, "dist": dv.battle_distance}
	var n = e["f3d"]
	if n.kind != "disciple":
		return      # a beast already fills the frame
	dv.battle_distance = CLASH_DISTANCE + (7.0 if n.kind != "disciple" else 0.0)


func _end_aim_camera() -> void:
	if _aim_cam.is_empty():
		return
	var dv = _diorama()
	if dv != null:
		dv.battle_focus = _aim_cam["focus"]
		dv.battle_distance = _aim_cam["dist"]
	_aim_cam = {}


# ================================================================ framing

const CLOSE_MIN_DIST := 7.5     # the closest a close-up gets (a one-on-one between disciples)
const WIDE_MIN_DIST := 9.0      # the closest the whole-fight view gets


## Frames the given fighters' nodes as tight as they fit inside the safe part of the screen
## (under the top bar and the name plates, above the panels), never closer than min_dist.
## Returns {focus, dist}, or {} when the camera isn't there to frame with.
func _frame(nodes: Array, min_dist: float, cine: bool) -> Dictionary:
	var dv = _diorama()
	if dv == null or dv.rig == null or dv.rig.camera == null or nodes.is_empty():
		return {}
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var cam: Camera3D = dv.rig.camera
	var b := Basis(Vector3.UP, deg_to_rad(dv.battle_yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-dv.battle_pitch))
	var right := b.x
	var up := b.y
	# every corner of every fighter's art, as it will stand to this camera (the art faces it)
	var pts: Array = []
	var centre := Vector3.ZERO
	for n in nodes:
		if not is_instance_valid(n):
			continue
		var g: Dictionary = n.art_box()
		if g.is_empty():
			continue
		var bx: Rect2 = g["box"]
		var pv: Vector2 = g["pivot"]
		var px: float = g["px"]
		for c in [bx.position, Vector2(bx.end.x, bx.position.y), Vector2(bx.position.x, bx.end.y), bx.end]:
			pts.append(n.global_position + right * (c.x - pv.x) * px + up * (pv.y - c.y) * px)
		centre += n.global_position
	if pts.is_empty():
		return {}
	centre /= float(nodes.size())
	# the safe box, in normalised device coordinates
	var top := maxf((vs.y * LETTERBOX if cine else 0.0) + 30.0, 58.0)   # head markers; the top buttons
	var bottom := vs.y - 290.0                                # the qi bar and the panels
	var xm := 24.0
	var nx0 := (xm / vs.x) * 2.0 - 1.0
	var nx1 := ((vs.x - xm) / vs.x) * 2.0 - 1.0
	var ny0 := 1.0 - (bottom / vs.y) * 2.0       # NDC y is up
	var ny1 := 1.0 - (top / vs.y) * 2.0
	var t := tan(deg_to_rad(cam.fov) * 0.5)
	var aspect := vs.x / vs.y
	var u: Array = []
	for p in pts:
		u.append(b.transposed() * (p - centre))
	var fit := func(d: float):
		var sx0 := -INF
		var sx1 := INF
		var sy0 := -INF
		var sy1 := INF
		for v in u:
			var depth: float = d - v.z
			if depth <= 0.5:
				return null
			var wx: float = depth * t * aspect
			var wy: float = depth * t
			sx0 = maxf(sx0, v.x - nx1 * wx)
			sx1 = minf(sx1, v.x - nx0 * wx)
			sy0 = maxf(sy0, v.y - ny1 * wy)
			sy1 = minf(sy1, v.y - ny0 * wy)
		if sx0 > sx1 or sy0 > sy1:
			return null
		return Vector2((sx0 + sx1) * 0.5, (sy0 + sy1) * 0.5)
	var lo := min_dist
	var hi := 60.0
	var at = fit.call(lo)
	if at == null:
		if fit.call(hi) == null:
			return {"focus": centre, "dist": hi}
		for k in 24:
			var mid := (lo + hi) * 0.5
			if fit.call(mid) == null:
				lo = mid
			else:
				hi = mid
		lo = hi
		at = fit.call(lo)
	var s2: Vector2 = at
	return {"focus": centre + right * s2.x + up * s2.y, "dist": lo}


func _apply_frame(fr: Dictionary) -> bool:
	if fr.is_empty():
		return false
	var dv = _diorama()
	dv.battle_focus = fr["focus"]
	dv.battle_distance = fr["dist"]
	return true


# ================================================================ film beats, letterbox, barks

## Each attack gets its moment (live view, Slow or Normal speed): the camera closes in on the two,
## the attacker holds the wind-up, swings, time slows as it lands, then the fight runs on.
func _start_beat(e: Dictionary) -> bool:
	if not _live or speed_i > 1 or not _batch.is_empty():
		return false
	if not need.is_empty():
		return false        # an incoming blow you answer: the clash close-up covers it
	var ae: Dictionary = _nodes.get(e["att"], {})
	var de: Dictionary = _nodes.get(e.get("def", -1), {})
	if not ae.has("f3d") or not de.has("f3d"):
		return false
	var dv = _diorama()
	if dv == null:
		return false
	var an = ae["f3d"]
	var dn = de["f3d"]
	an.hold_windup(e.get("move") if e.get("move") is Dictionary else {}, _rng)
	var keep: Dictionary = _beat_keep if not _beat_keep.is_empty() else {"focus": dv.battle_focus, "dist": dv.battle_distance}
	_beat_keep = {}
	_beat = {"att": an, "def": dn, "t0": Time.get_ticks_msec(), "phase": "windup",
		"focus": keep["focus"], "dist": keep["dist"], "slow": 2.0 if speed_i == 0 else 1.0}
	if not _apply_frame(_frame([an, dn], CLOSE_MIN_DIST, true)):
		var big: bool = an.kind != "disciple" or dn.kind != "disciple"
		dv.battle_focus = (an.position + dn.position) * 0.5 + Vector3(0, 0.5, 0)
		dv.battle_distance = CLASH_DISTANCE + (2.5 if big else 0.0) + an.position.distance_to(dn.position) * 0.6
	Sfx.play(self, "whoosh_in", -3.0, 0.03)
	return true


func _run_beat(delta: float) -> void:
	if _beat.is_empty():
		Engine.time_scale = 1.0
		return
	_beat["t"] = float(_beat.get("t", 0.0)) + delta / maxf(0.05, Engine.time_scale)   # real seconds
	var t: float = float(_beat["t"]) / float(_beat["slow"])
	match _beat["phase"]:
		"windup":
			if t >= BEAT_WINDUP:
				if is_instance_valid(_beat["att"]):
					_beat["att"].release_windup()
				_beat["phase"] = "swing"
		"swing":
			if t >= BEAT_WINDUP + BEAT_IMPACT:
				Engine.time_scale = SLOWMO
				_beat["phase"] = "settle"     # lets the events (the hit itself) through
		"settle":
			if t >= BEAT_WINDUP + BEAT_IMPACT + 0.3:
				Engine.time_scale = 1.0
			if t >= BEAT_WINDUP + BEAT_IMPACT + BEAT_SETTLE:
				_end_beat(false)
	if _shake > 0.0 and _beat.has("focus"):
		var dv = _diorama()
		if dv != null and dv.battle_focus != null:
			dv.battle_focus += Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * _shake * 0.35


## next: another attack follows at once, so the camera stays in close.
func _end_beat(next: bool) -> void:
	if _beat.is_empty():
		return
	Engine.time_scale = 1.0
	if is_instance_valid(_beat["att"]):
		_beat["att"].release_windup()
	var dv = _diorama()
	if not next and dv != null:
		dv.battle_focus = _beat["focus"]
		dv.battle_distance = _beat["dist"]
	var keep := {"focus": _beat["focus"], "dist": _beat["dist"]}
	_beat = {}
	if next:
		_beat_keep = keep


var _beat_keep := {}


func _letterbox_h() -> float:
	return get_viewport().get_visible_rect().size.y * LETTERBOX * ease(_bars_k, -2.0)


func _update_bars(delta: float) -> void:
	var want := 1.0 if (not _beat.is_empty() or not _clash.is_empty() or not _aim_cam.is_empty()) else 0.0
	var rd := delta / maxf(0.05, Engine.time_scale)       # real time, so slow-mo doesn't drag them
	_bars_k = move_toward(_bars_k, want, rd * 3.5)
	_shake = maxf(0.0, _shake - rd)
	_flash_k = maxf(0.0, _flash_k - rd * 3.0)
	_flash_rect.modulate.a = _flash_k * 0.6
	var h: float = _letterbox_h()
	for b in _bars:
		if b.get_meta("top"):
			b.offset_top = 0.0
			b.offset_bottom = h
		else:
			b.offset_top = -h
			b.offset_bottom = 0.0
		b.visible = h > 0.5


# ---------------------------------------------------------------- barks

const BARKS := {
	"sword": ["Taste my blade!", "Your guard is full of holes!", "Hah!", "This ends now!",
		"Don't blink.", "Behold, the temple's sword!"],
	"kungfu": ["Hyaa!", "Too slow!", "Watch out!"],
	"beast": ["*ROARS*", "*a hiss like a kettle*", "*shrieks*", "*bellows*", "*snarls*"],
	"team": ["Together, now!", "With me!", "As one!", "Now!"],
	"sever": ["One more cut!", "Here it comes!"],
	"hurt": ["Argh!", "Ngh...!", "Cursed...!", "You'll pay for that!", "Just a scratch!"],
	"crit": ["Aaargh!", "Impossible...!", "My bones...!"],
	"dodge": ["Too slow!", "Hmph. Predictable.", "Missed me!", "Is that all?"],
	"block": ["Is that all?", "Weak!", "You'll have to do better."],
	"sever_hit": ["Nooo...!", "Aaaaagh!"],
	"flee": ["Retreat!", "This isn't over!"],
	"beast_hurt": ["*howls*", "*screeches in pain*", "*roars in fury*"],
}


func _fighter(id) -> Object:
	for f in battle.fighters:
		if f.id == id:
			return f
	return null


func _bark_for(e: Dictionary) -> void:
	if not _batch.is_empty():
		return
	var k: String = e["kind"]
	var who = null
	var pool := ""
	var always := false
	match k:
		"attack":
			who = _fighter(e.get("att", -1))
			if who != null:
				var mv = e.get("move")
				if who.kind == "beast":
					pool = "beast"
				elif mv is Dictionary and str(mv.get("kind", "")) == "kungfu":
					pool = "kungfu"
				else:
					pool = "sword" if R.has_sword(who) else "kungfu"
				if e.get("attack_kind","") == "sever":
					pool = "sever"
					always = true
		"team":
			who = _fighter(e.get("att", -1))
			pool = "team"
			always = true
		"crit", "cripple":
			who = _fighter(e.get("target", -1))
			pool = "crit"
			always = true
		"sever":
			who = _fighter(e.get("target", -1))
			pool = "sever_hit"
			always = true
		"dodge":
			if e.get("miss", false):
				who = _fighter(e.get("target", -1))
				pool = "dodge"
		"block":
			who = _fighter(e.get("target", -1))
			pool = "block"
		_:
			if e.has("dmg"):
				who = _fighter(e.get("target", -1))
				pool = "hurt"
	if who == null or pool == "" or not who.alive() and pool != "sever_hit":
		return
	if who.kind == "beast" and pool in ["hurt", "crit", "sever_hit", "block", "dodge"]:
		pool = "beast_hurt" if pool in ["hurt", "crit", "sever_hit"] else ""
		if pool == "":
			return
	var now := Time.get_ticks_msec()
	if not always and (_rng.randf() > 0.55 or now - int(_last_bark.get(who.id, -99999)) < 2500):
		return
	_last_bark[who.id] = now
	if pool == "sever_hit" and e.has("part_name"):
		_bark(who.id,"My %s!" % e.part_name)
		return
	var lines: Array = BARKS[pool]
	_bark(who.id, lines[_rng.randi() % lines.size()])


func _head_screen(id) -> Vector2:
	var e: Dictionary = _nodes.get(id, {})
	if e.is_empty():
		return Vector2(-1000, -1000)
	if e.has("f3d") and is_instance_valid(e["f3d"]):
		var dv = _diorama()
		if dv != null and dv.rig != null and dv.rig.camera != null:
			var n = e["f3d"]
			return dv.rig.camera.unproject_position(n.global_position + Vector3(0, n.head_height + 0.3, 0))
	return _marker_at(e) + Vector2(0, -16)


func _bark(id, text: String) -> void:
	if not _nodes.has(id):
		return
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(H.PAPER, 0.95)
	sb.border_color = Color(0.35, 0.1, 0.06)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var l := H.label(text, 16, Color(0.18, 0.06, 0.04))
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_meta("id", id)
	p.set_meta("bark", true)
	_plates.add_child(p)
	p.modulate.a = 0.0
	_place_bark(p)
	var tw = create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.12)
	tw.tween_interval(1.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.3)
	tw.tween_callback(p.queue_free)


func _place_bark(p: Control) -> void:
	var id = p.get_meta("id")
	var at := _head_screen(id)
	var lift := 14.0
	p.position = at + Vector2(-p.size.x * 0.5, -p.size.y - lift)
	var vs: Vector2 = get_viewport().get_visible_rect().size
	p.position.x = clampf(p.position.x, 8.0, vs.x - p.size.x - 8.0)
	p.position.y = clampf(p.position.y, maxf(56.0, _letterbox_h() + 4.0), vs.y - p.size.y - 220.0)


func _place_barks() -> void:
	for c in _plates.get_children():
		if c.has_meta("bark") and is_instance_valid(c):
			_place_bark(c)
			for o in _plates.get_children():        # two people talking at once: one under the other
				if o == c:
					break
				if o.has_meta("bark") and Rect2(o.position, o.size).intersects(Rect2(c.position, c.size)):
					c.position.y = o.position.y + o.size.y + 4.0


# ---------------------------------------------------------------- sound, effects, words

func _start_music() -> void:
	_stop_music()
	if not _batch.is_empty():
		return
	_music = Sfx.music(self, _rng.randi())
	if _music != null:
		_music.volume_db = -40.0
		_music.play()
		create_tween().tween_property(_music, "volume_db", Sfx.MUSIC_DB, 1.5)


func _stop_music() -> void:
	if _music != null and is_instance_valid(_music):
		var m := _music
		var tw: Tween = create_tween()
		tw.tween_property(m, "volume_db", -40.0, 0.6)
		tw.tween_callback(m.queue_free)
	_music = null


func _sound_for(e: Dictionary) -> void:
	if not _batch.is_empty() or speed_i > 2:
		return
	match e["kind"]:
		"hit":
			Sfx.play(self, "hit")
		"crit":
			if e.has("dmg"):
				Sfx.play(self, "crit")
		"sever":
			Sfx.play(self, "sever")
		"block":
			Sfx.play(self, "clang")
		"dodge":
			if e.get("miss", false):
				Sfx.play(self, "dodge")
		"miss":
			Sfx.play(self, "clang" if e["text"].find("blade") >= 0 or e["text"].find("grip") >= 0 else "dodge", -4.0)
		"disarm":
			Sfx.play(self, "clang")
		"team":
			if e.has("att"):
				Sfx.play(self, "gong", -10.0, 0.0)


var _num_re := RegEx.create_from_string("\\s*\\([^)]*\\d[^)]*\\)")


## Keep the narrative description and the actual damage side by side.
func _story_text(e: Dictionary) -> String:
	if e.has("dmg") and e["kind"] in ["hit", "crit"]:
		var f = _fighter(e["target"])
		var frac: float = float(e["dmg"]) / maxf(1.0, f.max_hp if f != null else 100.0)
		var how := "a crushing blow" if frac >= 0.3 else ("a heavy blow" if frac >= 0.18 else ("a clean hit" if frac >= 0.07 else "a graze"))
		var who: String = e["text"].split(" takes ")[0]
		return "%s takes %s (%d damage).%s" % [who, how, int(e["dmg"]), "  CRITICAL!" if e["kind"] == "crit" else ""]
	return _num_re.sub(e["text"], "", true)


## A pixelfx burst where the blow lands: a slash for blades, a bruise for fists, a claw for beasts,
## a crit flash on top of a crushing blow.
func _hit_fx(e: Dictionary) -> void:
	if not _batch.is_empty():
		return
	var at := _hit_location_screen(e)
	if at.x < -500.0:
		return
	var att = _fighter(e.get("att", -1))
	var mv = _last_move.get(e.get("att", -1))
	var fx := "bruise"
	if att != null:
		if att.kind == "beast":
			fx = "cut"
		elif not (mv is Dictionary and str(mv.get("kind", "")) == "kungfu") and R.has_sword(att):
			fx = "slash"
	var names: Array = [fx]
	if e["kind"] == "crit":
		names.append("crit")
	if mv is Dictionary and str(mv.get("qi", "none")) != "none":
		names.append(str(KF.row("qi", mv.qi).get("fx", "internal")))      # the qi in it shows
	var flip: bool = att != null and att.side == "enemy"
	for n in names:
		var s = HitFX.spawn(_plates, n, at, flip, 1.0)
		if s != null:
			s.scale = Vector2(2.2, 2.2)
			s.modulate = Color(1.6, 1.5, 1.4) if n != "crit" else Color(1.8, 1.2, 1.0)
	_flash_k = 0.55 if e["kind"] == "crit" else 0.22
	_flash_rect.color = Color(1.0, 0.85, 0.75) if e["kind"] == "crit" else Color(1, 1, 1)


## The damage event records the part the attack actually landed on, which may
## differ from the intended target after the aim roll.
func _hit_location_screen(e: Dictionary) -> Vector2:
	var target: Dictionary = _nodes.get(e.get("target",-1),{})
	var dv = _diorama()
	if target.has("f3d") and dv != null and dv.rig != null and dv.rig.camera != null:
		var n = target.f3d
		var key: String = str(e.get("part_key",""))
		var region: Dictionary = n.anatomical_region(dv.rig.camera,key)
		if region.get("supported",false) and region.rect.has_area():
			return region.rect.get_center()
		var g: Dictionary = n.aim_geometry(dv.rig.camera)
		var js: Dictionary = g.get("joints",{})
		if not js.is_empty():
			var side: String = "L" if key.ends_with("_l") else "R"
			match str(e.get("part_kind","")):
				"head": return js.get("head",_chest_screen(e.target))
				"neck": return js.get("neck",_chest_screen(e.target))
				"arm": return js.get("elbow"+side,_chest_screen(e.target))
				"leg": return js.get("knee"+side,_chest_screen(e.target))
	return _chest_screen(e.target)


func _chest_screen(id) -> Vector2:
	var e: Dictionary = _nodes.get(id, {})
	if e.is_empty():
		return Vector2(-1000, -1000)
	if e.has("f3d") and is_instance_valid(e["f3d"]):
		var dv = _diorama()
		if dv != null and dv.rig != null and dv.rig.camera != null:
			var n = e["f3d"]
			return dv.rig.camera.unproject_position(n.global_position + Vector3(0, n.head_height * (0.55 if n.kind == "disciple" else 0.35), 0))
	return _marker_at(e) + Vector2(0, float(e.get("head", 40.0)) * float(e.get("k", 1.0)) * 0.45)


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
			var b = Battle.new({"fighters": fs, "mode": setup["mode"], "terms": setup["terms"], "fire": setup["fire"], "tuning": T, "seed": _rng.randi(), "kungfu": Arena.practice(), "plain": true})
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


# ================================================================ real fights

## The real beast comes in as hurt as it is: its wounds and broken parts carry into the fight.
func _carry_beast_wounds(f, rb) -> void:
	if rb == null or not is_instance_valid(rb):
		return
	f.hp = maxf(1.0, roundf(f.max_hp * float(rb.health())))
	R.carry_beast_parts(f,rb)


## Run exactly one normal world step per completed ATB minute. UI decisions,
## frame rate and attack animations never call this directly.
func _advance_temple() -> void:
	if not is_real() or real.applied or sim.replaying or sim.season.ended:
		return
	battle.flow.arena.settle()
	_sync_people()
	_sync_beast_parts()
	sim._sim_step(1.0)
	for f in battle.fighters:
		if f.kind != "disciple" or not f.alive():
			continue
		var d = f.who
		if not is_instance_valid(d) or d.dead or d.gone or d.is_down():
			battle.out_of(f, "fled" if is_instance_valid(d) and d.gone else "down", "%s is out of the fight." % f.name)
			continue
		# Includes fire, poison, healing and other changes in the temple.
		f.hp = f.max_hp * d.health()
		battle.check_fighter(f)
	battle.flow.watchers = Story.onlookers(sim, battle)
	if sim.season.ended:
		battle.result = {"winner": "none", "minutes": battle.minute, "fled": false}
		return
	_join_arrivals()


## The real severed trophy is already on the temple map at the next world
## minute, rather than waiting for the foreground battle to close.
func _sync_beast_parts() -> void:
	if not is_real() or not is_instance_valid(real.get("beast")):
		return
	var rb = real.beast
	for f in battle.fighters:
		if f.kind == "beast":
			R.write_beast_parts(f,rb,true)
	if sim.combat.beast==rb:
		var was_hunting: bool=rb.state=="hunting"
		sim.combat._get_encounter().process_severed(rb)
		if was_hunting and rb.state=="fleeing":
			for f in battle.fighters:
				if f.kind=="beast" and f.alive():
					battle.out_of(f,"fled","The injured beast breaks away.")
			battle.check_end()


## Writes a real fight's outcome back into the Season, once: each disciple's wounds, the beast's
## wounds and broken parts, and a slain or fleeing beast. The journal keeps the same record, so a
## loaded save comes out the same (bout_record.gd).
func _apply_real() -> void:
	if not is_real() or real.get("applied", false) or battle == null:
		return
	real["applied"] = true
	battle.flow.arena.settle()
	var rec := BoutRecord.take(sim, battle, real)
	_journal("bout", [rec])
	BoutRecord.apply(sim, rec)


## Entries a loaded save replays in place of this fight (play_mode.gd _exec).
func _journal(c: String, a: Array) -> void:
	if sim != null and sim.get("mode") != null and sim.mode != null:
		sim.mode._record(c, a)


## The disciples' wounds so far, written back while the fight is still going.
func _sync_people() -> void:
	var rec := BoutRecord.sync(sim, battle)
	_journal("bout_tick", [rec, str(real.get("mode", "hunt"))])
	BoutRecord.apply_people(sim, rec, str(real.get("mode", "hunt")) == "spar")
