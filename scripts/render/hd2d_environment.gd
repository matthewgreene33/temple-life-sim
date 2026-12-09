extends RefCounted
## Builds the HD-2D look's world settings: filmic tonemapping, bloom (glow) that picks up
## emissive pixels, soft fog, SSAO, volumetric haze around fires, and the tilt-shift depth
## of field that makes the temple read as a miniature diorama.
##
##   var env := HD2DEnvironment.make_environment()
##   var attrs := HD2DEnvironment.make_camera_attributes()
##   HD2DEnvironment.set_focus(attrs, camera_distance)
##
## Depth of field, SSAO and volumetric fog need the Forward+ renderer (the project default).
## The Compatibility renderer still gets the tonemap, glow and fog.

static func make_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.35, 0.52, 0.78)
	sm.sky_horizon_color = Color(0.78, 0.74, 0.68)
	sm.ground_bottom_color = Color(0.2, 0.17, 0.14)
	sm.ground_horizon_color = Color(0.6, 0.56, 0.5)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.68)
	env.ambient_light_energy = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	# Bloom: only HDR pixels (emission, fire palettes, lit lanterns) bloom.
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 2.0
	for i in 7:
		env.set_glow_level(i, 1.0 if i in [1, 2, 3, 4] else 0.0)
	env.set_glow_level(5, 0.6)

	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4

	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.62, 0.7)
	env.fog_density = 0.006
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.6

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.9, 0.9, 0.95)
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_ambient_inject = 0.15

	# A little extra punch, as in the HD-2D games.
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	return env


static func make_camera_attributes() -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = true
	a.dof_blur_near_enabled = true
	a.dof_blur_amount = 0.09
	set_focus(a, 16.0)
	return a


## Tilt-shift: a sharp band around the focus distance, blur in front and behind.
## band: half-width of the sharp band in world units.
static func set_focus(a: CameraAttributesPractical, distance: float, band := -1.0) -> void:
	if band < 0.0:
		band = maxf(2.5, distance * 0.28)
	a.dof_blur_far_distance = distance + band
	a.dof_blur_far_transition = distance * 0.6
	a.dof_blur_near_distance = maxf(0.5, distance - band)
	a.dof_blur_near_transition = maxf(0.5, distance * 0.35)
