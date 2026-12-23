extends SceneTree
## Screenshots of contextual kung fu (docs/kungfu.md) in the live temple: the technique menu, an
## answer being chosen, and moments from the fight.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --path . --resolution 1600x900 -s res://tools/kungfu_shots.gd -- /tmp/shots duel,hunt5 12

const H := preload("res://tests/lib/sim_harness.gd")

var out := "/tmp"
var which: Array = ["duel", "hunt5"]
var clips := 10


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		which = Array(a[1].split(","))
	if a.size() > 2:
		clips = int(a[2])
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
	await _frames(30)
	var bs = sim.battle_sim
	await bs.open()
	for w in which:
		bs._preset(w)
		for s in bs.setup.allies + bs.setup.enemies:
			if s.kind == "disciple":
				s.realm = 2
				s.stats = {"breathing": 0.6, "body": 0.6, "fighting": 0.5, "striking": 0.55, "footwork": 0.7, "stance": 0.5}
		bs.start_fight()
		await _frames(70)
		await _shot("%s_0_start" % w)
		var seen := {}
		var n := 0
		var last := 0
		for i in 2600:
			await process_frame
			if bs.battle == null:
				break
			if not bs.need.is_empty():
				var k: String = bs.need.need
				if k == "done":
					break
				if not seen.has(k):
					seen[k] = true
					await _frames(25)
					await _shot("%s_1_%s" % [w, k])
					bs._decide.get_parent().scroll_vertical = 9999
					await _frames(4)
					await _shot("%s_1_%s_more" % [w, k])
				bs._auto_answer()
			while last < bs._ev_seen and last < bs.battle.events.size():
				var e: Dictionary = bs.battle.events[last]
				last += 1
				if n < clips and e.kind in ["trick", "answer", "splash", "slam", "topple", "exploit", "attack"] and int(seen.get(e.kind, 0)) < 3:
					seen[e.kind] = int(seen.get(e.kind, 0)) + 1
					await _frames(7)
					await _shot("%s_2_%02d_%s" % [w, n, e.kind])
					n += 1
			if n >= clips and seen.has("turn") and seen.has("react"):
				break
		bs._show_setup()
		await _frames(10)
	bs.close()
	quit()
