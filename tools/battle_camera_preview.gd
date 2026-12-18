extends SceneTree
## Prototype of the battle camera (docs/battle-presentation-notes.md): the live HD-2D temple
## camera flies down to the fight spot at a low angle and the fighters, rendered from their 3D
## models at that same pitch (assets/tools/battle_view_preview.py low DIR PITCH), stand in the
## scene. Saves stills of the fly-in.
##   xvfb-run godot --rendering-driver opengl3 --path . --resolution 1400x800 \
##     -s res://tools/battle_camera_preview.gd -- SPRITE_DIR OUT_DIR [pitch]

const H := preload("res://tests/lib/sim_harness.gd")

var src := "/tmp/bv/low3"
var out := "/tmp/bv/cam"
var pitch := 18.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: src = a[0]
	if a.size() > 1: out = a[1]
	if a.size() > 2: pitch = float(a[2])
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_step_anims(1.0 / 60.0)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


var _anim := []   # [{sprite, frames: [Texture2D], fps, loop}]


func _pair(file: String) -> Array:
	return [_tex(file), _tex(file.replace(".png", "_d.png"))]


func _tex(file: String) -> Texture2D:
	return ImageTexture.create_from_image(Image.load_from_file(src.path_join(file)))


## A fighter in a stance, its five frames looping like the game's guard.
func _fighter(stem: String, stance: String) -> MeshInstance3D:
	var s = _sprite("%s_%s_0.png" % [stem, stance], Vector2(32, 60), 1.0 / 32.0, false)
	var fr := []
	for f in 5:
		fr.append(_pair("%s_%s_%d.png" % [stem, stance, f]))
	_anim.append({"sprite": s, "frames": fr, "fps": 2.5, "t": 0.0})
	return s


func _strike(s: MeshInstance3D, stem: String, anim: String) -> void:
	for a in _anim:
		if a["sprite"] == s:
			a["strike"] = []
			for f in 5:
				a["strike"].append(_pair("%s_%s_%d.png" % [stem, anim, f]))
			a["st"] = 0.0


func _set_frame(mi: MeshInstance3D, pair: Array) -> void:
	mi.material_override.set_shader_parameter("color_tex", pair[0])
	mi.material_override.set_shader_parameter("depth_tex", pair[1])


func _step_anims(dt: float) -> void:
	for a in _anim:
		if not is_instance_valid(a["sprite"]):
			continue
		if a.has("strike"):
			a["st"] += dt
			var i := int(a["st"] * 8.0)
			if i < 5:
				_set_frame(a["sprite"], a["strike"][i])
				continue
			a.erase("strike")
		a["t"] += dt
		_set_frame(a["sprite"], a["frames"][int(a["t"] * a["fps"]) % a["frames"].size()])


const DepthShader = preload("res://scripts/render/depth_sprite.gdshader")


## A depth sprite: the frame and its depth image on a camera-facing quad, the model's origin
## (pivot) on the node's position. px = world units per sprite pixel.
func _sprite(file: String, pivot: Vector2, px: float, _shaded: bool) -> MeshInstance3D:
	var img := Image.load_from_file(src.path_join(file))
	var q := QuadMesh.new()
	q.size = Vector2(img.get_width(), img.get_height()) * px
	q.center_offset = Vector3(img.get_width() * 0.5 - pivot.x, pivot.y - img.get_height() * 0.5, 0.0) * px
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = DepthShader
	m.set_shader_parameter("color_tex", ImageTexture.create_from_image(img))
	m.set_shader_parameter("depth_tex", _tex(file.replace(".png", "_d.png")))
	m.set_shader_parameter("world_per_px", px)
	m.set_shader_parameter("gl_compat", RenderingServer.get_rendering_device() == null)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # the shadow pass turns the quad toward the sun: a fair silhouette
	return mi


## A spot relative to the camera: x to the camera's right, z toward the camera.
func _rel(x: float, z: float, yaw: float) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(x, 0, z)


