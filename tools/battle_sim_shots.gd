extends SceneTree
## Screenshots of the in-game battle simulator (scripts/battle/battle_sim_screen.gd).
##   xvfb-run -s "-screen 0 1400x800x24" godot --path . --resolution 1400x800 -s res://tools/battle_sim_shots.gd -- /tmp/shots
## Starts a Season, opens the simulator over the real view, runs each quick setup and saves PNGs.

const H := preload("res://tests/lib/sim_harness.gd")

var out := "/tmp"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	var sim = H.start(self, 4242)
	await _frames(30)
	var bs = sim.battle_sim
	await bs.open()
	await _frames(5)
	await _shot("0_setup")
	for which in ["duel", "hunt5", "team", "core"]:
		bs._preset(which)
		await _frames(2)
		if which == "hunt5":
			await _shot("1_setup_hunt5")
		bs.start_fight()
		await _frames(20)
		await _shot("2_%s_start" % which)
		# let the AI answer for the player until something happens, then grab mid-fight
		var answered := 0
		for i in 600:
			await process_frame
			if not bs.need.is_empty():
				if answered == 0:
					await _shot("3_%s_decision" % which)
				answered += 1
				if bs.need["need"] == "done":
					break
				bs._auto_answer()
			if answered == 6:
				await _frames(10)
				await _shot("4_%s_mid" % which)
				answered += 1
		bs.speed_i = 3
		for i in 900:
			await process_frame
			if not bs.need.is_empty():
				if bs.need["need"] == "done":
					break
				bs._auto_answer()
		await _frames(5)
		await _shot("5_%s_end" % which)
		bs._show_setup()
	bs.close()
	quit()
