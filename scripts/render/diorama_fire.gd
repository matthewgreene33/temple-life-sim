extends Node3D
## Fire, smoke and scorch marks from the environment sim (scripts/env/environment_sim.gd), drawn
## in the diorama view. It only reads the sim: what burns, how fire spreads and what starts it
## all stay in environment_sim.gd, so changes to the fire rules show up here on their own.
##
##   * Each burning tile gets a pixel-art flame card (the flame shader the lanterns use), sized
##     by how hard it burns. All the flames are one MultiMesh, so a burning hall is one draw
##     call, not one per tile; each flame's own seed and speed ride in its instance data.
##   * Burning tiles are grouped into 4x4 blocks, each lit by one flickering light, so a big
##     blaze doesn't add hundreds of lights.
##   * Smoke is soft grey puffs rising from the smoky tiles, darker and thicker the denser it is.
##     The puffs are GPU particles: the script only hands over where the smoke is (an emission
##     texture, five times a second) and the graphics card spawns, lifts and fades them.
##   * Burnt ground is darkened, rubble shows as broken stone.

const FLAME_SHADER := preload("res://shaders/hd2d/flame.gdshader")
const SMOKE_SHADER := preload("res://shaders/hd2d/smoke_puff.gdshader")

const UPDATE_EVERY := 0.2      # seconds between reads of the sim
const BLOCK := 4               # tiles per side of one fire light's area
const MAX_LIGHTS := 16
const SMOKE_MIN := 0.04        # lighter smoke than this isn't drawn (the flat map's cut-off is similar)
const SMOKE_MAX_PUFFS := 1500  # GPU particle budget for all the smoke on the map
const SMOKE_LIFE := 3.5        # seconds a puff lives

var env
var _t := 0.0
var _flames: MultiMeshInstance3D   # every flame on the map
var _lights := {}              # block Vector2i -> OmniLight3D
var _smoke: GPUParticles3D
var _smoke_points: Image       # emission positions (RGBF), packed at the front
var _smoke_cols: Image         # emission tint and opacity, same order
var _smoke_points_tex: ImageTexture
var _smoke_cols_tex: ImageTexture
var _scorch: MultiMeshInstance3D
var _rubble: MultiMeshInstance3D
var _scorch_count := -1
var _noise := FastNoiseLite.new()
var _clock := 0.0


func build(p_env) -> void:
	env = p_env
	_noise.frequency = 2.0
	_flames = _multimesh(_flame_mesh())
	_flames.multimesh.use_custom_data = true
	_smoke = _make_smoke()
	_scorch = _multimesh(_ground_mesh(Color(0.06, 0.045, 0.035, 0.7)))
	_rubble = _multimesh(_rubble_mesh())
	_refresh()


func _process(delta: float) -> void:
	if env == null:
		return
	_clock += delta
	_flicker()
	_t += delta
	if _t < UPDATE_EVERY:
		return
	_t = 0.0
	_refresh()