func _run() -> void:
	var sim = H.start(self, 4242)
	H.advance(sim, 420)
	await _frames(40)
	var dv = sim.diorama_view
	for n in root.find_children("*", "CanvasLayer", true, false):
		if n != dv and n.layer > 0:
			n.visible = false
	await _frames(5)
	await _shot("0_overworld")
	# Where to film: the outdoor spot and camera side (one of four) with the most open ground
	# between the camera and the fight. A summed-area table keeps the search quick.
	var me: Vector2i = sim.mode.player.tile if sim.mode.player != null else Vector2i.ZERO
	var R := 40
	var N := 2 * R + 1
	var sat := PackedInt32Array()
	sat.resize((N + 1) * (N + 1))
	for y in N:
		var run := 0
		for x in N:
			var t := me + Vector2i(x - R, y - R)
			run += 1 if sim.map.walkable(t) and not sim.map.is_indoor_floor(t) else 0
			sat[(y + 1) * (N + 1) + x + 1] = sat[y * (N + 1) + x + 1] + run
	var box := func(x0: int, y0: int, x1: int, y1: int) -> int:   # inclusive, in local coords
		x0 = clampi(x0, 0, N - 1); y0 = clampi(y0, 0, N - 1); x1 = clampi(x1, 0, N - 1); y1 = clampi(y1, 0, N - 1)
		return sat[(y1 + 1) * (N + 1) + x1 + 1] - sat[y0 * (N + 1) + x1 + 1] - sat[(y1 + 1) * (N + 1) + x0] + sat[y0 * (N + 1) + x0]
	var best := me
	var best_yaw := 0.0
	var best_score := -1.0
	for y in range(12, N - 12):
		for x in range(12, N - 12):
			if box.call(x - 3, y - 3, x + 3, y + 3) < 49:
				continue
			# yaw 0 films from the south (+y), 90 from the east (+x), 180 north, 270 west
			var wins := {0.0: [x - 5, y - 4, x + 5, y + 11], 90.0: [x - 4, y - 5, x + 11, y + 5],
				180.0: [x - 5, y - 11, x + 5, y + 4], 270.0: [x - 11, y - 5, x + 4, y + 5]}
			for yaw in wins:
				var w: Array = wins[yaw]
				var score := float(box.call(w[0], w[1], w[2], w[3])) - Vector2(x - R, y - R).length() * 0.05
				if score > best_score:
					best_score = score
					best = me + Vector2i(x - R, y - R)
					best_yaw = yaw
	print("spot ", best, " yaw ", best_yaw, " open ", best_score)
	dv.battle_yaw = best_yaw
	var p: Vector2 = sim.map.tile_center(best)
	var focus := Vector3(p.x / 32.0, 0.0, p.y / 32.0)
	sim.camera.position = p
	await _frames(30)
	await _shot("0b_overworld_at_spot")
	dv.battle_pitch = pitch
	dv.battle_distance = 12.0
	dv.battle_hide_radius = 7.0
	var px := 1.0 / 32.0
	var placed := []
	for scene in ["beast", "duel"]:
		for n in placed:
			n.queue_free()
		placed.clear()
		if scene == "beast":
			var b = _sprite("moss_back_elder_idle_0.png", Vector2(120, 138), 1.35 * px, false)
			b.position = focus + _rel(1.7, -2.0, best_yaw)
			# the walk cycle in place, to check the feet stay on the floor through it
			var walk := []
			for f in 8:
				walk.append(_pair("moss_back_elder_move_%d.png" % f))
			_anim.append({"sprite": b, "frames": walk, "fps": 3.6, "t": 0.0})
			placed.append(b)
			var spots := [_rel(-1.9, 1.0, best_yaw), _rel(-0.8, 1.6, best_yaw), _rel(-2.6, 2.0, best_yaw)]
			var who := [["average_m_ally", "guard"], ["broad_f_ally", "fist_guard"], ["slim_m_ally", "guard"]]
			for i in 3:
				var s := _fighter(who[i][0], who[i][1])
				s.position = focus + spots[i]
				placed.append(s)
		else:
			var a := _fighter("average_m_ally", "guard")
			a.position = focus + _rel(-1.3, 1.0, best_yaw)
			var e := _fighter("slim_f_enemy", "guard")
			e.position = focus + _rel(1.3, -1.0, best_yaw)
			placed.append_array([a, e])
		for n in placed:
			dv.vp.add_child(n)
		dv.battle_focus = null
		await _frames(90)
		dv.battle_focus = focus
		await _frames(12)
		await _shot("1_%s_flying_in" % scene)
		await _frames(150)
		await _shot("2_%s_battle" % scene)
		if scene == "beast":
			for i in 36:
				await _frames(2)
				await _shot("beastclip_%02d" % i)
		if scene == "duel":
			# a strike each way, filmed for a short clip
			_strike(placed[0], "average_m_ally", "slash")
			for i in 24:
				await _frames(2)
				await _shot("clip_%02d" % i)
			_strike(placed[1], "slim_f_enemy", "thrust")
			for i in 24:
				await _frames(2)
				await _shot("clip_%02d" % (24 + i))
	quit()
