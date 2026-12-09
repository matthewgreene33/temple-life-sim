extends SceneTree
## Screenshots of the title screen, the New Game screen and the character maker (needs a display):
##   xvfb-run godot --path . --resolution 1600x900 -s res://tools/title_shots.gd -- --out=/some/dir

const TitleScene := preload("res://scenes/title.tscn")
const GameSetup := preload("res://scripts/game_setup.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _run() -> void:
	var out := "user://title_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var title = TitleScene.instantiate()
	root.add_child(title)
	await _shot(out, "1_title")
	title._open_new()
	for _i in 10:
		await process_frame
	await _shot(out, "2_new_game")
	var ng = title.new_game
	var c := GameSetup.blank_character()
	c["surname"] = "Murong"
	c["given_name"] = "Xue"
	c["sister"] = true
	c["role"] = "core"
	c["age"] = 27
	c["blade"] = true
	c["backstory"] = "Swore to find the sword that killed her teacher."
	c["traits"] = {"courage": 0.9, "temper": 0.8}
	c["look"] = {"shape": "slim", "skin": "honey", "eye": "amber", "face": "stern", "hair": "long", "hair_col": "crimson_dye", "beard": "", "sash": "hall_jade"}
	ng.open_maker(-1)
	ng._maker.edit(c)
	await _shot(out, "3_character_maker")
	title._back_to_menu()
	title._open_options()
	await _shot(out, "4_options")
	quit()
