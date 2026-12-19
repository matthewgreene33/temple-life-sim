extends Node3D
## A flickering fire light with its own visible source and glow: hanging paper lantern,
## brazier, candle, hearth, or ghost fire. Lights itself at dusk and goes out at dawn
## when a DayNightCycle is in the scene (group "hd2d_night_lights"), with a small random
## delay so lamps come on one by one as if someone walked round lighting them.
##
##   var l = FlameLight.new(); l.kind = "brazier"; add_child(l)

const FLAME_SHADER := preload("res://shaders/hd2d/flame.gdshader")
const HALO_SHADER := preload("res://shaders/hd2d/glow_halo.gdshader")

const KINDS := {
	"lantern": {"colour": Color(1.0, 0.55, 0.32), "energy": 2.2, "range": 5.5, "height": 1.7, "flicker": 0.10,
		"halo": 1.3, "halo_colour": Color(1.0, 0.35, 0.18), "shadows": false, "flame": 0.0, "embers": false},
	"brazier": {"colour": Color(1.0, 0.58, 0.25), "energy": 3.2, "range": 8.0, "height": 1.15, "flicker": 0.22,
		"halo": 2.2, "halo_colour": Color(1.0, 0.5, 0.15), "shadows": true, "flame": 0.55, "embers": true},
	"hearth": {"colour": Color(1.0, 0.50, 0.20), "energy": 2.4, "range": 5.0, "height": 0.7, "flicker": 0.25,
		"halo": 1.4, "halo_colour": Color(1.0, 0.45, 0.12), "shadows": false, "flame": 0.35, "embers": true},
	"candle": {"colour": Color(1.0, 0.72, 0.42), "energy": 0.9, "range": 2.6, "height": 1.0, "flicker": 0.12,
		"halo": 0.45, "halo_colour": Color(1.0, 0.7, 0.35), "shadows": false, "flame": 0.14, "embers": false},
	"ghost_fire": {"colour": Color(0.45, 0.85, 1.0), "energy": 1.8, "range": 5.0, "height": 1.0, "flicker": 0.30,
		"halo": 1.4, "halo_colour": Color(0.4, 0.8, 1.0), "shadows": false, "flame": 0.4, "embers": false},
}

@export_enum("lantern", "brazier", "hearth", "candle", "ghost_fire") var kind := "lantern"
## Follows the day/night cycle. Off = stays as set by `lit`.
@export var auto_night := true
@export var lit := true:
	set(v):
		lit = v
		_target = 1.0 if v else 0.0
## Build the visible lantern/brazier body. Off for lights placed inside existing props.
@export var with_prop := true

var light: OmniLight3D
var _halo: MeshInstance3D
var _flame: MeshInstance3D
var _embers: GPUParticles3D
var _noise := FastNoiseLite.new()
var _t := 0.0
var _level := 1.0
var _target := 1.0
var _delay := 0.0
var _spec: Dictionary


func _ready() -> void:
	add_to_group("hd2d_night_lights")
	_spec = KINDS.get(kind, KINDS["lantern"])
	_noise.seed = randi()
	_noise.frequency = 2.2
	_t = randf() * 100.0
	_delay = randf_range(0.0, 1.0)
	var h: float = _spec["height"]

	light = OmniLight3D.new()
	light.light_color = _spec["colour"]
	light.omni_range = _spec["range"]
	light.omni_attenuation = 1.4
	light.light_energy = _spec["energy"]
	light.shadow_enabled = _spec["shadows"]
	light.light_volumetric_fog_energy = 1.5
	light.position = Vector3(0, h + 0.05, 0)
	add_child(light)

	var hm := QuadMesh.new()
	hm.size = Vector2.ONE * float(_spec["halo"])
	_halo = MeshInstance3D.new()
	_halo.mesh = hm
	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = HALO_SHADER
	halo_mat.set_shader_parameter("colour", _spec["halo_colour"])
	halo_mat.set_shader_parameter("energy", 0.9)
	_halo.material_override = halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position = Vector3(0, h, 0)
	add_child(_halo)

	var fs: float = _spec["flame"]
	if fs > 0.0:
		var fm := QuadMesh.new()
		fm.size = Vector2(fs, fs * 1.5)
		fm.center_offset = Vector3(0, fs * 0.75, 0)
		_flame = MeshInstance3D.new()
		_flame.mesh = fm
		var flame_mat := ShaderMaterial.new()
		flame_mat.shader = FLAME_SHADER
		flame_mat.set_shader_parameter("seed", randf())
		flame_mat.set_shader_parameter("pixels", clampf(fs * 24.0, 6.0, 16.0))
		if kind == "ghost_fire":
			flame_mat.set_shader_parameter("core", Color(0.85, 1.0, 1.0))
			flame_mat.set_shader_parameter("mid", Color(0.4, 0.85, 1.0))
			flame_mat.set_shader_parameter("edge", Color(0.15, 0.4, 0.9))
		_flame.material_override = flame_mat
		_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame.position = Vector3(0, h - fs * 0.45, 0)
		add_child(_flame)

	if _spec["embers"]:
		_embers = _make_embers()
		_embers.position = Vector3(0, h, 0)
		add_child(_embers)

	if with_prop:
		_build_prop(h)
	var cycle := get_tree().get_first_node_in_group("hd2d_day_night")
	if cycle and auto_night:
		lit = cycle.is_night
	_level = _target
	_apply(0.0)


