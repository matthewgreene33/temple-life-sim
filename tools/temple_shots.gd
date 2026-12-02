extends SceneTree
## Screenshots of whole generated temples in the real game view (needs a display, e.g. xvfb-run):
##   godot --path . --resolution 1600x1200 -s res://tools/temple_shots.gd -- --out=/some/dir --seeds=11,222,3333

const MainScene := preload("res://scenes/main.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://temple_shots"
	var seeds: Array = [11, 222, 3333]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--seeds="):
			seeds = Array(a.substr(8).split(",")).map(func(x): return int(x))
	DirAccess.make_dir_recursive_absolute(out)
	for s in seeds:
		var sim = MainScene.instantiate()
		sim.season_seed = s
		sim.set("_next_seed", 0)
		root.add_child(sim)
		sim.speed_index = 0
		for _f in 30:
			await process_frame
		var map = sim.map
		var T: float = map.TILE
		var vp := root.get_visible_rect().size
		var tw: float = map.temple_w * T
		var th: float = map.temple_h * T
		var z := minf(vp.x / (tw + 480.0), vp.y / ((th + 640.0) * map.OBLIQUE_Y))
		sim.follow = false
		if sim.mode != null:
			sim.mode.set("detached", true)
		if sim.mode != null and sim.mode.has_method("set_watch"):
			sim.mode.set_watch(true)
		for c in sim.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		for _f in 20:
			sim.camera.zoom = Vector2(z, z * map.OBLIQUE_Y)
			sim.camera.position = Vector2(tw * 0.5, th * 0.5 - 40.0)
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("%s/shot_%d.png" % [out, s])
		print("shot %d: plan %s, %dx%d" % [s, map.layout.get("plan", "?"), map.temple_w, map.temple_h])
		sim.queue_free()
		await process_frame
	quit()
