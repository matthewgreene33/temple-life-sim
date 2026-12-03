extends SceneTree
## Records the combat view: a duel watched in the cinematic view, then a great beast fight.
## Needs a display (xvfb-run) and Godot's movie writer:
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 30 --write-movie /tmp/combat.avi -s res://tools/combat_view_movie.gd -- --seed=4242

const MainScene := preload("res://scenes/main.tscn")

var sim
var seed_value := 4242


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.substr(7))
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _fighters() -> Array:
	var pool: Array = sim.cast.filter(func(d): return not d.is_down() and d.fight == null and d != sim.mode.player)
	# Sword carriers first, so the sword strikes show.
	pool.sort_custom(func(a, b): return int(a._art != null and a._art.has_sword) > int(b._art != null and b._art.has_sword))
	return pool.slice(0, 2)


func _place(d, t: Vector2i) -> void:
	d.path.clear()
	d.tile = t
	d.position = sim.map.tile_center(t)
	d.asleep = false


func _run() -> void:
	sim = MainScene.instantiate()
	sim.season_seed = seed_value
	root.add_child(sim)
	await _frames(10)
	sim.mode.set_watch(true)
	sim.total_minutes = 15.0 * 60.0     # mid-afternoon light
	for d in sim.cast:
		d.asleep = false
		d.activity = "idle"
		d.activity_left = 0.0
	sim.set_speed(3)
	await _frames(20)
	# 1. A duel, watched.
	var p := _fighters()
	_place(p[0], sim.map.DUEL_SPOT_A)
	_place(p[1], sim.map.DUEL_SPOT_B + Vector2i(1, 0))
	var ev := {"id": "movieduel", "kind": "duel", "a": p[0].id, "b": p[1].id, "name": "Duel", "start": 0, "end": 0, "room": "courtyard"}
	sim.combat.start_fight("duel", p[0], p[1], ev)
	var f: Dictionary = sim.combat.fights[sim.combat.fights.size() - 1]
	sim.camera.position = (p[0].position + p[1].position) * 0.5
	await _frames(30)
	sim.combat_view._start(f)
	var n := 0
	while sim.combat_view.active and n < 30 * 40:
		await process_frame
		n += 1
	# 2. A great beast, watched once someone engages it.
	sim.set_speed(6)
	sim.combat.summon_beast()
	n = 0
	while n < 30 * 60 and not sim.combat_view.offered.keys().any(func(k): return str(k).begins_with("beast")):
		await process_frame
		n += 1
	if sim.combat.beast_active():
		sim.set_speed(3)
		sim.combat_view._start("beast")
		n = 0
		while sim.combat_view.active and n < 30 * 25:
			await process_frame
			n += 1
	quit()