func _refresh() -> void:
	var W: int = env.W
	var H: int = env.H
	if W == 0:
		return
	var fire: PackedFloat32Array = env.fire
	var smoke: PackedFloat32Array = env.smoke

	# Flames and the lights over each block of burning tiles.
	var heat := {}                 # block -> summed fire intensity
	var centre := {}               # block -> summed position (for the light's spot)
	var fmm := _flames.multimesh
	if env._active_fire > 0 or fmm.instance_count > 0:
		var burning := PackedInt32Array()
		for i in W * H:
			if fire[i] > 0.0:
				burning.append(i)
		fmm.instance_count = burning.size()
		for k in burning.size():
			var i: int = burning[k]
			var f: float = fire[i]
			var t := Vector2i(i % W, i / W)
			var s := 0.55 + f * 0.65
			# A little jitter so a burning hall doesn't look like a grid of identical flames.
			var h := (t.x * 73856093) ^ (t.y * 19349663)
			var pos := Vector3(t.x + 0.5 + float(h % 7 - 3) * 0.05, 0.0, t.y + 0.5 + float((h >> 3) % 7 - 3) * 0.05)
			fmm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s, s, s)), pos))
			# Seed and speed from the tile, so a flame keeps its own flicker from one read to the next.
			fmm.set_instance_custom_data(k, Color(float(h & 1023) / 1023.0, 0.8 + float((h >> 10) & 255) / 255.0 * 0.45, 0, 0))
			var b := Vector2i(t.x / BLOCK, t.y / BLOCK)
			heat[b] = float(heat.get(b, 0.0)) + f
			centre[b] = (centre.get(b, Vector3.ZERO) as Vector3) + Vector3(t.x + 0.5, 0.0, t.y + 0.5) * f
	_place_lights(heat, centre)

	# Smoke: where it is now goes to the GPU, which spawns, lifts and fades the puffs.
	var n := 0
	if env._smoke_total >= 0.0005:
		for i in W * H:
			var d: float = smoke[i]
			if d < SMOKE_MIN:
				continue
			var dark := clampf(d, 0.0, 1.0)
			var col := Color(0.6, 0.58, 0.55).lerp(Color(0.13, 0.12, 0.11), dark)
			col.a = clampf(d * 0.7, 0.08, 0.8)
			var h := 0.6 + clampf(d, 0.0, 1.5) * 0.6 + float((i * 7919) % 5) * 0.08
			_smoke_points.set_pixel(n, 0, Color(i % W + 0.5, h, i / W + 0.5))
			_smoke_cols.set_pixel(n, 0, col)
			n += 1
	var pm := _smoke.process_material as ParticleProcessMaterial
	if n > 0:
		_smoke_points_tex.update(_smoke_points)
		_smoke_cols_tex.update(_smoke_cols)
		pm.emission_point_count = n
		# About one and a half puffs alive over each smoky tile, more where it's thick.
		_smoke.amount_ratio = clampf(float(n) * 1.5 / SMOKE_MAX_PUFFS, 0.0, 1.0)
		var w := wind_drift()
		pm.direction = Vector3(w.x, 1.0, w.y)
	_smoke.emitting = n > 0

	# Burnt ground and rubble change rarely: rebuild only when the count of marked tiles moves.
	# The counts use the arrays' built-in count(), so the check costs almost nothing; the tile
	# lists are only walked when it moves.
	var charred: PackedByteArray = env.charred
	var count: int = charred.count(1) + env.mat.count(env.M_RUBBLE) * 100000
	if count != _scorch_count:
		_scorch_count = count
		var rubble_tiles: Array = []
		var burnt: Array = []
		for i in W * H:
			if env.mat[i] == env.M_RUBBLE:
				rubble_tiles.append(i)
			elif charred[i] == 1:
				burnt.append(i)
		_fill_tiles(_scorch.multimesh, burnt, 0.025, W)
		_fill_tiles(_rubble.multimesh, rubble_tiles, 0.0, W)


func _place_lights(heat: Dictionary, centre: Dictionary) -> void:
	var blocks: Array = heat.keys()
	blocks.sort_custom(func(a, b): return heat[a] > heat[b])
	if blocks.size() > MAX_LIGHTS:
		blocks.resize(MAX_LIGHTS)
	var keep := {}
	for b in blocks:
		keep[b] = true
		var l: OmniLight3D = _lights.get(b)
		if l == null:
			l = OmniLight3D.new()
			l.light_color = Color(1.0, 0.55, 0.22)
			l.omni_attenuation = 1.3
			l.shadow_enabled = false
			l.light_volumetric_fog_energy = 1.5
			add_child(l)
			_lights[b] = l
		var total: float = heat[b]
		var p: Vector3 = centre[b] / maxf(total, 0.001)
		l.position = Vector3(p.x, 1.1, p.z)
		l.omni_range = clampf(4.0 + sqrt(total) * 2.5, 4.0, 14.0)
		l.set_meta("base", clampf(1.5 + total * 0.6, 1.5, 7.0))
	for b in _lights.keys():
		if not keep.has(b):
			_lights[b].queue_free()
			_lights.erase(b)


func _flicker() -> void:
	for b in _lights:
		var l: OmniLight3D = _lights[b]
		var n := _noise.get_noise_2d(_clock * 6.0, float(b.x * 31 + b.y)) * 0.6 \
			+ _noise.get_noise_2d(_clock * 17.0, float(b.y * 17 + b.x) + 40.0) * 0.4
		l.light_energy = float(l.get_meta("base", 2.0)) * (1.0 + n * 0.5)


