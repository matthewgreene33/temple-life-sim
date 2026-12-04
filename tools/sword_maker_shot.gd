extends SceneTree
## A screenshot of the sword maker with a rolled legendary sword (needs a display):
##   xvfb-run godot --path . --resolution 1400x800 -s res://tools/sword_maker_shot.gd -- --out=/some/dir

const SwordMaker := preload("res://scripts/ui/title/sword_maker.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var m = SwordMaker.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(m)
	await process_frame
	m._rng.seed = 77
	m._roll_all()
	m._roll_history()
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("sword_maker.png"))
	quit()
