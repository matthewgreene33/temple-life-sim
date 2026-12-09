extends SceneTree
## Screenshots of the Hall of Swords and the New Game sword list with its "where it starts" picker
## (needs a display):  xvfb-run godot --path . --resolution 1400x800 -s res://tools/hall_shots.gd -- --out=/some/dir

const TitleScene := preload("res://scenes/title.tscn")
const MainScene := preload("res://scenes/main.tscn")
const GameSetup := preload("res://scripts/game_setup.gd")
const SwordSmith := preload("res://scripts/items/sword_smith.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _run() -> void:
	var out := "user://hall_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var swords: Array = []
	for i in 3:
		swords.append(SwordSmith.forge(rng, {"grade": ["masterwork", "fine", "legendary"][i]}))
	swords[0]["place"] = "hall"
	swords[2]["place"] = "char:Murong Xue"
	# New Game screen.
	var title = TitleScene.instantiate()
	root.add_child(title)
	title._open_new()
	for _i in 10:
		await process_frame
	var ng = title.new_game
	var c := GameSetup.blank_character()
	c["surname"] = "Murong"
	c["given_name"] = "Xue"
	c["sister"] = true
	c["role"] = "core"
	ng.library.append(c)
	ng.included[ng.library.size() - 1] = true
	ng._rebuild_chars()
	ng.sword_library = swords
	for i in swords.size():
		ng.swords_in[i] = true
	ng._rebuild_swords()
	await _shot(out, "1_new_game_swords")
	title.queue_free()
	await process_frame
	# A temple with the hall.
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 4242
	GameSetup.swords = [swords[0]]
	var sim = MainScene.instantiate()
	sim.season_seed = 4242
	root.add_child(sim)
	sim.speed_index = 0
	for _f in 30:
		await process_frame
	var map = sim.map
	var r: Rect2i = map.rooms["sword_hall"]["rect"]
	var centre: Vector2 = map.tile_center(r.position + r.size / 2)
	sim.follow = false
	if sim.mode != null:
		sim.mode.set("detached", true)
	if sim.mode != null and sim.mode.has_method("set_watch"):
		sim.mode.set_watch(true)
	for cl in sim.find_children("*", "CanvasLayer", true, false):
		cl.visible = false
	sim.total_minutes = 600.0   # mid-morning light
	for _f in 20:
		sim.camera.zoom = Vector2(2.6, 2.6 * map.OBLIQUE_Y)
		sim.camera.position = centre
		await process_frame
	for g in sim.cast.filter(func(d): return d.job == "guard"):
		print("guard: ", g.short_name())
	await _shot(out, "2_hall_of_swords")
	quit()
