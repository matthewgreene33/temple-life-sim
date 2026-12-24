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
## Items on the ground and emotes are still flat-map only.

const TempleDiorama = preload("res://scripts/render/temple_diorama.gd")
const DayNightCycle = preload("res://scripts/render/day_night_cycle.gd")
const HD2DEnvironment = preload("res://scripts/render/hd2d_environment.gd")
const HD2DCamera = preload("res://scripts/render/hd2d_camera.gd")
const LimbCut := preload("res://scripts/render/limb_cut.gd")
const SightFade = preload("res://scripts/render/sight_fade.gd")
const BattleFighter = preload("res://scripts/battle/battle_fighter_3d.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const BeastLook = preload("res://scripts/render/beast_look.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const CustomSprite3D = preload("res://scripts/render/custom_beast_sprite_3d.gd")
const VIGNETTE := preload("res://shaders/hd2d/vignette.gdshader")

const TILE := 32.0
## Low things people stand on rather than in (temple_props.gd). Not beds: hidden to the knees, a
## sleeper reads as sitting up in bed, and there is no lying-down picture.
const STANDS_ON := {"cushion": 0.12}
## Long low bodies are drawn (from above, like the flat map) stretched along the ground, so in
## the diorama they must lie on it: stood upright, a serpent heading away rose into the sky.
const GROUND_BODIES := ["serpent", "centipede"]
## The art looks right from a camera this high or higher; lower, the body foreshortens on the
## ground like anything else would. Also limits the stretch to twice.
const FLAT_MIN_PITCH := 30.0
const FLAT_LIFT := 0.08         # just clear of the floor
## Camera distance (world units) at the flat map's zoom of 1.0. Zooming in on the map brings it closer.
const DIST_AT_ZOOM_1 := 30.0   # at the flat map's usual zoom (0.85) this shows about the same width of temple
const ROOF_FADE_SPEED := 4.0   # same feel as the flat map's roofs (roof_layer.gd)

var sim
var container: SubViewportContainer
var vp: SubViewport
var rig
var diorama
var land                  # TempleSurroundings: the mountain round the map, or null
var halls                 # TempleHalls: the curved roofs, or null if that script failed to load
var cycle
var sun: DirectionalLight3D
var people := {}          # disciple id -> {sprite, last: Vector3, look_hash}
var beast_view := {}      # the Great Beast in the temple, if any: {beast, sprite, look_hash}
var _built := false
var _roof_timer := 0.0
var _roof_open := {}
## The battle camera (docs/battle-presentation-notes.md): while a fight is shown, the camera flies
## down to the fight spot at a low angle so the fighters stand in the live temple. null = normal.
var battle_focus = null       # Vector3 on the ground, or null
var battle_pitch := 18.0
var battle_yaw := 0.0          # which side the camera looks from (0: from the south)
var battle_distance := 9.0
var battle_hide_radius := 2.5
var battle_actor_ids := {}
var sight_fade = SightFade.new()
var _fight_light: OmniLight3D      # a little light on a fight after dark, so it can be followed
var battle_beast = null
var _normal_pitch := -1.0

# The free camera (always on in the diorama): the flat map's camera still says where you look
# and how far away; these say from which side and how steeply. Middle-drag orbits and tilts,
# [ and ] turn 45 degrees, Shift+wheel tilts, Home goes back to the usual view.
const PITCH_MIN := 6.0         # nearly level: looking along the courtyard at people's faces
const PITCH_MAX := 85.0        # nearly straight down
const CAMERA_MIN_HEIGHT := 1.1
var view_yaw := 0.0            # degrees; 0 looks north from the south, like the flat map
var view_pitch := -1.0         # degrees above the ground; -1 until the rig gives its default


var beats_overlay: Control
const BEATS_HEIGHT := 1.3      # world units above the feet: just over a disciple's head


func setup(p_sim) -> void:
	sim = p_sim
	layer = 1             # over the flat world, under the UI (layer 2) and the menus
	visible = false


func toggle() -> void:
	show_view(not visible)


func show_view(on: bool) -> void:
	# The flat map is hidden behind the diorama but still ran the GPU through every tile, prop
	# and roof (about 6,500 draw calls a frame). Switch its drawing off at the renderer while the
	# diorama is up. Only the drawing: the nodes stay "visible", so clicks, the sim and anything
	# that asks is_visible_in_tree() work exactly as before. The UI lives on CanvasLayers, which
	# are drawn separately, so it stays.
	if sim is CanvasItem:
		RenderingServer.canvas_item_set_visible(sim.get_canvas_item(), not on)
	# And skip the flat map's redraws on the CPU too (see FlatView).
	FlatView.hidden = on
	# The flat map's trees and lanterns are dozens of nodes that each checked for walkers every
	# frame. Pause them outright; one added while the diorama is up returns early on FlatView.
	if is_inside_tree():
		get_tree().call_group("tall_props", "set_process", not on)
	if on and not _built:
		_build()
	visible = on
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED



# The flag is static, so it would outlive this Season: leaving a Season with the diorama up
# must not leave the next one's flat map frozen.
func _exit_tree() -> void:
	FlatView.hidden = false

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
		land = land_script.new()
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
	rig.min_distance = 2.5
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

	# The player's 一 二 三 action counter and "+3 Fed" pop-ups, over their head in this view too.
	beats_overlay = Control.new()
	beats_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	beats_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beats_overlay.draw.connect(_draw_player_beats)
	add_child(beats_overlay)


func _process(delta: float) -> void:
	if not visible or sim == null or not _built:
		return
	_sync_camera(false)
	_sync_people(delta)
	_sync_animals()
	_sync_beast()
	_sync_roofs(delta)
	_sync_sight(delta)
	_sync_fight_light()
	if beats_overlay != null:
		beats_overlay.queue_redraw()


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
	if view_pitch < 0.0:
		view_pitch = _normal_pitch
	var k2 := 1.0 if snap else clampf(get_process_delta_time() * 8.0, 0.0, 1.0)
	if absf(rig.pitch_degrees - view_pitch) > 0.01:
		rig.pitch_degrees = lerpf(rig.pitch_degrees, view_pitch, k2)
	if rig.attributes != null:
		rig.attributes.dof_blur_amount = 0.05
	rig._yaw_target = view_yaw
	rig.yaw_degrees = lerp_angle_deg(rig.yaw_degrees, view_yaw, k2)
	rig.position = Vector3(cam.position.x / TILE, 0.0, cam.position.y / TILE)
	var d := clampf(DIST_AT_ZOOM_1 / maxf(cam.zoom.x, 0.05), rig.min_distance, rig.max_distance)
	# Keep the camera at least head height off the ground: lower, the feet of the faded walls
	# in front of it would fill the view.
	d = maxf(d, CAMERA_MIN_HEIGHT / maxf(sin(deg_to_rad(rig.pitch_degrees)), 0.05))
	# Past the map's edge the mountain rises (a cliff behind some temples): lift the camera
	# over it rather than letting it sink into the hillside.
	if land != null and land.has_method("height"):
		var yaw := deg_to_rad(rig.yaw_degrees)
		var flat := cos(deg_to_rad(rig.pitch_degrees)) * d
		var cx: float = rig.position.x + sin(yaw) * flat
		var cz: float = rig.position.z + cos(yaw) * flat
		var ground: float = maxf(land.height(cx, cz), land.height(rig.position.x + sin(yaw) * flat * 0.6, rig.position.z + cos(yaw) * flat * 0.6))
		var need := ground + CAMERA_MIN_HEIGHT + 0.6
		if d * sin(deg_to_rad(rig.pitch_degrees)) < need:
			rig.pitch_degrees = clampf(rad_to_deg(asin(clampf(need / d, 0.0, 1.0))), rig.pitch_degrees, PITCH_MAX)
	rig._dist_target = d
	if snap:
		rig.distance = d
	# Blur only the far edge of the view, well past where the camera looks. Low down, the
	# ground runs off to the horizon, so the blur starts further out and comes in gently.
	if rig.attributes != null:
		var low := clampf(1.0 - (rig.pitch_degrees - PITCH_MIN) / 30.0, 0.0, 1.0)
		rig.attributes.dof_blur_far_distance = rig.distance * lerpf(1.5, 2.5, low) + low * 6.0
		rig.attributes.dof_blur_far_transition = rig.distance * lerpf(0.8, 2.0, low) + low * 10.0
	_sync_walls()


## At night the fighters were dark shapes on dark ground: a soft lamp over the fight, only then.
func _sync_fight_light() -> void:
	var dark := battle_focus != null and sun != null and sun.light_energy < 0.5
	if not dark:
		if _fight_light != null:
			_fight_light.visible = false
		return
	if _fight_light == null:
		_fight_light = OmniLight3D.new()
		_fight_light.light_color = Color(1.0, 0.88, 0.7)
		_fight_light.omni_range = 11.0
		_fight_light.omni_attenuation = 0.8
		vp.add_child(_fight_light)
	_fight_light.visible = true
	_fight_light.light_energy = 1.6 * clampf((0.5 - sun.light_energy) * 3.0, 0.0, 1.0)
	var y := deg_to_rad(battle_yaw)
	_fight_light.position = battle_focus + Vector3(sin(y) * 2.5, 3.0, cos(y) * 2.5)


## A fight on screen is never hidden by scenery (sight_fade.gd).
func _sync_sight(delta: float) -> void:
	var near := INF
	var far := -INF
	if battle_focus != null and rig != null and rig.camera != null:
		var cam: Camera3D = rig.camera
		var ahead := -cam.global_transform.basis.z
		for n in vp.get_children():
			if n.get_script() == BattleFighter and n.visible and n.out != "fled":
				var depth: float = (n.global_position - cam.global_position).dot(ahead)
				near = minf(near, depth)
				far = maxf(far, depth)
	if near == INF:
		sight_fade.restore()
		return
	var tall: Array = [halls, land, diorama.focus_node if diorama != null else null]
	for c in vp.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("temple_foliage.gd"):
			tall.append(c)
	sight_fade.update(delta, near, far, tall, [diorama], diorama.wall_material if diorama != null else null)


## Tells the walls which way the camera looks from, so the sides facing it fade.
func _sync_walls() -> void:
	if diorama == null or diorama.wall_material == null:
		return
	var y := deg_to_rad(rig.yaw_degrees)
	diorama.wall_material.set_shader_parameter("camera_back", Vector2(sin(y), cos(y)))
	# Low down, walls between the camera and the spot it looks at fade as well.
	var m: ShaderMaterial = diorama.wall_material
	if rig.pitch_degrees < 60.0 or battle_focus != null:
		var f: Vector3 = battle_focus if battle_focus != null else rig.position
		m.set_shader_parameter("focus", Vector3(f.x, 0.9, f.z))
		m.set_shader_parameter("camera_pos", rig.camera.global_position)
	else:
		m.set_shader_parameter("focus", Vector3(0, -100, 0))


## Middle-drag: sideways turns round the spot you look at, up and down tilts.
func orbit(relative: Vector2) -> void:
	view_yaw = fposmod(view_yaw - relative.x * 0.3, 360.0)
	tilt(relative.y * 0.25)


func turn(degrees: float) -> void:
	# Snap to the 45-degree steps, so a few presses always land square on the temple again.
	view_yaw = fposmod(snappedf(view_yaw + degrees, 45.0), 360.0)


func tilt(degrees: float) -> void:
	if view_pitch < 0.0:
		view_pitch = rig.pitch_degrees if rig != null else 38.0
	view_pitch = clampf(view_pitch + degrees, PITCH_MIN, PITCH_MAX)


func reset_view() -> void:
	view_yaw = 0.0
	view_pitch = _normal_pitch


## A direction on screen (x right, y down) as a direction on the ground, in flat-map axes. Panning
## and walking with the keys go this way, so W is always "away from the camera".
func screen_to_ground(v: Vector2) -> Vector2:
	if rig == null:
		return v
	var w := Basis(Vector3.UP, deg_to_rad(rig.yaw_degrees)) * Vector3(v.x, 0.0, v.y)
	return Vector2(w.x, w.z)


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
		var cut := LimbCut.of(d)
		if cut != Vector4.ZERO or s.limb_cut != Vector4.ZERO:
			s.set_limbs(cut, LimbCut.mask("%s/%s" % [DiscipleLook.ART_DIR, look["body"]]))
		var gone: bool = bool(d.get("gone")) if d.get("gone") != null else false
		s.visible = d.is_visible_in_tree() and not gone
		if not s.visible:
			continue
		var p: Vector2 = d.global_position
		var pos := Vector3(p.x / TILE, 0.0, p.y / TILE)
		if battle_focus != null and battle_actor_ids.has(id):
			s.visible = false
			continue
		var last: Vector3 = e["last"]
		if last != Vector3.INF:
			last.y = 0.0
		if last != Vector3.INF and pos.distance_to(last) > 0.002:
			s.face_towards(pos - last)
			s.play("walk")
		else:
			s.play("idle")
			var fp = d.standing_face_point() if d.has_method("standing_face_point") else null
			if fp != null:
				s.face_towards(Vector3(fp.x / TILE, 0.0, fp.y / TILE) - pos)
			elif d.get("controlled") == true and d.interaction_heading != Vector2i.ZERO:
				s.face_towards(Vector3(d.interaction_heading.x, 0.0, d.interaction_heading.y))
		e["last"] = pos
		if d.activity == "train" and str(d.get("train_kind")) == "posts" and last != Vector3.INF and pos.distance_to(last) <= 0.002:
			pos.y = 0.2   # up on a plum-blossom post
		elif last != Vector3.INF and pos.distance_to(last) <= 0.002:
			# Stood on top of the cushion they are on, not sunk into it.
			var temple = sim.get("map")
			if temple != null:
				pos.y = float(STANDS_ON.get(temple.objects.get(d.tile, ""), 0.0))
		s.position = pos
	for id in people.keys():
		if not seen.has(id):
			people[id]["sprite"].queue_free()
			people.erase(id)


func _draw_player_beats() -> void:
	var p = sim.mode.player if sim.get("mode") != null else null
	if p == null or not is_instance_valid(p) or p.get("beats") == null or rig == null or rig.camera == null:
		return
	var e: Dictionary = people.get(int(p.id), {})
	if e.is_empty() or not e["sprite"].visible:
		return
	var head: Vector3 = e["sprite"].position + Vector3(0, BEATS_HEIGHT, 0)
	if rig.camera.is_position_behind(head):
		return
	p.beats.draw(beats_overlay, rig.camera.unproject_position(head))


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
	spr.visible = b.is_visible_in_tree() and b != battle_beast
	var p: Vector2 = b.global_position
	spr.position = Vector3(p.x / TILE, 0.0, p.y / TILE)
	spr.facing = view_facing(b.facing4)
	_lay_on_ground(spr, b)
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
		s.setup(b.art_dir, CustomMonsters.draw_scale(b.base_id, float(b.scale_f)))
		beast_view = {"beast": b, "sprite": s, "look_hash": 0}
	var spr = beast_view["sprite"]
	spr.set_injuries(b.parts)
	spr.stride_rate = b.stride_rate()
	spr.visible = b.is_visible_in_tree() and b != battle_beast
	var p: Vector2 = b.global_position
	spr.position = Vector3(p.x / TILE, 0.0, p.y / TILE)
	spr.facing = view_facing(b.facing4)
	_lay_on_ground(spr, b)
	var af: Array = b.anim_frame()
	if int(af[1]) >= 0:
		spr.show_frame(af[0], int(af[1]))
	else:
		spr.play(af[0])
	spr.tint = Color(0.45, 0.45, 0.45) if b.state == "slain" else Color(1, 1, 1, 0.6 if b.look.get("translucent", false) else 1.0)


## A serpent's picture goes on the ground, turned to the camera and stretched so that from the
## camera's height it looks as drawn, with its body where the body really is.
func _lay_on_ground(spr, b) -> void:
	if rig == null:
		return
	var stretch := 1.0 / sin(deg_to_rad(maxf(rig.pitch_degrees, FLAT_MIN_PITCH)))
	if b.base_id in GROUND_BODIES:
		spr.lie_flat(rig.yaw_degrees, stretch, FLAT_LIFT)
	elif spr.has_method("stand"):
		spr.stand(rig.yaw_degrees, stretch, FLAT_LIFT)


## A roof fades away while someone is inside its building or the mouse points into it, the
## same rule the flat map's roofs follow, so you can always see who is in there.
func _sync_roofs(delta: float) -> void:
	if halls == null:
		return
	# Which roofs should be open changes slowly (people walk, the camera turns), but working it
	# out scans every person and a wide strip of tiles, so do that ten times a second and only
	# run the fade every frame.
	_roof_timer -= delta
	if _roof_timer <= 0.0:
		_roof_timer = 0.1
		_roof_open = _roofs_to_open()
	var open: Dictionary = _roof_open
	var st = sim.get("structures")
	for id in halls.roofs.keys():
		var a: float = halls.roofs[id]["alpha"]
		var target := 0.0 if open.has(id) else 1.0
		if st != null and st.roofs.has(id) and st.roofs[id]["broken"]:
			target = 0.0   # fallen in: open to the sky until someone re-tiles it
		halls.set_alpha(id, move_toward(a, target, delta * ROOF_FADE_SPEED))


## The roofs to lift: over anyone inside, the beast, the hovered hall, and between a low camera
## and what it looks at.
func _roofs_to_open() -> Dictionary:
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
	if battle_focus != null or rig.pitch_degrees < 50.0:
		# Lift every roof between a low camera and what it looks at: the fight, or the spot
		# the free camera turns round.
		var focus: Vector3 = battle_focus if battle_focus != null else rig.position
		var ft := Vector2i(int(floor(focus.x)), int(floor(focus.z)))
		var yaw := deg_to_rad(rig.yaw_degrees)
		var back := Vector2(sin(yaw), cos(yaw))      # from the focus toward the camera
		var reach := 15.0 if battle_focus != null else clampf(rig.distance * cos(deg_to_rad(rig.pitch_degrees)), 4.0, 24.0)
		var r := int(ceil(reach)) + 1
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var v := Vector2(x, y)
				var along := v.dot(back)
				if along < -4.0 or along > reach or absf(v.dot(Vector2(back.y, -back.x))) > 9.0:
					continue
				var rb: String = halls.roof_id(m.room_at(ft + Vector2i(x, y)))
				if rb != "":
					open[rb] = true
	var hovered: String = halls.roof_id(m.room_at(m.world_to_tile(screen_to_world(get_viewport().get_mouse_position()))))
	if hovered != "":
		open[hovered] = true
	return open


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


const FACING_DIRS := {"down": Vector3(0, 0, 1), "up": Vector3(0, 0, -1), "left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0)}

## A facing on the ground ("down" = south) turned into the facing seen from the camera, so a
## beast heading north shows its back to a camera looking north.
func view_facing(f: String) -> String:
	if not FACING_DIRS.has(f) or rig == null:
		return f
	var v: Vector3 = Basis(Vector3.UP, -deg_to_rad(rig.yaw_degrees)) * FACING_DIRS[f]
	if absf(v.x) > absf(v.z):
		return "right" if v.x > 0.0 else "left"
	return "down" if v.z > 0.0 else "up"


static func lerp_angle_deg(a: float, b: float, t: float) -> float:
	return rad_to_deg(lerp_angle(deg_to_rad(a), deg_to_rad(b), t))


# Reuse the flat animal's own drawing code. Only the simulation animal
# thinks, moves and owns state. Its small portrait is a passive 3D billboard.
var animal_views := {}

func _sync_animals() -> void:
	if sim.get("animals")==null:
		return
	var seen := {}
	for animal in sim.animals.all:
		var id: int = animal.get_instance_id()
		seen[id] = true
		if not animal_views.has(id):
			var view := SubViewport.new()
			view.size = Vector2i(80,48)
			view.disable_3d = true
			view.transparent_bg = true
			view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
			view.handle_input_locally = false
			vp.add_child(view)
			var pose = animal.get_script().new()
			pose.kind = animal.kind
			pose.sim = sim
			pose.coat = animal.coat
			pose.seed_off = animal.seed_off
			pose.position = Vector2(40,38)
			view.add_child(pose)
			pose.set_process(false)
			var sprite := Sprite3D.new()
			sprite.texture = view.get_texture()
			sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sprite.pixel_size = 1.0/TILE
			sprite.shaded = true
			sprite.offset = Vector2(0,14)
			vp.add_child(sprite)
			animal_views[id] = {"view":view,"pose":pose,"sprite":sprite}
		var entry: Dictionary = animal_views[id]
		var mirror = entry.pose
		mirror.pet_name = animal.pet_name
		mirror.mourning_until = animal.mourning_until
		mirror.stay_until = animal.stay_until
		mirror.scale = animal.scale
		mirror._moving = animal._moving
		mirror._t = animal._t
		mirror.queue_redraw()
		entry.sprite.position = Vector3(animal.position.x/TILE,0.04,animal.position.y/TILE)
		entry.sprite.visible = animal.is_visible_in_tree()
	for id in animal_views.keys():
		if not seen.has(id):
			animal_views[id].sprite.queue_free()
			animal_views[id].view.queue_free()
			animal_views.erase(id)
