extends RefCounted
## The sky over the temple: a calendar of seasons and a weather state machine
## (systems-map.md §4b outdoor temperature, §16 weather events).
##
## Other systems read it through sim.outdoors.weather:
##   outdoor_temp_c(), wind(), wind_dir(), precip(), is_raining(), is_snowing(),
##   is_foggy(), visibility(), season_id(), snow_depth, wetness.
## A thunderstorm can strike the temple with lightning and calls sim.start_fire(tile, cause).

const SEASONS := [
	{"id": "spring", "name": "Spring", "base": 11.0, "swing": 5.0},
	{"id": "summer", "name": "Summer", "base": 24.0, "swing": 6.0},
	{"id": "autumn", "name": "Autumn", "base": 10.0, "swing": 5.0},
	{"id": "winter", "name": "Winter", "base": -4.0, "swing": 4.0},
]
const DAYS_PER_SEASON := 6

## Each kind of weather: temperature offset, precipitation, wind range, how long a spell lasts (hours).
const KINDS := {
	"clear": {"name": "Clear sky", "temp": 1.5, "precip": 0.0, "wind": [0.0, 0.3], "hours": [6, 20], "fog": 0.0},
	"cloudy": {"name": "Overcast", "temp": -1.0, "precip": 0.0, "wind": [0.1, 0.4], "hours": [4, 12], "fog": 0.0},
	"fog": {"name": "Mountain fog", "temp": -1.5, "precip": 0.0, "wind": [0.0, 0.1], "hours": [3, 8], "fog": 0.85},
	"drizzle": {"name": "Drizzle", "temp": -2.0, "precip": 0.3, "wind": [0.1, 0.3], "hours": [3, 10], "fog": 0.2},
	"rain": {"name": "Rain", "temp": -3.0, "precip": 0.7, "wind": [0.2, 0.5], "hours": [3, 10], "fog": 0.15},
	"storm": {"name": "Thunderstorm", "temp": -4.0, "precip": 1.0, "wind": [0.6, 1.0], "hours": [2, 5], "fog": 0.1},
	"snow": {"name": "Snowfall", "temp": -3.0, "precip": 0.6, "wind": [0.1, 0.4], "hours": [4, 12], "fog": 0.2},
	"blizzard": {"name": "Snowstorm", "temp": -9.0, "precip": 1.0, "wind": [0.7, 1.0], "hours": [3, 8], "fog": 0.5},
	"heat": {"name": "Heat wave", "temp": 8.0, "precip": 0.0, "wind": [0.0, 0.15], "hours": [10, 30], "fog": 0.0},
}

## How likely each kind is to come next, by season.
const ODDS := {
	"spring": {"clear": 3.0, "cloudy": 2.0, "fog": 1.5, "drizzle": 2.0, "rain": 2.0, "storm": 0.6},
	"summer": {"clear": 4.0, "cloudy": 1.5, "fog": 0.5, "rain": 1.5, "storm": 1.5, "heat": 1.2},
	"autumn": {"clear": 3.0, "cloudy": 2.5, "fog": 2.0, "drizzle": 1.5, "rain": 1.5, "storm": 0.3},
	"winter": {"clear": 2.5, "cloudy": 2.5, "fog": 1.0, "snow": 2.5, "blizzard": 0.7, "drizzle": 0.3},
}

const DIRS := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]
const DIR_NAMES := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

var sim
var rng := RandomNumberGenerator.new()
var start_season := 0
var kind := "clear"
var kind_until := 0.0            # total_minutes when this spell ends
var forced := false              # set by the debug key: hold this weather for a while
var wind_now := 0.1
var wind_target := 0.1
var dir_index := 2
var wetness := 0.0               # how wet the ground is, 0..1 (rain fills, sun dries)
var snow_depth := 0.0            # snow lying on the courtyard, 0..1
var fog_now := 0.0
var flash := 0.0                 # lightning flash for the screen, real seconds
var last_strike := Vector2i(-1, -1)
var _announced_season := -1


