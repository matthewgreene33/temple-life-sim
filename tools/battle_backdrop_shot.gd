extends SceneTree
## Saves the plain temple view the battle simulator uses as its backdrop (no UI), at midday.
##   xvfb-run godot --rendering-driver opengl3 --path . --resolution 1400x800 -s res://tools/battle_backdrop_shot.gd -- out.png

const H := preload("res://tests/lib/sim_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/backdrop.png"
	var sim = H.start(self, 4242)
	H.advance(sim, int(OS.get_environment("ADVANCE")) if OS.get_environment("ADVANCE") != "" else 420)
	for i in 40:
		await process_frame
	var bs = sim.battle_sim
	await bs.open()
	bs._back.texture.get_image().save_png(out)
	print("saved ", out, " clock ", sim.get("clock"))
	bs.close()
	quit()
