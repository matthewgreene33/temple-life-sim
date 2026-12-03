extends SceneTree
## Close-up screenshots of activity poses, facing and pets (needs a display, e.g. xvfb-run):
##   godot --path . --resolution 1400x900 -s res://tools/pose_shots.gd -- --out=/some/dir

const MainScene := preload("res://scenes/main.tscn")

const ACTS := ["eat", "dust", "smash", "pray", "sweep", "chat", "cook", "repair", "kneel", "copy"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://pose_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var sim = MainScene.instantiate()
	sim.season_seed = 4242
	sim.set("_next_seed", 0)
	root.add_child(sim)
	for _f in 20:
		await process_frame
	sim.speed_index = 0
	if sim.mode != null:
		sim.mode.set("detached", true)
		sim.mode.set_watch(true)
	var map = sim.map
	var c: Vector2i = map.BOARD_FRONT
	var people: Array = sim.cast.slice(0, ACTS.size())
	var i := 0
	for d in people:
		var t := Vector2i(c.x - 5 + (i % 5) * 2, c.y - 1 + (i / 5) * 3)
		d.tile = t
		d.path.clear()
		d.plan.clear()
		d.asleep = false
		d.activity = ACTS[i]
		d.activity_left = 9999.0
		d.face_tile = t + [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)][i % 4]
		d.face_who = null
		i += 1
	people[5].face_who = people[4]
	sim.animals.adopt(people[0], "stray dog", "Thunder")
	sim.animals.adopt(people[1], "crane", "Old Lung")
	sim.animals.adopt(people[2], "fox kit", "Dumpling")
	sim.animals.adopt(people[3], "temple goat", "General")
	sim.animals.visit("cat", people[4].tile, 999.0, 2)
	sim.animals.adopt(people[6], "very large frog", "Little Abbot")
	for c2 in sim.find_children("*", "CanvasLayer", true, false):
		c2.visible = false
	sim.follow = false
	var center: Vector2 = map.tile_center(c)
	for k in 4:
		for _f in 6:
			sim.camera.zoom = Vector2(2.6, 2.6 * map.OBLIQUE_Y)
			sim.camera.position = center + Vector2(0, 10)
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("%s/poses_%d.png" % [out, k])
	print("pose shots saved to ", out)
	quit()
