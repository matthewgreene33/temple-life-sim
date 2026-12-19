extends SceneTree
## Screenshots of striking early and chaining a combo with a Core Formation bar.
##   xvfb-run -a -s "-screen 0 1400x800x24" godot --rendering-driver opengl3 --path . --resolution 1400x800 -s res://tools/battle_combo_shots.gd -- /tmp/combo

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
	var sim = H.start(self, 4243)
	H.advance(sim, 420)
	await _frames(40)
	var bs = sim.battle_sim
	await bs.open()
	await _frames(5)
	bs._preset("core")
	bs.start_fight()
	var me = bs.battle.fighters.filter(func(f): return f.control == "player")[0]
	var got := {}
	for i in 9000:
		await process_frame
		if bs.need.is_empty():
			if bs._strike_btn.visible and not got.has("strike") and me.atb > 160.0:
				got["strike"] = true
				await _frames(10)
				await _shot("1_strike_now")
			if me.atb >= 280.0 and bs._strike_btn.visible:
				bs._strike_now()
			continue
		if bs.need["need"] == "done":
			break
		if bs.need["need"] == "turn" and bs._turn.get("step", "") == "combo" and not got.has("combo"):
			got["combo"] = true
			await _frames(30)
			await _shot("2_combo")
			break
		bs._auto_answer()
	bs.close()
	quit()
