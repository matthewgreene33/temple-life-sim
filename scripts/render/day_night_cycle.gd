extends Node
## The day/night lighting cycle. Drives the sun/moon DirectionalLight3D, sky, ambient,
## fog and exposure from the time of day, and lights the lanterns at dusk (every node in
## group "hd2d_night_lights" gets set_night(bool)).
##
## Time is in game minutes since midnight (0..1440), the same clock as main.gd's
## total_minutes. Either run it on its own (minutes_per_second) or point clock_node at
## the simulation and it follows clock_property.

signal night_changed(is_night: bool)

## Keyframes: minute -> look. Lerped, wrapping at midnight.
const KEYS := [
	{"m": 0, "sun": Color(0.45, 0.55, 0.95), "e": 0.22, "elev": 40.0, "amb": Color(0.20, 0.25, 0.45), "ae": 0.35,
		"top": Color(0.02, 0.03, 0.08), "hor": Color(0.07, 0.08, 0.16), "fog": Color(0.10, 0.12, 0.22), "fd": 0.010, "vf": 0.010, "exp": 1.25},
	{"m": 270, "sun": Color(0.50, 0.55, 0.90), "e": 0.18, "elev": 20.0, "amb": Color(0.22, 0.24, 0.42), "ae": 0.35,
		"top": Color(0.05, 0.06, 0.16), "hor": Color(0.20, 0.16, 0.26), "fog": Color(0.22, 0.20, 0.32), "fd": 0.016, "vf": 0.018, "exp": 1.2},
	{"m": 330, "sun": Color(1.00, 0.55, 0.35), "e": 0.55, "elev": 4.0, "amb": Color(0.50, 0.40, 0.50), "ae": 0.40,
		"top": Color(0.25, 0.32, 0.55), "hor": Color(0.95, 0.60, 0.42), "fog": Color(0.75, 0.55, 0.50), "fd": 0.020, "vf": 0.022, "exp": 1.1},
	{"m": 420, "sun": Color(1.00, 0.80, 0.60), "e": 0.95, "elev": 20.0, "amb": Color(0.60, 0.58, 0.62), "ae": 0.45,
		"top": Color(0.35, 0.52, 0.80), "hor": Color(0.88, 0.78, 0.66), "fog": Color(0.80, 0.75, 0.70), "fd": 0.010, "vf": 0.010, "exp": 1.0},
	{"m": 720, "sun": Color(1.00, 0.97, 0.90), "e": 1.15, "elev": 58.0, "amb": Color(0.62, 0.66, 0.74), "ae": 0.50,
		"top": Color(0.30, 0.50, 0.85), "hor": Color(0.75, 0.80, 0.85), "fog": Color(0.75, 0.80, 0.88), "fd": 0.004, "vf": 0.003, "exp": 0.95},
	{"m": 1000, "sun": Color(1.00, 0.84, 0.58), "e": 1.0, "elev": 24.0, "amb": Color(0.64, 0.58, 0.56), "ae": 0.48,
		"top": Color(0.32, 0.46, 0.75), "hor": Color(0.92, 0.76, 0.58), "fog": Color(0.85, 0.72, 0.60), "fd": 0.006, "vf": 0.006, "exp": 1.0},
	{"m": 1090, "sun": Color(1.00, 0.48, 0.25), "e": 0.75, "elev": 6.0, "amb": Color(0.58, 0.40, 0.42), "ae": 0.42,
		"top": Color(0.28, 0.25, 0.48), "hor": Color(1.00, 0.50, 0.28), "fog": Color(0.80, 0.48, 0.40), "fd": 0.012, "vf": 0.014, "exp": 1.1},
	{"m": 1150, "sun": Color(0.55, 0.45, 0.85), "e": 0.25, "elev": 12.0, "amb": Color(0.30, 0.26, 0.48), "ae": 0.38,
		"top": Color(0.08, 0.08, 0.22), "hor": Color(0.35, 0.22, 0.38), "fog": Color(0.28, 0.22, 0.38), "fd": 0.012, "vf": 0.014, "exp": 1.2},
	{"m": 1260, "sun": Color(0.45, 0.55, 0.95), "e": 0.22, "elev": 35.0, "amb": Color(0.20, 0.25, 0.45), "ae": 0.35,
		"top": Color(0.02, 0.03, 0.08), "hor": Color(0.07, 0.08, 0.16), "fog": Color(0.10, 0.12, 0.22), "fd": 0.010, "vf": 0.010, "exp": 1.25},
]
## Lamps are lit between these minutes (dusk to dawn).
const LIGHTS_ON := 1110.0
const LIGHTS_OFF := 345.0