## The flame card every burning tile shares (the lanterns' flame shader, batched).
func _flame_mesh() -> Mesh:
	var fm := QuadMesh.new()
	fm.size = Vector2(0.9, 1.35)
	fm.center_offset = Vector3(0, 0.675, 0)
	var mat := ShaderMaterial.new()
	mat.shader = FLAME_SHADER
	mat.set_shader_parameter("batched", true)
	mat.set_shader_parameter("pixels", 14.0)
	fm.material = mat
	return fm


## Which way the wind pushes the smoke (x, z), from the weather, gently.
func wind_drift() -> Vector2:
	if env.has_method("wind_vector") and env.has_method("wind"):
		var v: Vector2i = env.wind_vector()
		return Vector2(v.x, v.y) * clampf(float(env.wind()) * 0.08, 0.0, 0.6)
	return Vector2.ZERO


## The smoke: GPU particles spawned at the points the script hands over in _refresh.
func _make_smoke() -> GPUParticles3D:
	var n: int = maxi(env.W * env.H, 1)
	_smoke_points = Image.create(n, 1, false, Image.FORMAT_RGBF)
	_smoke_cols = Image.create(n, 1, false, Image.FORMAT_RGBA8)
	_smoke_points_tex = ImageTexture.create_from_image(_smoke_points)
	_smoke_cols_tex = ImageTexture.create_from_image(_smoke_cols)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = _smoke_points_tex
	pm.emission_color_texture = _smoke_cols_tex
	pm.emission_point_count = 0
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3.ZERO
	pm.damping_min = 0.02
	pm.damping_max = 0.05
	pm.scale_min = 1.3
	pm.scale_max = 2.0
	var grow := Curve.new()          # puffs swell as they rise
	grow.add_point(Vector2(0.0, 0.6))
	grow.add_point(Vector2(1.0, 1.0))
	var gt := CurveTexture.new()
	gt.curve = grow
	pm.scale_curve = gt
	var fade := Gradient.new()       # fade in, hold, fade out
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.6, Color(1, 1, 1, 0.85))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = _smoke_mesh()
	p.amount = SMOKE_MAX_PUFFS
	p.amount_ratio = 0.0
	p.lifetime = SMOKE_LIFE
	p.randomness = 0.3
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(env.W + 4, 10, env.H + 4))
	add_child(p)
	return p


func _multimesh(mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _fill_tiles(mm: MultiMesh, tiles: Array, y: float, W: int) -> void:
	mm.instance_count = tiles.size()
	for k in tiles.size():
		var i: int = tiles[k]
		mm.set_instance_transform(k, Transform3D(Basis(), Vector3(i % W + 0.5, y, i / W + 0.5)))
		mm.set_instance_color(k, Color.WHITE)


## A soft round puff that always faces the camera (shaders/hd2d/smoke_puff.gdshader: the
## standard billboard mode ignores each particle's own position).
func _smoke_mesh() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = SMOKE_SHADER
	q.material = m
	return q


## A flat dark square lying on the ground (burnt floor).
func _ground_mesh(col: Color) -> Mesh:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	p.material = m
	return p


## A few broken stones on a dusty patch, for walls that fell.
func _rubble_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rocks := [[Vector3(-0.25, 0, -0.2), 0.32], [Vector3(0.2, 0, -0.15), 0.26], [Vector3(-0.1, 0, 0.22), 0.3],
		[Vector3(0.25, 0, 0.25), 0.2], [Vector3(0.0, 0, 0.0), 0.22]]
	for r in rocks:
		var c: Vector3 = r[0]
		var s: float = r[1]
		var col := Color(0.42, 0.37, 0.33).lerp(Color(0.25, 0.2, 0.17), fposmod(c.x * 3.7 + c.z * 2.1, 1.0))
		var bm := BoxMesh.new()
		bm.size = Vector3(s, s * 0.6, s * 0.85)
		var arrays := bm.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for k in idx:
			st.set_color(col)
			st.set_normal(norms[k])
			st.add_vertex(verts[k] + c + Vector3(0, s * 0.3, 0))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	st.set_material(m)
	return st.commit()
