extends SceneTree
## Screenshots of the battle's film beats: your turn's menu, the close-up on an incoming blow,
## an attack's wind-up with the letterbox down, and the impact (hit effect, bark).
##   xvfb-run -a -s "-screen 0 1400x800x24" godot --rendering-driver opengl3 --path . --resolution 1400x800 -s res://tools/battle_cine_shots.gd -- /tmp/cine duel,hunt5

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
		bs.running = false
		await _frames(150)
		bs.running = true
		var got := {}
		var want := ["turn", "react", "windup", "impact"]
		for i in 5000:
			await process_frame
			if not bs.need.is_empty():
				var k: String = bs.need["need"]
				if k == "done":
					await _frames(20)
					await _shot("%s_5_done" % w)
					break
				if k in ["turn", "react"] and not got.has(k):
					await _frames(45)
					got[k] = true
					await _shot("%s_%s" % [w, "1_turn" if k == "turn" else "2_react"])
				bs._auto_answer()
				continue
			if not bs._beat.is_empty():
				var t: float = float(bs._beat.get("t", 0.0))
				if bs._beat["phase"] == "windup" and t > 0.45 and not got.has("windup"):
					got["windup"] = true
					await _shot("%s_3_windup" % w)
			if not got.has("impact") and bs._plates.get_children().any(func(c): return c is Sprite2D):
				got["impact"] = true
				for k in 3:
					for c in bs._plates.get_children():
						if c is Sprite2D:
							print("fx ", c.position, c.scale, " f", c.frame, " vis ", c.is_visible_in_tree(), " a ", c.modulate.a, " off ", c.offset, " hf ", c.hframes, "x", c.vframes)
					await _frames(3)
					await _shot("%s_4_impact_%d" % [w, k])
			if want.all(func(x): return got.has(x)) and i > 3000:
				break
		bs._show_setup()
		await _frames(30)
	bs.close()
	quit()
