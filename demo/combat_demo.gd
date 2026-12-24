extends Node3D
## A small stand-alone duel for judging the core fight loop (demo/README.md). Not part of the game.

const R = preload("res://demo/duel_rules.gd")
const Fighter3D = preload("res://scripts/battle/battle_fighter_3d.gd")
const Look = preload("res://scripts/render/disciple_look.gd")

const HOME := {"you": Vector3(-1.5, 0, 0.35), "rival": Vector3(1.5, 0, -0.35)}
const REACH := 1.8          # how close the attacker comes before the pose is held
const SLOW := 0.55          # the blow and the answer play at this speed

var rng := RandomNumberGenerator.new()
var f := {}                 # "you"/"rival" -> rules state
var body := {}              # "you"/"rival" -> Fighter3D
var cam: Camera3D
var cam_at := Vector3(0, 1.0, 0)
var cam_dist := 7.4
var goal_at := Vector3(0, 1.0, 0)
var goal_dist := 7.4
var head: Label
var sub: Label
var call_out: Label
var buttons: HBoxContainer
var bars := {}
var keys: Array = []        # Callables for keys 1..n
var feinting := false
var exchange := 0
var auto := ""              # test capture: "--auto=<folder>"
var shots := 0

signal chosen(what: String)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--auto="):
			auto = a.substr(7)
	rng.seed = 7 if auto != "" else int(Time.get_unix_time_from_system())
	_build_yard()
	_build_hud()
	_new_fight()

# ---------------------------------------------------------------- stage

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m

func _box(at: Vector3, size: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = _mat(c)
	mi.position = at
	add_child(mi)

## A bare paved yard with one wall well behind, so nothing can ever stand in front of the fight.
func _build_yard() -> void:
	_box(Vector3(0, -0.6, 0), Vector3(40, 1, 30), Color("4a4640"))
	for x in range(-12, 12):
		for z in range(-7, 7):
			var shade := 0.02 * float((x * 7 + z * 13) % 4)
			_box(Vector3(x + 0.5, -0.09, z + 0.5), Vector3(0.96, 0.18, 0.96), Color(0.55 + shade, 0.51 + shade, 0.45 + shade))
	_box(Vector3(0, 1.4, -7.5), Vector3(26, 2.8, 0.5), Color("5d1f22"))
	_box(Vector3(0, 2.95, -7.5), Vector3(26.6, 0.35, 1.0), Color("2b2a30"))
	for x in [-9, -3, 3, 9]:
		_box(Vector3(x, 1.4, -7.15), Vector3(0.35, 2.8, 0.35), Color("7a2a24"))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("1a1a22")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("9a96a8")
	e.ambient_light_energy = 0.75
	env.environment = e
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 34
	add_child(cam)
	_aim_camera(1.0)
	cam.current = true

func _aim_camera(delta: float) -> void:
	var k := clampf(delta * 5.0, 0.0, 1.0)
	cam_at = cam_at.lerp(goal_at, k)
	cam_dist = lerpf(cam_dist, goal_dist, k)
	var p := deg_to_rad(Fighter3D.PITCH)
	# looking a little below the fighters' middle keeps their feet above the choice panel
	cam.position = cam_at + Vector3(0, sin(p), cos(p)) * cam_dist + Vector3(0, -0.55, 0)
	cam.rotation = Vector3(-p, 0, 0)

func _process(delta: float) -> void:
	_aim_camera(delta / maxf(0.01, Engine.time_scale))

func _make(who: String, seed_id: int) -> Fighter3D:
	var look: Dictionary = Look.random_look(seed_id, "inner" if who == "you" else "core")
	look.body = "average_m" if who == "you" else "broad_m"
	look.sash = "hall_indigo" if who == "you" else "hall_vermilion"
	var s = Look.make_sprite(look)
	var layers: Array = []
	for l in s.layers:
		layers.append({"name": str(l["part"]["name"]), "palette": str(l["palette"])})
	s.free()
	var n: Fighter3D = Fighter3D.new()
	add_child(n)
	n.setup_disciple(look.body, layers, "ally" if who == "you" else "enemy", false)
	n.position = HOME[who]
	return n

# ---------------------------------------------------------------- HUD

func _label(parent: Node, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _build_hud() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	for who in ["you", "rival"]:
		var box := VBoxContainer.new()
		box.position = Vector2(20 if who == "you" else 940, 14)
		box.size = Vector2(320, 90)
		root.add_child(box)
		var name_l := _label(box, 20, Color("ffd97a") if who == "you" else Color("ff9b85"))
		var hp := ProgressBar.new()
		hp.max_value = R.MAX_HP
		hp.show_percentage = false
		hp.custom_minimum_size = Vector2(320, 16)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("c8463c")
		hp.add_theme_stylebox_override("fill", fill)
		box.add_child(hp)
		bars[who] = {"name": name_l, "hp": hp, "info": _label(box, 18)}
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.05, 0.06, 0.92)
	st.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", st)
	panel.position = Vector2(0, 508)
	panel.size = Vector2(1280, 212)
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	head = _label(col, 24, Color("ffe6a8"))
	sub = _label(col, 17, Color("d8d2c8"))
	buttons = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	col.add_child(buttons)
	call_out = _label(root, 34, Color("fff2cc"))
	call_out.position = Vector2(140, 112)
	call_out.size = Vector2(1000, 60)

func _refresh() -> void:
	for who in bars:
		var s: Dictionary = f[who]
		bars[who].name.text = "%s   %d / %d" % [s.name, s.hp, R.MAX_HP]
		bars[who].hp.value = s.hp
		var broken: Array = []
		if not s.arm:
			broken.append("arm broken")
		if not s.leg:
			broken.append("leg broken")
		elif s.sweeps == 1:
			broken.append("leg hurt")
		bars[who].info.text = "Breath %s%s" % ["●".repeat(s.breath) + "○".repeat(R.MAX_BREATH - s.breath),
			"" if broken.is_empty() else "   " + ", ".join(broken)]

func _menu(title: String, line: String, options: Array) -> void:
	head.text = title
	sub.text = line
	for c in buttons.get_children():
		c.queue_free()
	keys = []
	for o in options:
		var b := Button.new()
		b.text = "%d  %s\n%s" % [keys.size() + 1, o.label, o.does]
		b.disabled = not o.get("ok", true)
		b.custom_minimum_size = Vector2(minf(300.0, 1220.0 / options.size()), 86)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 16)
		var pick := func():
			if not b.disabled:
				chosen.emit(o.id)
		b.pressed.connect(pick)
		buttons.add_child(b)
		keys.append(pick)

