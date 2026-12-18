extends SceneTree
## Screenshots of Monster Builder monsters in the game: the New Game list, then each monster in
## user://monsters summoned on the flat map and in the diorama (needs a display):
##   xvfb-run godot --path . --resolution 1400x800 -s res://tools/monster_shots.gd -- --out=/some/dir

const TitleScene := preload("res://scenes/title.tscn")
const MainScene := preload("res://scenes/main.tscn")
const GameSetup := preload("res://scripts/game_setup.gd")
const CustomMonsters := preload("res://scripts/custom_monsters.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _run() -> void:
	var out := "user://monster_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var title = TitleScene.instantiate()
	root.add_child(title)
	title._open_new()
	for _i in 10:
		await process_frame
	await _shot(out, "0_new_game_monsters")
	title.queue_free()
	await process_frame
	var monsters := CustomMonsters.list()
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 4242
	GameSetup.monsters = monsters
	var sim = MainScene.instantiate()
	sim.season_seed = 4242
	root.add_child(sim)
	sim.speed_index = 0
	for _f in 30:
		await process_frame
	sim.follow = false
	if sim.mode != null:
		sim.mode.set("detached", true)
	for cl in sim.find_children("*", "CanvasLayer", true, false):
		cl.visible = false
	sim.total_minutes = 600.0
	var n := 0
	for m in monsters:
		n += 1
		if sim.combat.beast != null:
			sim.combat._remove_beast()
			await process_frame
		sim.combat._get_encounter().queue_custom(m)
		sim.combat.summon_beast()
		var b = sim.combat.beast
		b.tile = sim.map.GATE_INSIDE + Vector2i(0, -7)
		b.position = sim.map.tile_center(b.tile)
		b.facing4 = "left"
		if sim.diorama_view != null and sim.diorama_view.visible:
			sim.toggle_diorama()
		for _f in 20:
			sim.camera.zoom = Vector2(2.0, 2.0 * sim.map.OBLIQUE_Y)
			sim.camera.position = b.position
			await process_frame
		await _shot(out, "%d_%s_flat" % [n, m["id"]])
		sim.toggle_diorama()
		for _f in 30:
			sim.camera.zoom = Vector2(2.6, 2.6 * sim.map.OBLIQUE_Y)
			sim.camera.position = b.position
			await process_frame
		await _shot(out, "%d_%s_diorama" % [n, m["id"]])
		sim.toggle_diorama()
		await process_frame
	quit()