@export var minutes := 1080.0
@export var minutes_per_second := 2.0
@export var paused := false
@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment
@export var clock_node: Node
@export var clock_property := "total_minutes"
## Turns the sun's path, in degrees. 0 = the sun shines from the camera's side (south).
@export var sun_azimuth_offset := 0.0

var is_night := false
var _initialised := false


func _ready() -> void:
	add_to_group("hd2d_day_night")
	_update()


func _process(delta: float) -> void:
	if clock_node and clock_property in clock_node:
		minutes = fposmod(float(clock_node.get(clock_property)), 1440.0)
	elif not paused:
		minutes = fposmod(minutes + delta * minutes_per_second, 1440.0)
	_update()


func set_time(m: float) -> void:
	minutes = fposmod(m, 1440.0)
	_update()


func clock_text() -> String:
	var h := int(minutes) / 60
	var mm := int(minutes) % 60
	return "%02d:%02d" % [h, mm]


## 0 at noon .. 1 at midnight, for effects that want "how dark is it".
func darkness() -> float:
	var k := sample()
	return clampf(1.0 - (float(k["e"]) - 0.2) / 1.25, 0.0, 1.0)


func sample() -> Dictionary:
	var m := minutes
	var a: Dictionary = KEYS[KEYS.size() - 1]
	var b: Dictionary = KEYS[0]
	var am := float(a["m"]) - 1440.0
	var bm := float(b["m"])
	for i in KEYS.size():
		var k: Dictionary = KEYS[i]
		if float(k["m"]) <= m:
			a = k
			am = float(k["m"])
			b = KEYS[(i + 1) % KEYS.size()]
			bm = float(b["m"])
			if bm <= am:
				bm += 1440.0
	var t := clampf((m - am) / maxf(1.0, bm - am), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var out := {}
	for key in a.keys():
		if key == "m":
			continue
		var va = a[key]
		var vb = b[key]
		if va is Color:
			out[key] = (va as Color).lerp(vb, t)
		else:
			out[key] = lerpf(float(va), float(vb), t)
	return out


func _update() -> void:
	var k := sample()
	if sun:
		sun.light_color = k["sun"]
		sun.light_energy = k["e"]
		# Daytime the sun swings east to west; at night the moon sits high in the south.
		var day_t := clampf((minutes - 330.0) / (1110.0 - 330.0), 0.0, 1.0)
		var az: float
		if minutes >= 330.0 and minutes <= 1110.0:
			az = lerpf(-70.0, 70.0, day_t)
		else:
			var nt := fposmod(minutes - 1110.0, 1440.0) / (1440.0 - 1110.0 + 330.0)
			az = lerpf(-50.0, 50.0, nt)
		az += sun_azimuth_offset
		sun.rotation_degrees = Vector3(-float(k["elev"]), az, 0.0)
		sun.shadow_enabled = true
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		env.ambient_light_color = k["amb"]
		env.ambient_light_energy = k["ae"]
		env.fog_light_color = k["fog"]
		env.fog_density = k["fd"]
		env.volumetric_fog_density = k["vf"]
		env.volumetric_fog_albedo = (k["fog"] as Color).lerp(Color.WHITE, 0.5)
		env.tonemap_exposure = k["exp"]
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sm: ProceduralSkyMaterial = env.sky.sky_material
			sm.sky_top_color = k["top"]
			sm.sky_horizon_color = k["hor"]
			sm.ground_horizon_color = k["hor"]
	var night := minutes >= LIGHTS_ON or minutes < LIGHTS_OFF
	if night != is_night or not _initialised:
		is_night = night
		if is_inside_tree():
			get_tree().call_group("hd2d_night_lights", "set_night", night, not _initialised)
		_initialised = true
		night_changed.emit(night)