func _clear_menu(title := "", line := "") -> void:
	_menu(title, line, [])

func _unhandled_key_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var i: int = ev.keycode - KEY_1
		if i >= 0 and i < keys.size():
			keys[i].call()

func _sfx(name: String, db := -6.0) -> void:
	var path := "res://assets/generated/sfx/%s.wav" % name
	if not ResourceLoader.exists(path):
		return
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.volume_db = db
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _ask(kind: String) -> String:
	if auto == "":
		return await chosen
	await _wait(0.9)
	await _shot(kind)
	var open: Array = []
	for i in keys.size():
		if not (buttons.get_child(buttons.get_child_count() - keys.size() + i) as Button).disabled:
			open.append(i)
	var pick: int = open[rng.randi() % open.size()]
	keys[pick].call_deferred()
	return await chosen

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	shots += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [auto, shots, name])
	if shots >= 16:
		get_tree().quit()

# ---------------------------------------------------------------- the fight

func _new_fight() -> void:
	Engine.time_scale = 1.0
	for n in body.values():
		n.queue_free()
	f = {"you": R.fighter("You"), "rival": R.fighter("Brother Zhao")}
	body = {"you": _make("you", 11), "rival": _make("rival", 23)}
	body.you.face_toward(HOME.rival)
	body.rival.face_toward(HOME.you)
	call_out.text = ""
	_refresh()
	_menu("Brother Zhao bows. A duel, bare hands.",
		"Read the pose he stops in and answer it. A right dodge gives you a free strike. Breath pays for feints and guards.",
		[{"id": "go", "label": "Fight", "does": "He moves first."}])
	await _ask("start")
	var who := "rival"
	while f.you.hp > 0 and f.rival.hp > 0:
		exchange += 1
		R.new_turn(f[who])
		_refresh()
		if who == "rival":
			await _rival_attacks()
		else:
			await _you_attack()
		who = "you" if who == "rival" else "rival"
	var won: bool = f.rival.hp == 0
	var loser := "rival" if won else "you"
	body[loser].set_stance("kneel")
	body[loser].set_out("yielded")
	goal_at = Vector3(0, 1.0, 0)
	goal_dist = 7.4
	_menu("You win." if won else "You yield.", "That was %d exchanges." % exchange,
		[{"id": "again", "label": "Fight again", "does": "Same two disciples."}])
	await _ask("end")
	exchange = 0
	_new_fight()

## The attacker closes and stops in the pose just before contact. The camera frames both.
func _wind_up(att: String, def: String, blow: String) -> void:
	var a: Fighter3D = body[att]
	var toward: Vector3 = (HOME[def] - HOME[att]).normalized()
	a.move_to(HOME[def] - toward * REACH)
	await _wait(0.45)
	a.face_toward(HOME[def])
	_hold(a, blow)
	_sfx("ready", -10.0)
	goal_at = (a.goal() + HOME[def]) * 0.5 + Vector3(0, 1.0, 0)
	goal_dist = 5.3
	await _wait(0.5)

