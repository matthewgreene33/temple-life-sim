extends Node
## What the temple's character does to play (its traits come from worldgen/temple_traits.gd).
##
##   Hot spring       people heal twice as fast while they sit in it, and nap there
##   Ruined halls     fallen-in roofs, cracked walls and rubble at the start: work for the builders
##   Cliff lookout,   people who sit there in the rain or the dark can slip; a fall in a storm
##   waterfall ledge  can kill
##   Lonely places    the cave shrine, waterfall, grove or graves are where people hide things
##                    and meet in secret (map.HIDE_SPOT, set by the layout)
##   Forest, wilds    beasts come more often; a village nearby keeps them away a little
##
## Its own random stream, seeded from the Season, so adding it doesn't change anything else
## that happens in a Season.

var sim
var map
var rng := RandomNumberGenerator.new()
var _next_check := 0.0
var falls := 0


func setup(s) -> void:
	sim = s
	map = s.map
	rng.seed = hash([int(s.season_seed), "temple features"])
	_next_check = float(s.total_minutes) + 60.0
	_ruin_the_ruins()


func has_special(id: String) -> bool:
	return map.traits.get("specials", []).has(id) and _area(id).size() > 0


## The chance a beast comes on any day after the second (main.gd).
func beast_chance() -> float:
	var c := 0.25
	match str(map.traits.get("terrain", "")):
		"forest":
			c += 0.1
		"peak", "cliff":
			c += 0.03
	match str(map.traits.get("outside", "")):
		"wilds":
			c += 0.07
		"village":
			c -= 0.07
	return clampf(c, 0.1, 0.5)


## A one-paragraph introduction to this Season's temple, for the opening of the feed.
func intro() -> String:
	if map.traits.is_empty():
		return ""
	var TT = preload("res://scripts/worldgen/temple_traits.gd")
	var s: String = TT.describe(map.traits)
	var secret: String = str(map.layout.get("secret_place", ""))
	if secret != "":
		s += " If anyone wants to meet unseen, it will be at the %s." % secret
	return s


# ---------------------------------------------------------------- ruins

## Ruined halls start the Season with their roofs fallen in, their walls cracked and rubble on
## the floor. The builders (structures.gd) mend them over the Season if there are materials.
func _ruin_the_ruins() -> void:
	var st = sim.get("structures")
	if st == null:
		return
	for id in map.rooms.keys():
		var room: Dictionary = map.rooms[id]
		if not room.get("ruined", false) or not room.has("rect"):
			continue
		if st.roofs.has(id):
			var r: Dictionary = st.roofs[id]
			r["hp"] = float(r["max"]) * rng.randf_range(0.0, 0.15)
			r["broken"] = float(r["hp"]) <= float(r["max"]) * 0.05
		var rect: Rect2i = room["rect"]
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var t := Vector2i(x, y)
				if st.parts.has(t) and str(st.parts[t]["kind"]) == "wall" and rng.randf() < 0.55:
					var p: Dictionary = st.parts[t]
					p["hp"] = float(p["max"]) * rng.randf_range(0.25, 0.6)
					p["cracked"] = true
				elif map.walkable(t) and rng.randf() < 0.12:
					st.add_debris(t, rng.randf_range(0.3, 0.7), "tile")


# ---------------------------------------------------------------- slips and falls

func _process(_delta: float) -> void:
	if sim == null or float(sim.total_minutes) < _next_check:
		return
	_next_check = float(sim.total_minutes) + 60.0
	if map.danger.is_empty():
		return
	var weather: String = str(sim.env.weather) if sim.get("env") != null else "clear"
	for d in sim.cast:
		if d.get("dead") == true or d.is_down():
			continue
		for z in map.danger:
			if (z["rect"] as Rect2i).has_point(d.tile):
				_risk(d, z, weather)
				break


func _risk(d, z: Dictionary, weather: String) -> void:
	var chance := 0.004
	if weather in ["rain", "snowstorm"]:
		chance *= 6.0
	elif weather == "wind":
		chance *= 3.0
	if sim.is_night_for(d):
		chance *= 2.0
	if str(z["kind"]) == "waterfall":
		chance *= 1.5   # always wet
	if rng.randf() >= chance:
		return
	falls += 1
	var place: String = z["name"]
	var storm: bool = weather in ["rain", "snowstorm", "wind"]
	if str(z["kind"]) == "cliff" and storm and rng.randf() < 0.25:
		sim.log_event("[b]%s slips on the wet stone of the %s and goes over the edge.[/b]" % [sim.link(d), place], true)
		d.die("fell from the %s" % place)
		return
	var part: String = ["leg_l", "leg_r", "arm_l", "arm_r"][rng.randi_range(0, 3)]
	var broke: String = d.hurt_limb(part, rng.randf_range(0.3, 0.85))
	d.wounds["bruise"] = minf(1.0, float(d.wounds["bruise"]) + 0.3)
	var how := "" if broke == "" else " (%s)" % broke
	sim.log_event("%s slips on the %s and falls hard%s." % [sim.link(d), place, how], true)


func _area(id: String) -> Dictionary:
	for a in map.areas:
		if a["id"] == id:
			return a
	return {}
