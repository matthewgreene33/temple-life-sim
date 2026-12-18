extends CanvasLayer
## The live Season seen as the lit HD-2D diorama (docs/hd2d-rendering.md): the temple built in
## 3D by TempleDiorama, the same layered monk sprites standing in it, the day/night cycle on the
## temple clock, bloom, fog and tilt-shift depth of field.
##
## Press O in a Season to switch between this view and the flat map (main.gd toggle_diorama()).
## The flat map still runs underneath: the camera, panning, zoom, follow and clicks all go
## through it, so everything else in the game keeps working.
##
## People, the temple, its lights, and fire, smoke and burnt ground (diorama_fire.gd) are shown.
## Animals, items on the ground and emotes are still flat-map only.

const TempleDiorama = preload("res://scripts/render/temple_diorama.gd")
const DayNightCycle = preload("res://scripts/render/day_night_cycle.gd")
const HD2DEnvironment = preload("res://scripts/render/hd2d_environment.gd")
const HD2DCamera = preload("res://scripts/render/hd2d_camera.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const BeastLook = preload("res://scripts/render/beast_look.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const CustomSprite3D = preload("res://scripts/render/custom_beast_sprite_3d.gd")
const VIGNETTE := preload("res://shaders/hd2d/vignette.gdshader")

const TILE := 32.0
## Camera distance (world units) at the flat map's zoom of 1.0. Zooming in on the map brings it closer.
const DIST_AT_ZOOM_1 := 30.0   # at the flat map's usual zoom (0.85) this shows about the same width of temple
const ROOF_FADE_SPEED := 4.0   # same feel as the flat map's roofs (roof_layer.gd)

var sim
var container: SubViewportContainer
var vp: SubViewport
var rig
var diorama
var halls                 # TempleHalls: the curved roofs, or null if that script failed to load
var cycle
var sun: DirectionalLight3D
var people := {}          # disciple id -> {sprite, last: Vector3, look_hash}
var beast_view := {}      # the Great Beast in the temple, if any: {beast, sprite, look_hash}
var _built := false
## The battle camera (docs/battle-presentation-notes.md): while a fight is shown, the camera flies
## down to the fight spot at a low angle so the fighters stand in the live temple. null = normal.
var battle_focus = null       # Vector3 on the ground, or null
var battle_pitch := 18.0
var battle_yaw := 0.0          # which side the camera looks from (0: from the south)
var battle_distance := 9.0
var battle_hide_radius := 2.5 # the fighters' own overworld sprites near the spot step aside
var _normal_pitch := -1.0


func setup(p_sim) -> void:
	sim = p_sim
	layer = 1             # over the flat world, under the UI (layer 2) and the menus
	visible = false


func toggle() -> void:
	show_view(not visible)


func show_view(on: bool) -> void:
	if on and not _built:
		_build()
	visible = on
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _build() -> void:
	_built = true
	container = SubViewportContainer.new()
	container.stretch = true
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.handle_input_locally = false
	# No MSAA: with it on, the depth of field blurred the whole view (seen in a test run), and the
	# pixel-art look doesn't need it.
	vp.msaa_3d = Viewport.MSAA_DISABLED
	container.add_child(vp)

	var env_node := WorldEnvironment.new()
	env_node.environment = HD2DEnvironment.make_environment()
	vp.add_child(env_node)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 1.5
	vp.add_child(sun)

	diorama = TempleDiorama.new()
	vp.add_child(diorama)
	diorama.build(sim.map, sim.get("structures"))

	# Roofs come from their own script, loaded here so a mistake in it only loses the roofs.
	var halls_script = load("res://scripts/render/temple_halls.gd")
	if halls_script != null and halls_script.can_instantiate():
		halls = halls_script.new()
		vp.add_child(halls)
		halls.build(sim.map)
	else:
		push_warning("Diorama: temple_halls.gd failed to load, showing no roofs.")
	var land_script = load("res://scripts/render/temple_surroundings.gd")
	if land_script != null and land_script.can_instantiate():
		var land = land_script.new()
		vp.add_child(land)
		land.build(sim.map)
	else:
		push_warning("Diorama: temple_surroundings.gd failed to load, showing no land past the map.")
	var plants_script = load("res://scripts/render/temple_foliage.gd")
	if plants_script != null and plants_script.can_instantiate():
		var plants = plants_script.new()
		vp.add_child(plants)
		plants.build(sim.map)
	else:
		push_warning("Diorama: temple_foliage.gd failed to load, showing no plants.")
	var fire_script = load("res://scripts/render/diorama_fire.gd")
	if fire_script != null and fire_script.can_instantiate() and sim.get("env") != null:
		var fire_layer = fire_script.new()
		vp.add_child(fire_layer)
		fire_layer.build(sim.env)
	else:
		push_warning("Diorama: diorama_fire.gd failed to load, showing no fire or smoke.")

	cycle = DayNightCycle.new()
	cycle.sun = sun
	cycle.world_environment = env_node
	cycle.clock_node = sim
	vp.add_child(cycle)

	rig = HD2DCamera.new()
	rig.controls_enabled = false
	rig.max_distance = 80.0
	vp.add_child(rig)
	rig.make_current()
	# A gentle tilt-shift: soften only what's far away. Blurring the near side as well made the
	# whole temple look out of focus at this camera height.
	# The rig sets its own focus each frame; it runs first so _sync_camera can adjust that.
	rig.process_priority = -10
	if rig.attributes != null:
		rig.attributes.dof_blur_near_enabled = false
		rig.attributes.dof_blur_amount = 0.05
	_sync_camera(true)

	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = VIGNETTE
	vig.material = vm
	add_child(vig)


func _process(delta: float) -> void:
	if not visible or sim == null or not _built:
		return
	_sync_camera(false)
	_sync_people(delta)
	_sync_beast()
	_sync_roofs(delta)


## The 3D camera looks where the flat map's camera looks, at a distance set by its zoom.
func _sync_camera(snap: bool) -> void:
	var cam: Camera2D = sim.camera
	if cam == null or rig == null:
		return
	if _normal_pitch < 0.0:
		_normal_pitch = rig.pitch_degrees
	if battle_focus != null:
		var k := 1.0 if snap else clampf(get_process_delta_time() * 2.5, 0.0, 1.0)
		rig.position = rig.position.lerp(battle_focus, k)
		rig._yaw_target = battle_yaw
		rig.yaw_degrees = lerp_angle_deg(rig.yaw_degrees, battle_yaw, k)
		rig.pitch_degrees = lerpf(rig.pitch_degrees, battle_pitch, k)
		rig._dist_target = battle_distance
		rig.distance = lerpf(rig.distance, battle_distance, k)
		if rig.attributes != null:
			rig.attributes.dof_blur_far_distance = battle_distance * 1.6
			rig.attributes.dof_blur_far_transition = battle_distance * 1.2
			rig.attributes.dof_blur_amount = 0.08
		return
	if absf(rig.pitch_degrees - _normal_pitch) > 0.01:
		rig.pitch_degrees = lerpf(rig.pitch_degrees, _normal_pitch, 1.0 if snap else clampf(get_process_delta_time() * 2.5, 0.0, 1.0))
		if rig.attributes != null:
			rig.attributes.dof_blur_amount = 0.05
	if absf(rig.yaw_degrees) > 0.01:
		rig._yaw_target = 0.0
		rig.yaw_degrees = lerp_angle_deg(rig.yaw_degrees, 0.0, 1.0 if snap else clampf(get_process_delta_time() * 2.5, 0.0, 1.0))
	rig.position = Vector3(cam.position.x / TILE, 0.0, cam.position.y / TILE)
	var d := clampf(DIST_AT_ZOOM_1 / maxf(cam.zoom.x, 0.05), rig.min_distance, rig.max_distance)
	rig._dist_target = d
	if snap:
		rig.distance = d
	# Blur only the far edge of the view, well past where the camera looks.
	if rig.attributes != null:
		rig.attributes.dof_blur_far_distance = rig.distance * 1.5
		rig.attributes.dof_blur_far_transition = rig.distance * 0.8


func _sync_people(_delta: float) -> void:
	var seen := {}
	for d in sim.cast:
		if not is_instance_valid(d):
			continue
		var id: int = int(d.id)
		seen[id] = true
		var e: Dictionary = people.get(id, {})
		var look := _look_of(d)
		var h := look.hash()
		if e.is_empty():
			var made = DiscipleLook.make_sprite(look)
			vp.add_child(made)
			e = {"sprite": made, "last": Vector3.INF, "look_hash": h}
			people[id] = e
		elif e["look_hash"] != h:
			DiscipleLook.apply(e["sprite"], look)
			e["look_hash"] = h
		var s = e["sprite"]     # LayeredSprite3D
		var gone: bool = bool(d.get("gone")) if d.get("gone") != null else false
		s.visible = d.is_visible_in_tree() and not gone
		if not s.visible:
			continue
		var p: Vector2 = d.global_position
		var pos := Vector3(p.x / TILE, 0.0, p.y / TILE)
		if battle_focus != null and pos.distance_to(battle_focus) < battle_hide_radius:
			s.visible = false
			continue
		var last: Vector3 = e["last"]
		if last != Vector3.INF and pos.distance_to(last) > 0.002:
			s.face_towards(pos - last)
			s.play("walk")
		else:
			s.play("idle")
		s.position = pos
		e["last"] = pos
	for id in people.keys():
		if not seen.has(id):
			people[id]["sprite"].queue_free()
			people.erase(id)


## The Great Beast, as the same layered sprite the flat map shows (beast_look.gd). Bodies
## without art yet don't appear here.
func _sync_beast() -> void:
	var b = null
	var combat = sim.get("combat")
	if combat != null and is_instance_valid(combat.beast):
		var cb = combat.beast
		if (cb.art_dir != "" and CustomMonsters.has_sheet(cb.art_dir)) or (cb.art_dir == "" and BeastLook.has_art(cb.base_id)):
			b = cb
	if beast_view.get("beast") != b and beast_view.has("sprite"):
		beast_view["sprite"].queue_free()
		beast_view = {}
	if b == null or b.state == "gone":
		return
	if b.art_dir != "":
		_sync_custom_beast(b)
		return
	var look := BeastLook.look_of(b)
	var h := look.hash()
	if beast_view.is_empty():
		var s = BeastLook.make_sprite(look)
		vp.add_child(s)
		beast_view = {"beast": b, "sprite": s, "look_hash": h}
	elif beast_view["look_hash"] != h:
		BeastLook.apply(beast_view["sprite"], look)
		beast_view["look_hash"] = h
	var spr = beast_view["sprite"]
	spr.visible = b.is_visible_in_tree()
	var p: Vector2 = b.global_position
	spr.position = Vector3(p.x / TILE, 0.0, p.y / TILE)
	spr.facing = b.facing4
	var af: Array = b.anim_frame()
	if int(af[1]) >= 0:
		spr.show_frame(af[0], int(af[1]))
	else:
		spr.playing = true
		spr.play(af[0])
	var tint := Color(0.45, 0.45, 0.45) if b.state == "slain" else Color(1, 1, 1, 0.6 if look["translucent"] else 1.0)
	if spr.tint != tint:
		spr.tint = tint


## A hand-made monster from the Monster Builder: its rendered frames (custom_beast_sprite_3d.gd).
func _sync_custom_beast(b) -> void:
	if beast_view.is_empty():
		var s = CustomSprite3D.new()
		vp.add_child(s)
		s.setup(b.art_dir, float(b.scale_f))
		beast_view = {"beast": b, "sprite": s, "look_hash": 0}
	var spr = beast_view["sprite"]
	spr.visible = b.is_visible_in_tree()
	var p: Vector2 = b.global_position
	spr.position = Vector3(p.x / TILE, 0.0, p.y / TILE)
	spr.facing = b.facing4
	var af: Array = b.anim_frame()
	if int(af[1]) >= 0:
		spr.show_frame(af[0], int(af[1]))
	else:
		spr.play(af[0])
	spr.tint = Color(0.45, 0.45, 0.45) if b.state == "slain" else Color(1, 1, 1, 0.6 if b.look.get("translucent", false) else 1.0)


## A roof fades away while someone is inside its building or the mouse points into it, the
## same rule the flat map's roofs follow, so you can always see who is in there.
func _sync_roofs(delta: float) -> void:
	if halls == null:
		return
	var m = sim.map
	var open := {}
	for d in sim.cast:
		if not is_instance_valid(d) or not d.is_visible_in_tree():
			continue
		if d.get("gone") == true:
			continue
		var rid: String = halls.roof_id(m.room_at(m.world_to_tile(d.global_position)))
		if rid != "":
			open[rid] = true
	var beast = sim.combat.beast
	if is_instance_valid(beast) and beast.state != "gone":
		open[halls.roof_id(m.room_at(beast.tile))] = true
	if battle_focus != null:
		# lift every roof between the low battle camera and the fight (the camera sits south)
		var ft := Vector2i(int(floor(battle_focus.x)), int(floor(battle_focus.z)))
		var yaw := deg_to_rad(rig.yaw_degrees)
		var back := Vector2(sin(yaw), cos(yaw))      # from the fight toward the camera
		for y in range(-16, 17):
			for x in range(-16, 17):
				var v := Vector2(x, y)
				var along := v.dot(back)
				if along < -4.0 or along > 15.0 or absf(v.dot(Vector2(back.y, -back.x))) > 9.0:
					continue
				var rb: String = halls.roof_id(m.room_at(ft + Vector2i(x, y)))
				if rb != "":
					open[rb] = true
	var hovered: String = halls.roof_id(m.room_at(m.world_to_tile(screen_to_world(get_viewport().get_mouse_position()))))
	if hovered != "":
		open[hovered] = true
	var st = sim.get("structures")
	for id in halls.roofs.keys():
		var a: float = halls.roofs[id]["alpha"]
		var target := 0.0 if open.has(id) else 1.0
		if st != null and st.roofs.has(id) and st.roofs[id]["broken"]:
			target = 0.0   # fallen in: open to the sky until someone re-tiles it
		halls.set_alpha(id, move_toward(a, target, delta * ROOF_FADE_SPEED))


## Same look as the flat map's sprite, so a person looks like themselves in both views.
func _look_of(d) -> Dictionary:
	var art = d.get("_art")
	if art != null and is_instance_valid(art) and art.look is Dictionary and not art.look.is_empty():
		return art.look
	return DiscipleLook.random_look(int(d.id) * 7919 + int(sim.season_seed))


## The flat-map position (pixels) under a screen point, found by casting the 3D camera's ray
## onto the ground. Clicks, Walk here and the right-click menu use this while the view is on.
func screen_to_world(screen_pos: Vector2) -> Vector2:
	if rig == null or rig.camera == null:
		return sim.get_global_mouse_position()
	var cam: Camera3D = rig.camera
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return sim.get_global_mouse_position()
	var t := -from.y / dir.y
	var hit := from + dir * t
	return Vector2(hit.x * TILE, hit.z * TILE)


static func lerp_angle_deg(a: float, b: float, t: float) -> float:
	return rad_to_deg(lerp_angle(deg_to_rad(a), deg_to_rad(b), t))
