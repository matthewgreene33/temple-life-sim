extends SceneTree
## Stills of each training station during the Elder's drill, in the lit diorama and the flat map.
##   xvfb-run godot --rendering-driver opengl3 --path . --resolution 1200x800 \
##     -s res://tools/training_station_shots.gd -- OUT_DIR [seed]

const H := preload("res://tests/lib/sim_harness.gd")
const Stations := preload("res://scripts/training_stations.gd")

var out := "/tmp/station_shots"
var seed := 99
var _focus := Vector2.ZERO
var _zoom := 2.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		seed = int(a[1])
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int, sim) -> void:
	for i in n:
		sim.camera.position = _focus
		sim.camera.zoom = Vector2(_zoom, _zoom * sim.map.OBLIQUE_Y)
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	var sim = H.start(self, seed)
	sim.mode.watch = true
	H.advance(sim, int(sim.elders.DRILL_START + 12.0 - sim.minute_of_day()))
	print("today: ", sim.elders.today_drill, " drill: ", sim.elders.drill_kind() if sim.elders.drill_active() else "none")
	# Put a few disciples to work at every station so each shot shows it in use.
	var spare: Array = sim.cast.filter(func(d): return d.activity != "train" and d.activity != "lead_drill" and not sim.elders.is_elder(d) and d.fight == null)
	for st in sim.map.training_stations:
		for s in st["spots"].slice(0, 2):
			if spare.is_empty() or sim.cast.any(func(o): return o.tile == s):
				continue
			var d = spare.pop_back()
			d._abort()
			d.tile = s
			d.position = sim.map.tile_center(s)
			d.plan = [sim.elders.station_step(d, st["kind"])]
			d._next_step()
	H.advance(sim, 1)
	sim.set_process(false)
	for n in root.find_children("*", "CanvasLayer", true, false):
		if n != sim.diorama_view and n.layer > 0:
			n.visible = false
	for st in sim.map.training_stations:
		_focus = sim.map.tile_center(st["spots"][0])
		if sim.diorama_view == null or not sim.diorama_view.visible:
			sim.toggle_diorama()
		await _frames(30, sim)
		sim.diorama_view._sync_camera(true)
		await _frames(6, sim)
		await _shot("%s_diorama" % st["kind"])
		sim.toggle_diorama()
		for n in [sim.roofs, sim.lighting, sim.mode.shroud if sim.mode != null else null]:
			if n != null:
				n.visible = false
		await _frames(6, sim)
		await _shot("%s_flat" % st["kind"])
		for n in [sim.roofs, sim.lighting]:
			if n != null:
				n.visible = true
	H.stop(sim)
	await process_frame
	quit()
