extends SceneTree
## Screenshots of "Report someone..." at an Elder (word.gd tattling), from a real day of play:
##   xvfb-run godot --path . --resolution 1280x720 -s res://tools/report_shots.gd -- --out=/tmp/shots

const MainScene := preload("res://scenes/main.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://report_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var sim = MainScene.instantiate()
	sim.season_seed = 4242
	sim.set("_next_seed", 0)
	root.add_child(sim)
	sim.speed_index = 0
	for _f in 10:
		await process_frame
	var p = sim.mode.player
	p.set_controlled(false)   # the player's own disciple lives a day on autopilot, seeing what they see
	for i in 1440 + 300:
		sim._sim_step(1.0)
		if i % 60 == 0:
			sim.mode.knowledge.update(60.0)
	p.set_controlled(true)
	var elder = sim.word.nearest_authority(p, [])
	p._abort()
	p.tile = elder.tile + Vector2i(1, 0) if sim.map.walkable(elder.tile + Vector2i(1, 0)) else elder.tile
	p.position = elder.position + Vector2(sim.map.TILE, 0)
	sim.camera.position = p.position
	sim.camera.zoom = Vector2(1.5, 1.5 * sim.map.OBLIQUE_Y)
	for _f in 20:
		await process_frame
	print("player saw %d things" % sim.word.player_saw.size())
	sim.mode.open_report_menu(elder)
	for _f in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + "/1_people.png")
	var best = null
	for d in sim.cast:
		if d != p and (best == null or sim.word.player_seen_of(d).size() > sim.word.player_seen_of(best).size()):
			best = d
	sim.mode._open_seen_menu(elder, best)
	for _f in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + "/2_seen.png")
	var seen: Array = sim.word.player_seen_of(best)
	var pick: Dictionary = seen[0]
	for r in seen:
		if r["offence"] != "":
			pick = r
			break
	sim.mode._tattle(elder, best, pick)
	for _f in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + "/3_told.png")
	print("told: %s -> %s" % [pick["line"], pick["offence"]])
	quit()
