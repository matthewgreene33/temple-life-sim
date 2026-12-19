extends SceneTree
## Screenshots of aiming with the mouse: at your turn, pick a sword attack, then point at each
## part of the target in turn (it lights up) and finally click one.
##   xvfb-run -a -s "-screen 0 1400x800x24" godot --rendering-driver opengl3 --path . --resolution 1400x800 -s res://tools/battle_aim_shots.gd -- /tmp/aim duel,hunt5

const H := preload("res://tests/lib/sim_harness.gd")

var out := "/tmp"
var which: Array = ["duel", "hunt5"]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		which = Array(a[1].split(","))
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
	H.advance(sim, 420)
	await _frames(40)
	var bs = sim.battle_sim
	await bs.open()
	await _frames(5)
	for w in which:
		bs._preset(w)
		bs.start_fight()
		await _frames(120)
		for i in 6000:
			await process_frame
			if bs.need.is_empty():
				continue
			if bs.need["need"] == "turn":
				break
			bs._auto_answer()
		var acts: Array = bs.battle.actions(bs._turn["f"]).filter(func(x): return x["type"] in ["sword", "kungfu"] and x["ok"])
		bs._pick_action(acts[0])
		if bs._turn["step"] == "target":
			bs._turn["target"] = bs._turn["foes"][0]
			bs._turn["step"] = "part"
			bs._draw_turn()
		await _frames(70)
		var zones: Array = bs._aim_zones(bs._turn["target"])
		print(w, " zones ", zones.size(), " ", zones.map(func(z): return z["part"]["name"]))
		var k := 0
		for z in zones:
			bs.aim_mouse = z["segs"][0][0].lerp(z["segs"][0][1], 0.5)
			await _frames(3)
			if k < 3 or z["part"]["kind"] in ["neck", "eye", "head"]:
				await _shot("%s_aim_%02d_%s" % [w, k, z["part"]["key"]])
			k += 1
		bs.aim_mouse = zones[0]["segs"][0][0]
		await _frames(2)
		bs._aim_pick(bs._aim_hover["f"], bs._aim_hover["part"])
		await _frames(30)
		await _shot("%s_after_click" % w)
		bs.aim_mouse = null
		bs._show_setup()
		await _frames(30)
	bs.close()
	quit()