## Freezes on the one frame of the blow that reads best (arms up, leg out, or crouched).
func _hold(a: Fighter3D, blow: String) -> void:
	var b: Dictionary = R.BLOWS[blow]
	a.hold_windup({"anim": b.anim, "kind": "kungfu"}, rng)
	a._strike_t = (float(b.hold) + 0.5) / 12.0
	a._show(b.anim, int(b.hold))

## The held blow and the answer play together, slowly, as one event.
func _play_out(att: String, def: String, real: String, shown: String, how: String, out: Dictionary) -> void:
	var a: Fighter3D = body[att]
	var d: Fighter3D = body[def]
	Engine.time_scale = SLOW
	if out.feint:
		# the lie is seen to be dropped before the real blow goes in
		call_out.text = "Feint! It was the %s." % R.BLOWS[real].short
		a.release_windup()
		a.strike({"anim": "fist_guard", "kind": "kungfu"}, rng)
		await get_tree().create_timer(0.16).timeout
		a.strike({"anim": R.BLOWS[real].anim, "kind": "kungfu"}, rng)
		_hold(a, real)
		await get_tree().create_timer(0.22).timeout
		a.release_windup()
	else:
		a.release_windup()
	_sfx("swing")
	var away: Vector3 = (HOME[def] - HOME[att]).normalized()
	match how:
		"duck":
			d.perform("duck")
		"hop":
			d.perform("hop")
			d.move_to(HOME[def], 0.85)
		"sidestep":
			d.perform("sway")
			d.move_to(HOME[def] + Vector3(away.x * 0.55, 0, 0.6))
		"guard":
			d.perform("parry")
	await get_tree().create_timer(0.14).timeout
	_sfx({"dodged": "dodge", "guarded": "clang", "hit": "hit"}[out.result], -3.0)
	if out.result == "dodged":
		_float(d, "MISS", Color("9fe8ff"))
	else:
		d.hit(1.0 if out.result == "hit" else 0.35)
		if out.result == "hit":
			d.perform("stagger")
		_float(d, str(int(out.dmg)), Color("ffcf5a") if out.result == "guarded" else Color("ff6a55"))
		Engine.time_scale = 0.05          # a beat on contact
		await _wait(0.12)
		Engine.time_scale = SLOW
	_refresh()
	await get_tree().create_timer(0.4).timeout
	Engine.time_scale = 1.0

