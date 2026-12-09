extends Node3D
## HD-2D test scene (disciple-sprites.md §12 step 1 and the §11 "turkey test"): the temple
## as a lit 3D diorama with layered, palette-swapped, normal-mapped disciples walking about,
## lanterns and braziers, bloom, tilt-shift depth of field and a running day/night cycle.
##
## Open scenes/hd2d_demo.tscn and press F6. Keys:
##   WASD / right-drag pan, wheel zoom, Q/E turn     [ / ] slower / faster time, P pause time
##   T  jump 3 hours        G  turkey test: 50 disciples at night by one lantern
##   B  bake / unbake every sprite (one draw call each)   X  palette fx: ghost / jade / ink / normal
##   F  follow a random disciple
##
## Command line (for screenshots): -- --time=1200 --zoom=6 --screenshot=res://shot.png --frames=90

const TempleMap = preload("res://scripts/temple_map.gd")
const TempleDiorama = preload("res://scripts/render/temple_diorama.gd")
const DayNightCycle = preload("res://scripts/render/day_night_cycle.gd")
const HD2DEnvironment = preload("res://scripts/render/hd2d_environment.gd")
const HD2DCamera = preload("res://scripts/render/hd2d_camera.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const FlameLight = preload("res://scripts/render/flame_light.gd")
const VIGNETTE := preload("res://shaders/hd2d/vignette.gdshader")

const FX := ["", "fx/ghost", "fx/jade_statue_possessed", "fx/ink_wash"]

@export var disciple_count := 14
@export var start_minutes := 1110.0

var map
var diorama: Node3D
var cycle: Node
var rig: Node3D
var sun: DirectionalLight3D
var env_node: WorldEnvironment
var walkers: Array = []     # {sprite, path, wait, speed}
var hud: Label
var rng := RandomNumberGenerator.new()
var _fx := 0
var _turkey: Node3D
var _args := {}
var _frames := 0


func _ready() -> void:
	rng.seed = 2024
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1]

	env_node = WorldEnvironment.new()
	env_node.environment = HD2DEnvironment.make_environment()
	add_child(env_node)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 1.5
	add_child(sun)

	map = TempleMap.new()
	diorama = TempleDiorama.new()
	add_child(diorama)
	diorama.build(map)

	cycle = DayNightCycle.new()
	cycle.sun = sun
	cycle.world_environment = env_node
	cycle.minutes = float(_args.get("time", start_minutes))
	cycle.minutes_per_second = 4.0
	add_child(cycle)

	rig = HD2DCamera.new()
	rig.position = Vector3(22, 0, 17)
	rig.bounds = Rect2(0, 0, TempleMap.W, TempleMap.H)
	add_child(rig)
	rig.make_current()

	for i in disciple_count:
		_spawn_walker(i)
	if _args.has("zoom"):
		rig.distance = float(_args["zoom"])
		rig._dist_target = rig.distance
		rig.position = walkers[0]["sprite"].position
		rig.follow = walkers[0]["sprite"]

	var layer := CanvasLayer.new()
	add_child(layer)
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = VIGNETTE
	vig.material = vm
	layer.add_child(vig)
	hud = Label.new()
	hud.position = Vector2(12, 10)
	hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	layer.add_child(hud)


func _spawn_walker(i: int) -> void:
	var s = DiscipleLook.make_sprite(DiscipleLook.random_look(1000 + i))
	var t := map.random_courtyard_tile(rng) as Vector2i
	s.position = TempleDiorama.tile_pos(t)
	add_child(s)
	if i % 2 == 0:
		s.bake()
	walkers.append({"sprite": s, "tile": t, "path": [], "wait": rng.randf_range(0.0, 3.0), "speed": rng.randf_range(1.1, 1.8)})


func _process(delta: float) -> void:
	for w in walkers:
		_step_walker(w, delta)
	hud.text = "%s  %s   time x%.0f%s\n%s parts · WASD pan · wheel zoom · Q/E turn · [ ] time · T +3h · G turkey test · B bake · X palette fx · F follow" % [
		cycle.clock_text(), "night" if cycle.is_night else "day", cycle.minutes_per_second, " (paused)" if cycle.paused else "",
		"Generated" if DiscipleLook.has_art() else "Placeholder"]
	_frames += 1
	if _args.has("screenshot") and _frames == int(_args.get("frames", "90")):
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(_args["screenshot"]))
		print("HD2D screenshot saved: ", _args["screenshot"])
		get_tree().quit()


func _step_walker(w: Dictionary, delta: float) -> void:
	var s: Node3D = w["sprite"]
	if w["path"].is_empty():
		s.play("idle")
		w["wait"] -= delta
		if w["wait"] <= 0.0:
			var goal: Vector2i = map.random_courtyard_tile(rng)
			if rng.randf() < 0.4:
				var ids: Array = map.rooms.keys()
				var def: Dictionary = map.rooms[ids[rng.randi() % ids.size()]]
				goal = def["doors"][0]
			w["path"] = map.find_path(w["tile"], goal)
			w["wait"] = rng.randf_range(1.0, 5.0)
		return
	var next: Vector2i = w["path"][0]
	var target := TempleDiorama.tile_pos(next)
	var to := target - s.position
	var step: float = w["speed"] * delta
	s.play("walk")
	if to.length() <= step:
		s.position = target
		w["tile"] = next
		w["path"].remove_at(0)
	else:
		s.face_towards(to)
		s.position += to.normalized() * step


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_BRACKETLEFT:
			cycle.minutes_per_second = maxf(1.0, cycle.minutes_per_second / 2.0)
		KEY_BRACKETRIGHT:
			cycle.minutes_per_second = minf(256.0, cycle.minutes_per_second * 2.0)
		KEY_P:
			cycle.paused = not cycle.paused
		KEY_T:
			cycle.set_time(cycle.minutes + 180.0)
		KEY_B:
			for w in walkers:
				if w["sprite"].baked:
					w["sprite"].unbake()
				else:
					w["sprite"].bake()
		KEY_X:
			_fx = (_fx + 1) % FX.size()
			for w in walkers:
				w["sprite"].set_override_palette(FX[_fx])
		KEY_F:
			rig.follow = walkers[rng.randi() % walkers.size()]["sprite"]
		KEY_G:
			_toggle_turkey()


## The "turkey test" (disciple-sprites.md §11): 50 generated disciples in rows, at night,
## lit by a single lantern. Do they read as 50 different people?
func _toggle_turkey() -> void:
	if _turkey:
		_turkey.queue_free()
		_turkey = null
		diorama.visible = true
		return
	diorama.visible = false
	cycle.set_time(0.0)
	cycle.paused = true
	_turkey = Node3D.new()
	_turkey.position = Vector3(rig.position.x - 5, 0, rig.position.z - 3)
	add_child(_turkey)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 10)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(5, 0, 2.5)
	_turkey.add_child(floor_mi)
	for i in 50:
		var s = DiscipleLook.make_sprite(DiscipleLook.random_look(5000 + i))
		s.position = Vector3((i % 10) * 1.05, 0, (i / 10) * 1.2)
		_turkey.add_child(s)
		s.bake()
	var l = FlameLight.new()
	l.kind = "lantern"
	l.auto_night = false
	l.position = Vector3(4.5, 0, 6.6)
	_turkey.add_child(l)
	l.light.omni_range = 12.0
