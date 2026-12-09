extends SceneTree
## Close-up of the Training Yard stances (horse, bow, empty) facing down, right, left and up,
## plus two bare-handed fighters in guard. Needs a display (xvfb-run):
##   godot --path . --resolution 1400x900 -s res://tools/stance_shots.gd -- --out=/some/dir

const MainScene := preload("res://scenes/main.tscn")
const STANCES := ["horse", "bow", "empty"]
const FACE := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://stance_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var sim = MainScene.instantiate()
	sim.season_seed = 4242
	root.add_child(sim)
	for _f in 20:
		await process_frame
	sim.total_minutes = 15.0 * 60.0     # mid-afternoon light
	for _f in 5:
		await process_frame
	sim.speed_index = 0
	if sim.mode != null:
		sim.mode.set("detached", true)
		sim.mode.set_watch(true)
	var map = sim.map
	var c: Vector2i = map.DUEL_SPOT_A
	var people: Array = sim.cast.filter(func(d): return d != sim.mode.player).slice(0, 12)
	var i := 0
	for d in people:
		var t := Vector2i(c.x - 3 + (i % 4) * 2, c.y - 3 + (i / 4) * 2)
		d.tile = t
		d.position = map.tile_center(t)
		d.path.clear()
		d.plan.clear()
		d.asleep = false
		d.activity = "train"
		d.held_stance = STANCES[(i / 4) % 3]
		d.activity_left = 9999.0
		d.face_tile = t + FACE[i % 4]
		d.face_who = null
		i += 1
	for c2 in sim.find_children("*", "CanvasLayer", true, false):
		c2.visible = false
	sim.follow = false
	var center: Vector2 = map.tile_center(c)
	for k in 3:
		for _f in 9:
			sim.camera.zoom = Vector2(3.4, 3.4 * map.OBLIQUE_Y)
			sim.camera.position = center + Vector2(4, -20)
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("%s/stances_%d.png" % [out, k])
	print("stance shots saved to ", out)
	quit()
