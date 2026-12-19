extends SceneTree
## Stills of a few temples' floors in both views: the lit diorama and the flat map, from the same
## camera, so you can check every floor type appears in both and temples differ.
##   xvfb-run godot --rendering-driver opengl3 --path . --resolution 1400x800 \
##     -s res://tools/floor_shots.gd -- OUT_DIR [seed seed ...]

const H := preload("res://tests/lib/sim_harness.gd")

var out := "/tmp/floor_shots"
var seeds: Array = [4242, 99, 7, 2024]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		seeds = Array(a.slice(1)).map(func(s): return int(s))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int, sim) -> void:
	for i in n:
		_aim(sim)
		await process_frame


var _focus := Vector2.ZERO
var _zoom := 0.55


func _aim(sim) -> void:
	sim.camera.position = _focus
	sim.camera.zoom = Vector2(_zoom, _zoom * sim.map.OBLIQUE_Y)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	for s in seeds:
		var sim = H.start(self, s)
		H.advance(sim, 240)
		sim.set_process(false)
		for n in root.find_children("*", "CanvasLayer", true, false):
			if n != sim.diorama_view and n.layer > 0:
				n.visible = false
		var m = sim.map
		print("seed %d: courtyard %s (theme %s), paths %s, rooms %s, areas %s" % [s, m.get("courtyard_floor"), m.theme, m.get("path_floor"), m.get("floors"), m.get("area_floors")])
		for view in [["wide", m.temple_center(), 0.42], ["close", m.temple_center() + Vector2(0, -160), 0.9], ["detail", m.temple_center() + Vector2(-60, -260), 2.0]]:
			_focus = view[1]
			_zoom = view[2]
			if sim.diorama_view == null or not sim.diorama_view.visible:
				sim.toggle_diorama()
			await _frames(30, sim)
			sim.diorama_view._sync_camera(true)
			await _frames(4, sim)
			await _shot("seed%d_%s_diorama" % [s, view[0]])
			sim.toggle_diorama()
			# The flat map's ground alone: no roofs, night tint or unexplored shroud over it.
			for n in [sim.roofs, sim.lighting, sim.mode.shroud if sim.mode != null else null]:
				if n != null:
					n.visible = false
			for l in root.find_children("*", "Label", true, false):
				if str(l.text).begins_with("PAUSED"):
					l.visible = false
			await _frames(6, sim)
			await _shot("seed%d_%s_flat" % [s, view[0]])
			for n in [sim.roofs, sim.lighting]:
				if n != null:
					n.visible = true
		H.stop(sim)
		await process_frame
	quit()