func _process(delta: float) -> void:
	_t += delta
	_level = move_toward(_level, _target, delta * 1.5)
	_apply(delta)


## Called by DayNightCycle. Lamps come on at slightly different moments.
func set_night(night: bool, instant := false) -> void:
	if not auto_night:
		return
	if instant:
		lit = night
		_level = _target
		_apply(0.0)
		return
	var tw := create_tween()
	tw.tween_interval(_delay * 2.0)
	tw.tween_callback(func(): lit = night)


func _apply(_delta: float) -> void:
	var fl: float = _spec["flicker"]
	var n := _noise.get_noise_1d(_t * 6.0) * 0.6 + _noise.get_noise_1d(_t * 17.0 + 40.0) * 0.4
	var f := 1.0 + n * fl * 2.0
	light.light_energy = float(_spec["energy"]) * f * _level
	light.visible = _level > 0.01
	# Shadow-casting lights stay still: any movement makes Godot redraw their shadow maps
	# every frame, which costs far more than the flicker is worth.
	if not light.shadow_enabled:
		light.position.x = n * fl * 0.08
	(_halo.material_override as ShaderMaterial).set_shader_parameter("flicker", f * _level)
	_halo.visible = _level > 0.01
	if _flame:
		_flame.visible = _level > 0.05
		_flame.scale = Vector3.ONE * clampf(_level, 0.0, 1.0)
	if _embers:
		_embers.emitting = _level > 0.5
	if has_meta("lantern_body"):
		var body: MeshInstance3D = get_meta("lantern_body")
		var gm: StandardMaterial3D = body.get_meta("glow_material")
		gm.emission_energy_multiplier = 2.0 * f * _level


func _make_embers() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 14
	p.lifetime = 1.6
	p.randomness = 0.5
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0, 0.3, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.15
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.6, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.5, 0.15)
	m.emission_energy_multiplier = 4.0
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _build_prop(h: float) -> void:
	match kind:
		"lantern":
			# A post with a hanging red paper lantern: the lantern body glows when lit.
			_box(Vector3(0.08, h + 0.35, 0.08), Vector3(0, (h + 0.35) * 0.5, -0.25), Color(0.25, 0.14, 0.09))
			_box(Vector3(0.06, 0.06, 0.3), Vector3(0, h + 0.32, -0.12), Color(0.25, 0.14, 0.09))
			var body := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.14
			cyl.bottom_radius = 0.14
			cyl.height = 0.32
			cyl.radial_segments = 10
			body.mesh = cyl
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.78, 0.12, 0.08)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.35, 0.15)
			m.emission_energy_multiplier = 2.0
			m.roughness = 0.8
			body.material_override = m
			body.position = Vector3(0, h, 0)
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.set_meta("glow_material", m)
			add_child(body)
			set_meta("lantern_body", body)
		"brazier":
			# A bronze bowl on three legs.
			var bowl := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.34
			c.bottom_radius = 0.18
			c.height = 0.22
			c.radial_segments = 12
			bowl.mesh = c
			var bm := StandardMaterial3D.new()
			bm.albedo_color = Color(0.45, 0.30, 0.14)
			bm.metallic = 0.6
			bm.roughness = 0.45
			bowl.material_override = bm
			bowl.position = Vector3(0, h - 0.1, 0)
			add_child(bowl)
			for i in 3:
				var a := TAU * i / 3.0
				_box(Vector3(0.06, h - 0.2, 0.06), Vector3(cos(a) * 0.2, (h - 0.2) * 0.5, sin(a) * 0.2), Color(0.30, 0.20, 0.10))
		"candle":
			_box(Vector3(0.06, 0.16, 0.06), Vector3(0, h - 0.1, 0), Color(0.92, 0.88, 0.78))


func _box(size: Vector3, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	mi.material_override = m
	mi.position = pos
	add_child(mi)
