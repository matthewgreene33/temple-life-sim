extends SceneTree
## Screenshots of the battle simulator in the live temple view (the camera flies down to the
## fight; fighters are depth sprites on the ground: scripts/battle/battle_fighter_3d.gd).
##   xvfb-run -a -s "-screen 0 1400x800x24" godot --rendering-driver opengl3 --path . --resolution 1400x800 -s res://tools/battle_sim_live_shots.gd -- /tmp/shots duel,hunt5

const H := preload("res://tests/lib/sim_harness.gd")

var out := "/tmp"
var which: Array = ["duel", "hunt5", "team", "core"]
var clips := 4
var legendary := false


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		which = Array(a[1].split(","))
	if a.size() > 2:
		clips = int(a[2])
	if a.size() > 3:
		legendary = a[3] == "legendary"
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
	H.advance(sim, 420)       # mid-morning light
	await _frames(40)
	var bs = sim.battle_sim
	await bs.open()
	await _frames(5)
	await _shot("0_setup")
	for w in which:
		bs._preset(w)
		if legendary:
			for sp in bs.setup["allies"] + bs.setup["enemies"]:
				if sp["kind"] == "disciple":
					sp["legendary"] = true
		await _frames(2)
		bs.start_fight()
		bs.running = false
		await _frames(150)    # the camera's flight down
		var dv = sim.diorama_view
		print("cam pitch ", dv.rig.pitch_degrees, " dist ", dv.rig.distance, " yaw ", dv.rig.yaw_degrees, " pos ", dv.rig.position, " focus ", dv.battle_focus)
		await _shot("1_%s_start" % w)
		bs.running = true
		var answered := 0
		var clip := 0
		for i in 900:
			await process_frame
			if not bs.need.is_empty():
				answered += 1
				if bs.need["need"] == "done":
					break
				bs._auto_answer()
			if answered >= 1 and clip < clips:
				if i % 2 == 0:
					await _shot("2_%s_clip_%02d" % [w, clip])
					clip += 1
		await _frames(5)
		await _shot("3_%s_end" % w)
		bs._show_setup()
		await _frames(60)
	bs.close()
	await _frames(90)
	await _shot("4_closed")
	quit()
