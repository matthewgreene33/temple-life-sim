extends SceneTree
## Screenshots of the Your kung fu window (U) in the live temple: what you know, and one on the bench.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --path . --resolution 1600x900 -s res://tools/kungfu_panel_shot.gd -- /tmp/shots

const H := preload("res://tests/lib/sim_harness.gd")
const Learning := preload("res://scripts/kungfu/learning.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "/tmp"
	var s = H.start(self, 4242)
	s.mode.set_watch(false)
	var p = s.mode.player
	p.realm = 2
	p.skills.scripture = 0.5
	var n = s.cast.filter(func(d): return d != p and d.style.name != p.style.name and d.role == "outer")[0]
	n.realm = 2
	Learning.lesson(s, n, p, "")
	s.ui.toggle_kungfu()
	await _shot(out, "know")
	var panel = s.ui.kungfu
	var have := Learning.mastered(s, p)
	panel._pick("stance", have.stance.back())
	panel._pick("strike", have.strike[have.strike.size() / 2])
	panel._name.text = "Grandmother Closes the Door"
	panel._preview()
	await _shot(out, "make")
	quit()


func _shot(out: String, name: String) -> void:
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join("panel_%s.png" % name))
	print("shot ", name)