func _float(on: Fighter3D, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.font_size = 96
	l.outline_size = 24
	l.pixel_size = 0.005
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = on.position + Vector3(0, 2.1, 0)
	add_child(l)
	var t := create_tween()
	t.tween_property(l, "position:y", l.position.y + 0.6, 0.8)
	t.tween_callback(l.queue_free)

func _reset_places() -> void:
	goal_at = Vector3(0, 1.0, 0)
	goal_dist = 7.4
	for who in body:
		body[who].move_to(HOME[who])
	await _wait(0.5)
	for who in body:
		body[who].face_toward(HOME["rival" if who == "you" else "you"])
	call_out.text = ""

func _rival_attacks() -> void:
	var plan: Dictionary = R.ai_attack(rng, f.rival, f.you)
	if plan.has("rest"):
		R.catch_breath(f.rival)
		_refresh()
		call_out.text = "Zhao steps back and catches his breath."
		_clear_menu()
		await _wait(1.3)
		call_out.text = ""
		return
	_clear_menu("Zhao closes in...")
	await _wind_up("rival", "you", plan.shown)
	var shown: Dictionary = R.BLOWS[plan.shown]
	var options: Array = []
	for d in ["duck", "sidestep", "hop"]:
		var beats: Dictionary = R.BLOWS[R.DODGES[d]]
		options.append({"id": d, "label": d.capitalize(), "does": "Beats the %s. Then you strike free." % beats.short, "ok": R.can_defend(f.you, d)})
	options.append({"id": "guard", "label": "Guard", "does": "Any blow, one third damage. 1 breath. No free strike.", "ok": R.can_defend(f.you, "guard")})
	var warn := "He has breath, so this could be a feint." if R.can_feint(f.rival) else "He has no breath to feint with. What you see is what's coming."
	_menu("%s coming  (%d damage)" % [shown.name, shown.dmg], warn, options)
	var how := await _ask("answer")
	_clear_menu()
	var out: Dictionary = R.resolve(f.rival, f.you, plan.real, plan.shown, how)
	await _play_out("rival", "you", plan.real, plan.shown, how, out)
	var said := {"dodged": "You read it.", "guarded": "Guarded.", "hit": "It lands."}
	call_out.text = ("Feint! " if out.feint else "") + "%s %s" % [said[out.result], out.note]
	if out.result == "dodged" and f.you.hp > 0:
		await _your_counter(plan.real)
	else:
		_clear_menu()
		await _wait(1.4)
	await _reset_places()

func _your_counter(blow: String) -> void:
	var limb: String = R.BLOWS[blow].limb
	var does := "%d damage, and he loses %s." % [R.COUNTER_LIMB, "his high claw and his guard" if limb == "arm" else "his sweep and his hop"]
	_menu("He's overextended. Free strike.", "He can't answer this one.", [
		{"id": "head", "label": "Strike the head", "does": "%d damage." % R.COUNTER_HEAD},
		{"id": "limb", "label": "Break his %s" % limb, "does": does if f.rival[limb] else "Already broken.", "ok": f.rival[limb]}])
	var where := await _ask("counter")
	_clear_menu()
	var out: Dictionary = R.counter(f.rival, blow, where)
	var me: Fighter3D = body.you
	Engine.time_scale = SLOW
	me.move_to(body.rival.position - (HOME.rival - HOME.you).normalized() * 1.0)
	await get_tree().create_timer(0.2).timeout
	me.strike({"anim": "punch" if where == "head" else "palm", "kind": "kungfu"}, rng)
	await get_tree().create_timer(0.18).timeout
	_sfx("crit" if where == "head" else "sever", -3.0)
	body.rival.hit(1.0)
	body.rival.perform("stagger")
	_float(body.rival, str(int(out.dmg)), Color("ff6a55"))
	_refresh()
	call_out.text = out.note if out.note != "" else "Clean to the head."
	await get_tree().create_timer(0.5).timeout
	Engine.time_scale = 1.0
	await _wait(1.0)

func _you_attack() -> void:
	feinting = feinting and R.can_feint(f.you)
	var pick := ""
	while true:
		var options: Array = []
		for b in ["high", "kick", "sweep"]:
			var blow: Dictionary = R.BLOWS[b]
			var does := "%d damage." % blow.dmg
			if b == "kick":
				does += " Takes 1 of his breath."
			elif b == "sweep":
				does += " Two landed sweeps break his leg."
			options.append({"id": b, "label": blow.name, "does": does, "ok": R.can_throw(f.you, b)})
		options.append({"id": "feint", "label": "Feint: ON" if feinting else "Feint: off",
			"does": "Show a different blow first. 1 breath.", "ok": R.can_feint(f.you)})
		options.append({"id": "rest", "label": "Catch breath", "does": "No attack. 2 breath back."})
		var hint := "Zhao will answer what he sees."
		if not R.can_feint(f.you):
			hint = "You're out of breath to feint with, and he knows it."
		_menu("Your turn. What do you throw?", hint, options)
		pick = await _ask("attack")
		if pick != "feint":
			break
		feinting = not feinting
	_clear_menu()
	if pick == "rest":
		R.catch_breath(f.you)
		_refresh()
		call_out.text = "You catch your breath."
		await _wait(1.0)
		call_out.text = ""
		return
	var shown := pick
	if feinting:
		var others := R.blows(f.you).filter(func(x): return x != pick)
		shown = others[rng.randi() % others.size()]
	feinting = false
	var how: String = R.ai_defend(rng, f.rival, f.you, shown)
	await _wind_up("you", "rival", shown)
	await _wait(0.25)
	var out: Dictionary = R.resolve(f.you, f.rival, pick, shown, how)
	await _play_out("you", "rival", pick, shown, how, out)
	var told: String = {"duck": "He ducked", "sidestep": "He sidestepped", "hop": "He hopped", "guard": "He guarded"}[how]
	var said := {"dodged": "%s. You were read." % told, "guarded": "He guarded.", "hit": "It lands."}
	call_out.text = ("Feint! " if out.feint else "") + "%s %s" % [said[out.result], out.note]
	await _wait(1.2)
	if out.result == "dodged" and f.rival.hp > 0:
		var where: String = R.ai_counter(rng, f.you, pick)
		var c: Dictionary = R.counter(f.you, pick, where)
		var z: Fighter3D = body.rival
		Engine.time_scale = SLOW
		z.move_to(body.you.position + (HOME.rival - HOME.you).normalized() * 1.0)
		await get_tree().create_timer(0.2).timeout
		z.strike({"anim": "punch" if where == "head" else "palm", "kind": "kungfu"}, rng)
		await get_tree().create_timer(0.18).timeout
		_sfx("crit" if where == "head" else "sever", -3.0)
		body.you.hit(1.0)
		body.you.perform("stagger")
		_float(body.you, str(int(c.dmg)), Color("ff6a55"))
		_refresh()
		call_out.text = "His free strike. " + (c.note if c.note != "" else "Clean to your head.")
		await get_tree().create_timer(0.5).timeout
		Engine.time_scale = 1.0
		await _wait(1.0)
	await _reset_places()
