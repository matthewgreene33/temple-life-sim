extends SceneTree
## Frames for a short video of word.gd: a witness runs to an Elder, a culprit knocks them out on
## the way, a bystander sees that and runs instead, and the Elder comes for the culprit.
##   xvfb-run godot --path . --resolution 1280x720 -s res://tools/word_demo.gd -- --out=/tmp/frames
##   ffmpeg -framerate 12 -i /tmp/frames/f_%05d.png -pix_fmt yuv420p word_demo.mp4

const MainScene := preload("res://scenes/main.tscn")

var out := "user://word_demo"
var sim
var n := 0
var caption: Label
var focus = null


func _initialize() -> void:
	_run.call_deferred()


func _shot(times: int = 1) -> void:
	for _i in times:
		if focus != null:
			sim.camera.position = sim.camera.position.lerp(focus.position, 0.35)
		await process_frame
		root.get_texture().get_image().save_png("%s/f_%05d.png" % [out, n])
		n += 1


func _say(text: String) -> void:
	caption.text = text


func _run_minutes(mins: float, per_frame: float = 1.0, until := Callable()) -> void:
	var t := 0.0
	while t < mins:
		sim._sim_step(per_frame)
		t += per_frame
		await _shot()
		if until.is_valid() and until.call():
			break


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	sim = MainScene.instantiate()
	sim.season_seed = 4242
	sim.set("_next_seed", 0)
	root.add_child(sim)
	sim.speed_index = 0
	sim.mode.set_watch(true)
	sim.mode.set("detached", true)
	sim.follow = false
	for _f in 10:
		await process_frame
	while sim.minute_of_day() < 600.0 or sim.minute_of_day() > 640.0:
		sim._sim_step(1.0)
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color(0, 0, 0, 0.72)
	panel.position = Vector2(0, 0)
	panel.size = Vector2(1280, 64)
	layer.add_child(panel)
	caption = Label.new()
	caption.position = Vector2(16, 10)
	caption.size = Vector2(1248, 48)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 20)
	layer.add_child(caption)
	sim.camera.zoom = Vector2(1.6, 1.6 * sim.map.OBLIQUE_Y)

	var outers: Array = sim.cast.filter(func(d): return d.role == "outer" and not d.get("controlled") and not d.gone)
	var culprit = outers[0]
	var w = outers[1]
	var bystander = outers[2]
	for k in ["honesty", "piety", "courage"]:
		w.traits[k] = 1.0
		bystander.traits[k] = 1.0
	for k in ["honesty", "kindness"]:
		culprit.traits[k] = 0.0
	for k in ["temper", "pride", "courage"]:
		culprit.traits[k] = 1.0
	culprit.fighting = 0.95
	w.fighting = 0.1
	# Stage it in the courtyard, away from the Elders.
	var spot: Vector2i = sim.map.random_courtyard_tile(sim.rng)
	var far := -1
	for _k in 60:   # as far from every Elder as the courtyard allows, so the run takes a while
		var c: Vector2i = sim.map.random_courtyard_tile(sim.rng)
		var near := 999
		for a in sim.word.authorities():
			near = mini(near, absi(a.tile.x - c.x) + absi(a.tile.y - c.y))
		if near > far:
			far = near
			spot = c
	for d in [culprit, w, bystander]:
		d._abort()
	culprit.tile = spot
	w.tile = spot + Vector2i(2, 0) if sim.map.walkable(spot + Vector2i(2, 0)) else spot
	bystander.tile = spot + Vector2i(0, 5) if sim.map.walkable(spot + Vector2i(0, 5)) else spot
	for d in [culprit, w, bystander]:
		d.position = sim.map.tile_center(d.tile) if sim.map.has_method("tile_center") else d.position
	focus = culprit
	sim.camera.position = culprit.position
	_say("1. %s smashes a lantern in the courtyard. %s sees it." % [culprit.short_name(), w.short_name()])
	await _shot(18)
	sim.word.witness(w, culprit, "property_damage", "smashing a courtyard lantern")
	sim.word.exposed.get_or_add(culprit.id, {})[w.id] = sim.word.incidents[-1]["id"]
	w.think_timer = 0.0
	culprit.think_timer = 0.0
	_say("2. %s sets off to tell an Elder. The news has to walk there." % w.short_name())
	focus = w
	await _run_minutes(4.0, 0.5)
	_say("3. %s knows they were seen, and goes after %s." % [culprit.short_name(), w.short_name()])
	focus = culprit
	var stage := 3
	var t := 0.0
	while t < 400.0 and sim.word.stats["judged"] == 0:
		sim._sim_step(0.5)
		t += 0.5
		if stage == 3 and w.is_down():
			stage = 4
			_say("4. %s knocks %s senseless. That report will never arrive." % [culprit.short_name(), w.short_name()])
			if not sim.word.carrying_report(bystander):
				sim.word.witness(bystander, culprit, "assault", "beating %s senseless" % w.short_name(), w)
			await _shot(16)
		if stage == 4 and sim.word.carrying_report(bystander):
			stage = 5
			focus = bystander
			_say("5. But %s saw the beating, and now THEY run for an Elder." % bystander.short_name())
		if stage < 6 and sim.word.stats["delivered"] > 0:
			stage = 6
			var elder = sim.by_id[sim.word.cases[-1]["authority"]]
			focus = elder
			_say("6. Word reaches %s, who comes looking for %s." % [elder.short_name(), culprit.short_name()])
		await _shot()
	focus = culprit
	var L: Dictionary = sim.law.ledger[culprit.id]
	_say("7. Disciplined on the spot: %s." % (L["history"][-1] if not L["history"].is_empty() else "-"))
	await _run_minutes(20.0, 0.5)
	print("word demo: %d frames, stats %s" % [n, sim.word.stats])
	quit()
