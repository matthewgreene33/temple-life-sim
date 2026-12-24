extends SceneTree
## Screenshots of watching a live beast fight from watch mode, in the diorama.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1280x720 -s res://tools/spectate_shots.gd -- /tmp/shots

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
	sim.mode.watch = true
	H.advance(sim, 420)
	sim.combat.summon_beast()
	for i in 600:
		H.advance(sim, 1)
		if sim.combat.beast_battle != null and sim.combat.beast_battle.battle.fighters.size() > 2:
			break
	print("fighting: ", sim.combat.beast_battle != null)
	sim.camera.position = sim.combat.beast.position
	await _frames(30)
	await _shot("watch_0_before")
	sim.combat_view.watch(sim.combat.beast)
	print("watching: ", sim.combat_view.active)
	await _frames(40)
	await _shot("watch_1_open")
	for k in 4:
		H.advance(sim, 1)
		await _frames(8)
		await _shot("watch_%d" % (k + 2))
		await _frames(30)
	sim.combat_view._stop()
	await _frames(20)
	await _shot("watch_9_closed")
	H.stop(sim)
	quit()