func setup(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value
	start_season = rng.randi_range(0, SEASONS.size() - 1)
	dir_index = rng.randi_range(0, DIRS.size() - 1)
	if season_id() == "winter":
		snow_depth = rng.randf_range(0.1, 0.4)
	_pick_next(true)


# ---------------------------------------------------------------- calendar

func season_index() -> int:
	return (start_season + int((sim.day() - 1) / DAYS_PER_SEASON)) % SEASONS.size()


func season_id() -> String:
	return SEASONS[season_index()]["id"]


func season_name() -> String:
	return SEASONS[season_index()]["name"]


func day_of_season() -> int:
	return (sim.day() - 1) % DAYS_PER_SEASON + 1


# ---------------------------------------------------------------- what other systems read

func outdoor_temp_c() -> float:
	var s: Dictionary = SEASONS[season_index()]
	var m: float = sim.minute_of_day()
	# Warmest at 2 p.m., coldest before dawn.
	var daily: float = cos((m - 840.0) / 1440.0 * TAU) * float(s["swing"])
	# Cloud and rain flatten the daily swing.
	if precip() > 0.0 or kind == "cloudy" or kind == "fog":
		daily *= 0.5
	return float(s["base"]) + daily + float(KINDS[kind]["temp"])


func wind() -> float:
	return wind_now


func wind_dir() -> Vector2i:
	return DIRS[dir_index]


func wind_dir_name() -> String:
	return DIR_NAMES[dir_index]


func precip() -> float:
	return float(KINDS[kind]["precip"])


func is_raining() -> bool:
	return precip() > 0.0 and not is_snowing()


func is_snowing() -> bool:
	return kind == "snow" or kind == "blizzard"


func is_storm() -> bool:
	return kind == "storm" or kind == "blizzard"


func is_foggy() -> bool:
	return fog_now > 0.4


## How far you can see outdoors, 0..1. Fog and snowstorms hide thieves and beasts.
func visibility() -> float:
	return clampf(1.0 - fog_now * 0.8 - (0.3 if kind == "blizzard" else 0.0), 0.1, 1.0)


## Outdoor fire spreads with wind and dies in rain. 1.0 is normal.
func fire_spread_mult() -> float:
	return (1.0 + wind_now * 1.5) * (1.0 - 0.8 * precip()) * (1.4 if kind == "heat" else 1.0)


## How hard the sky is hitting the buildings right now, 0..1 (wind plus rain, hail or snow).
func storm_strength() -> float:
	var s := wind_now * 0.6 + precip() * 0.4
	if not is_storm():
		s *= 0.5
	return clampf(s, 0.0, 1.0)


func kind_name() -> String:
	return KINDS[kind]["name"]


func wind_word() -> String:
	if wind_now < 0.1:
		return "still air"
	if wind_now < 0.35:
		return "light %s breeze" % wind_dir_name()
	if wind_now < 0.65:
		return "%s wind" % wind_dir_name()
	return "gale from the %s" % wind_dir_name()


func summary() -> String:
	return "%s, day %d · %s · %d°C · %s" % [season_name(), day_of_season(), kind_name(), int(round(outdoor_temp_c())), wind_word()]


## A forecast line in the house voice for the almanac notice.
func forecast() -> String:
	var next := _likely_next()
	var lines := {
		"clear": "Sky is very blue. Good day for drying the sandal.",
		"cloudy": "Cloud is sit on the mountain like a fat monk. No rain, probably.",
		"fog": "Fog is come in the morning. Please not to walk off the cliff.",
		"drizzle": "Small rain. The garden say thank you, the sandals say no.",
		"rain": "Rain is coming. Bring in the laundry and the sutra.",
		"storm": "Thunder is coming. Please not to stand under the tall tree with a sword.",
		"snow": "Snow is coming. Brooms for the courtyard, padded robe for the body.",
		"blizzard": "Big snowstorm is coming. Stay inside, close the door, count the firewood.",
		"heat": "Very hot. Water the garden two time and drink much tea.",
	}
	return lines.get(next, "The sky is keep its secret today.")


# ---------------------------------------------------------------- simulation

func step(m: float) -> void:
	if sim.total_minutes >= kind_until:
		forced = false
		_pick_next(false)
	wind_now = move_toward(wind_now, wind_target, m * 0.01)
	if rng.randf() < m * 0.0015:
		wind_target = clampf(wind_target + rng.randf_range(-0.15, 0.15), KINDS[kind]["wind"][0], KINDS[kind]["wind"][1])
	if rng.randf() < m * 0.0006:
		dir_index = (dir_index + (1 if rng.randf() < 0.5 else -1) + DIRS.size()) % DIRS.size()
	var fog_target: float = float(KINDS[kind]["fog"])
	# Valley fog likes the early morning.
	var mod: float = sim.minute_of_day()
	if mod > 240.0 and mod < 480.0 and kind in ["clear", "cloudy"] and season_id() in ["autumn", "spring"]:
		fog_target = maxf(fog_target, 0.35)
	fog_now = move_toward(fog_now, fog_target, m * 0.01)

	var t := outdoor_temp_c()
	if is_raining():
		wetness = minf(1.0, wetness + m * precip() * 0.01)
	else:
		var dry := 0.0006 + maxf(0.0, t) * 0.00012 + wind_now * 0.0006
		wetness = maxf(0.0, wetness - m * dry)
	if is_snowing() and t < 1.0:
		snow_depth = minf(1.0, snow_depth + m * precip() * 0.0025)
	elif t > 1.0:
		snow_depth = maxf(0.0, snow_depth - m * (t - 1.0) * 0.00025 - (m * 0.002 if is_raining() else 0.0))
	if kind == "storm" and rng.randf() < m * 0.004:
		_lightning()
	if kind == "storm" and rng.randf() < m * 0.01:
		flash = maxf(flash, 0.15)


func new_day() -> void:
	var si := season_index()
	if si != _announced_season:
		if _announced_season >= 0:
			var lines := {
				"spring": "[b]Spring comes to the mountain.[/b] Plum blossom, mud, and the gardener is very happy.",
				"summer": "[b]Summer arrives.[/b] Cicadas scream, the well is lower, and the robes stick to the back.",
				"autumn": "[b]Autumn begins.[/b] Leaves fall on the clean courtyard, again and again and again.",
				"winter": "[b]Winter is here.[/b] Frost on the bell, snow on the roof, everybody love the brick bed now.",
			}
			sim.log_event(lines[season_id()], true)
		_announced_season = si


## Debug nudge: jump to a chosen kind of weather and hold it for a few hours.
func force(next_kind: String) -> void:
	kind = next_kind
	forced = true
	kind_until = sim.total_minutes + 240.0
	wind_target = rng.randf_range(KINDS[kind]["wind"][0], KINDS[kind]["wind"][1])
	_announce()


func _likely_next() -> String:
	var odds: Dictionary = ODDS[season_id()]
	var best := "clear"
	var best_w := -1.0
	for k in odds.keys():
		var w: float = odds[k] * rng.randf_range(0.5, 1.5)
		if w > best_w:
			best_w = w
			best = k
	if kind_until - sim.total_minutes > 600.0:
		return kind
	return best


func _pick_next(first: bool) -> void:
	var odds: Dictionary = ODDS[season_id()]
	var total := 0.0
	for k in odds.keys():
		if k == kind and not first:
			continue
		total += float(odds[k])
	var r := rng.randf() * total
	var chosen := "clear"
	for k in odds.keys():
		if k == kind and not first:
			continue
		r -= float(odds[k])
		if r <= 0.0:
			chosen = k
			break
	# Rain falls as snow when it is cold enough, and snow turns to rain when it is warm.
	var base: float = float(SEASONS[season_index()]["base"])
	if chosen in ["rain", "drizzle"] and base < 0.0:
		chosen = "snow"
	elif chosen in ["snow", "blizzard"] and base > 6.0:
		chosen = "rain"
	var prev := kind
	kind = chosen
	var hours: Array = KINDS[kind]["hours"]
	kind_until = sim.total_minutes + rng.randf_range(float(hours[0]), float(hours[1])) * 60.0
	wind_target = rng.randf_range(KINDS[kind]["wind"][0], KINDS[kind]["wind"][1])
	if not first and prev != kind:
		_announce()


func _announce() -> void:
	var lines := {
		"clear": "The clouds break. Sun on the roof tiles.",
		"cloudy": "Grey cloud settles over the peaks.",
		"fog": "[b]Fog[/b] rolls up the valley and swallows the courtyard.",
		"drizzle": "A thin drizzle starts to fall.",
		"rain": "[b]Rain[/b] drums on the roof tiles.",
		"storm": "[b]Thunderstorm![/b] Wind slams the shutters and thunder rolls between the peaks.",
		"snow": "[b]Snow[/b] begins to fall on the temple.",
		"blizzard": "[b]Snowstorm![/b] The wind screams over the wall and the courtyard disappears in white.",
		"heat": "[b]Heat wave.[/b] The stones of the courtyard are hot enough to cook an egg.",
	}
	sim.log_event(lines.get(kind, kind_name()), true)


## Lightning looks for tall things: trees, the bell and the big hall roof.
func _lightning() -> void:
	flash = 0.6
	var map = sim.map
	var targets: Array = []
	for t in map.objects.keys():
		if map.objects[t] == "tree":
			targets.append(t)
	if map.rooms.has("buddha_hall"):
		var r: Rect2i = map.rooms["buddha_hall"]["rect"]
		targets.append(Vector2i(r.position.x + r.size.x / 2, r.position.y))
	if targets.is_empty() or rng.randf() < 0.4:
		sim.log_event("Lightning splits the sky over the peaks. The whole temple counts the seconds.", true)
		return
	var hit: Vector2i = targets[rng.randi_range(0, targets.size() - 1)]
	last_strike = hit
	var what: String = "the old tree" if map.objects.get(hit, "") == "tree" else "the roof of the %s" % map.room_name(map.room_at(hit))
	sim.log_event("[color=#ffe080][b]CRACK![/b][/color] Lightning strikes %s!" % what, true)
	var structures = sim.get("structures")
	if structures != null and map.objects.get(hit, "") != "tree" and structures.has_method("damage_roof"):
		structures.damage_roof(map.room_at(hit), 0.3)
	if sim.has_method("start_fire") and rng.randf() < 0.5 * (1.0 - 0.6 * wetness):
		sim.start_fire(hit, "lightning")
	elif not sim.has_method("start_fire"):
		sim.log_event("Smoke curls up from the scorch mark, but the rain puts it out.", true)
	for d in sim.cast:
		if absi(d.tile.x - hit.x) + absi(d.tile.y - hit.y) <= 2 and not d.down:
			d.take_hit("burn", 0.35)
			d.add_memory("Was nearly struck by lightning.", 0.7)
			sim.log_event("%s is thrown off their feet by the strike!" % sim.link(d), true)
