extends SceneTree
## Screenshots of an F6 practice fight from all four sides, at night, to check that no wall,
## roof, tree or hillside hides the fighters.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1280x720 -s res://tools/occlusion_shots.gd -- /tmp/shots [seed] [minutes] [preset]

const H := preload("res://tests/lib/sim_harness.gd")
const TempleMap := preload("res://scripts/temple_map.gd")

var out := "/tmp"
var seed_value := 423701
var minutes := 960
var preset := "duel"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		seed_value = int(a[1])
	if a.size() > 2:
		minutes = int(a[2])
	if a.size() > 3:
		preset = a[3]
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	var sim = H.start(self, seed_value)
	H.advance(sim, minutes)
	await _frames(20)
	var bs = sim.battle_sim
	await bs.open()
	await _frames(3)
	bs._preset(preset)
	await _frames(2)
	bs.start_fight()
	bs.running = false
	await _frames(60)
	var dv = sim.diorama_view
	var yaw0: float = dv.battle_yaw
	await _shot("occ_0")
	for k in [1, 2, 3]:
		dv.battle_yaw = yaw0 + 90.0 * k
		await _frames(45)
		await _shot("occ_%d" % k)
	# The same fighters moved to the edges of the map, filmed from outside it: the camera is
	# among the hillside there, the worst case there is.
	var spots := [Vector2(40, 3), Vector2(3, 30), Vector2(TempleMap.W - 4, 30)]
	var yaws := [180.0, 270.0, 90.0]
	for k in spots.size():
		var at := Vector3(spots[k].x, 0.0, spots[k].y)
		var i := 0
		for id in bs._nodes:
			var n = bs._nodes[id].get("f3d")
			if n != null:
				n.position = at + Basis(Vector3.UP, deg_to_rad(yaws[k])) * Vector3(-1.5 + 3.0 * i, 0, 0)
				n._home_set = false
				i += 1
		dv.battle_focus = at + Vector3(0, 0.8, 0)
		dv.battle_yaw = yaws[k]
		dv.battle_distance = 10.0
		await _frames(90)
		await _shot("occ_edge_%d" % k)
	quit()
