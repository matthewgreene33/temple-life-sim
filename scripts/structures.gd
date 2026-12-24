extends Node2D
## The breakable temple (systems-map.md §9): every wall, paper screen, gate, piece of furniture
## and roof has a material and hit points. Fights, beasts, fire, storms and tremors wear it down,
## smashed things leave debris, and builder-minded disciples of the Hall of Works notice the
## damage and fix it on their own initiative, using materials from the woodshed stockpile.
## The player can lend a hand or post a work order from the right-click menu.
##
## Also owns the Guardian Array (guardian_array.gd), whose neglect ends the Season in Ruin.
##
## Public API for other systems (reach it as sim.structures):
##   damage_tile(t, amount, cause = "blow", by = null) -> bool   true if it broke just now
##   burn_tile(t, heat) -> bool                                  fire damage, scaled by material
##   damage_area(center, radius, amount, cause, by = null)
##   damage_roof(room_id, amount, cause = "weather")
##   tremor(strength)                                            shakes the whole temple
##   material_at(t) -> String    "wood", "paper", "tile", "stone" or ""
##   flammability(t) -> float    0 for nothing there
##   is_broken(t) -> bool, hp_frac(t) -> float, add_debris(t, amount, material)
##   signal structure_changed(tile, broken, cause)
##   repair_tile(t, amount, by = null) -> bool                   amount is a fraction of max HP
## It talks to optional systems by duck typing: sim.env.rebuild_rooms() after a wall opens or
## closes, sim.weather.storm_strength() for storms. The fire system calls burn_tile itself.

signal structure_changed(tile: Vector2i, broken: bool, cause: String)
signal debris_changed
signal roof_changed

const TempleMap = preload("res://scripts/temple_map.gd")
const GuardianArray = preload("res://scripts/guardian_array.gd")

## How each material takes damage. hp is the full health of one tile of it.
## Multipliers per cause: blow (fists, horns, techniques), fire, weather, tremor.
const MATERIALS := {
	"wood": {"name": "timber", "hp": 60.0, "blow": 1.0, "fire": 1.0, "weather": 0.15, "tremor": 0.8,
		"stock": "timber", "cost": 1, "mins": 30.0, "color": Color(0.55, 0.36, 0.20)},
	"paper": {"name": "paper", "hp": 12.0, "blow": 1.6, "fire": 2.0, "weather": 1.0, "tremor": 0.6,
		"stock": "paper", "cost": 1, "mins": 12.0, "color": Color(0.94, 0.90, 0.80)},
	"tile": {"name": "roof tile", "hp": 40.0, "blow": 0.8, "fire": 0.1, "weather": 0.6, "tremor": 1.2,
		"stock": "tiles", "cost": 2, "mins": 25.0, "color": Color(0.30, 0.36, 0.42)},
	"stone": {"name": "stone", "hp": 160.0, "blow": 0.35, "fire": 0.05, "weather": 0.05, "tremor": 1.0,
		"stock": "stone", "cost": 2, "mins": 45.0, "color": Color(0.55, 0.55, 0.52)},
}

## What each map object is made of. Objects not listed (trees, cushions, logs) don't break.
const OBJECT_PARTS := {
	"statue": ["stone", 2.0, "the holy focus"], "altar": ["wood", 1.0, "altar"], "table": ["wood", 1.0, "table"],
	"seat": ["wood", 0.6, "bench"], "bed": ["wood", 0.8, "bed and chest"], "stove": ["stone", 0.6, "stove"],
	"board": ["wood", 0.7, "notice board"], "burner": ["stone", 0.5, "incense burner"], "well": ["stone", 0.8, "well"],
}

var STORE_SPOT := Vector2i(38, 24)   # the woodshed stockpile
const START_STOCK := {"timber": 10.0, "paper": 8.0, "tiles": 16.0, "stone": 6.0, "spirit_stones": 3.0}
const DELIVERY := {"timber": 1.0, "paper": 1.0, "tiles": 1.5, "stone": 0.5, "spirit_stones": 0.34}
const RESERVE_MINUTES := 150.0

var sim
var map
var rng: RandomNumberGenerator
var array   # GuardianArray

var parts := {}        # Vector2i -> {mat, hp, max, kind, name, orig_kind, broken, cracked}
var roofs := {}        # room id -> {hp, max, broken}
var debris := {}       # Vector2i -> {amount, mat}
var stock := {}
var vandal_marks := {}    # person id -> times seen damaging the temple
var builders := {}     # disciple id -> {skill, master, repairs}
var reserved := {}     # job key -> {who, until}
var work_orders := {}  # job key -> true (the player asked for it)
var storm := {}        # fallback weather: {strength, until}
var ruined := false

var _day := -1
var _redraw := 0.0
var _storm_room_warned := {}
var _overlay: CanvasLayer
var _status_label: Label


func setup(s, m, r: RandomNumberGenerator) -> void:
	sim = s
	map = m
	rng = r
	if map.rooms.has("woodshed"):   # the stockpile sits in this temple's woodshed
		var c: Vector2i = map.rooms["woodshed"]["rect"].get_center()
		STORE_SPOT = c
		for rad in range(0, 8):
			var found := false
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if not found and absi(dx) + absi(dy) == rad and map.walkable(c + Vector2i(dx, dy)):
						STORE_SPOT = c + Vector2i(dx, dy)
						found = true
			if found:
				break
	stock = START_STOCK.duplicate()
	_build_parts()
	array = GuardianArray.new()
	array.structures = self
	array.sim = sim
	array.map = map
	array.rng = rng
	array.place_nodes()


func _ready() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 5
	add_child(_overlay)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8, 0.9))
	_status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_status_label.add_theme_constant_override("outline_size", 4)
	_status_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)   # clear of the clock and the Season panel
	_status_label.offset_left = -380
	_status_label.offset_right = 380
	_status_label.offset_top = -62
	_status_label.offset_bottom = -42
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay.add_child(_status_label)


# ---------------------------------------------------------------- building the parts list

func _build_parts() -> void:
	for y in TempleMap.H:
		for x in TempleMap.W:
			var t := Vector2i(x, y)
			var k: int = map.kind[map.idx(t)]
			if k == TempleMap.WALL:
				_add_wall_part(t)
	for t in map.objects.keys():
		var what: String = map.objects[t]
		if OBJECT_PARTS.has(what):
			var def: Array = OBJECT_PARTS[what]
			_add_part(t, def[0], float(def[1]), "furniture", def[2])
	for id in map.rooms.keys():
		if map.rooms[id].has("shared_roof"):
			continue
		var r: Rect2i = map.rooms[id]["rect"]
		var hp: float = MATERIALS["tile"]["hp"] * maxf(2.0, float(r.size.x * r.size.y) / 12.0)
		roofs[id] = {"hp": hp, "max": hp, "broken": false}


func _add_wall_part(t: Vector2i) -> void:
	var outer := t.x == 0 or t.y == 0 or t.x == TempleMap.W - 1 or t.y == TempleMap.H - 1
	var gate_dist: float = Vector2(t).distance_to(Vector2(map.GATE_INSIDE))
	if gate_dist <= 1.5 and map.room_at(t) == "courtyard" and (t.y >= map.GATE_INSIDE.y or outer):
		_add_part(t, "wood", 2.5, "gate", "Mountain Gate")
		return
	if outer:
		if t.y == TempleMap.H - 1 and (t.x == 21 or t.x == 22):
			_add_part(t, "wood", 2.5, "gate", "Mountain Gate")
		else:
			_add_part(t, "stone", 1.0, "outer", "outer wall")
		return
	var rid: String = map.room_at(t)
	var room_name: String = map.room_name(rid)
	if _is_screen_spot(t, rid):
		_add_part(t, "paper", 1.0, "screen", "paper screen of the " + room_name)
	else:
		_add_part(t, "wood", 1.0, "wall", "wall of the " + room_name)


## Paper screens: every third wall tile that faces the courtyard, never a corner or beside a door.
func _is_screen_spot(t: Vector2i, rid: String) -> bool:
	if not map.rooms.has(rid):
		return false
	var r: Rect2i = map.rooms[rid]["rect"]
	var corner := (t.x == r.position.x or t.x == r.end.x - 1) and (t.y == r.position.y or t.y == r.end.y - 1)
	if corner or (t.x + t.y) % 3 != 0:
		return false
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = t + off
		if map.in_bounds(n) and map.kind[map.idx(n)] == TempleMap.FLOOR and map.room_at(n) == rid and not r.has_point(n + off):
			return false   # a door
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = t + off
		if map.in_bounds(n) and map.room_at(n) == "courtyard" and map.walkable(n):
			return true
	return false


func _add_part(t: Vector2i, mat: String, toughness: float, kind: String, part_name: String) -> void:
	var hp: float = MATERIALS[mat]["hp"] * toughness
	parts[t] = {"mat": mat, "hp": hp, "max": hp, "kind": kind, "name": part_name,
		"orig_kind": map.kind[map.idx(t)], "broken": false, "cracked": false}


func add_node_part(t: Vector2i, node_name: String) -> void:
	map.kind[map.idx(t)] = TempleMap.SOLID
	map.astar.set_point_solid(t, true)
	_add_part(t, "stone", 1.0, "node", node_name)


# ---------------------------------------------------------------- queries

func material_at(t: Vector2i) -> String:
	if parts.has(t):
		return parts[t]["mat"]
	return ""


func flammability(t: Vector2i) -> float:
	if not parts.has(t) or parts[t]["broken"]:
		return 0.0
	return float(MATERIALS[parts[t]["mat"]]["fire"])


func is_broken(t: Vector2i) -> bool:
	return parts.has(t) and parts[t]["broken"]


func hp_frac(t: Vector2i) -> float:
	if not parts.has(t):
		return 1.0
	return float(parts[t]["hp"]) / float(parts[t]["max"])


func roof_frac(room_id: String) -> float:
	if not roofs.has(room_id):
		return 1.0
	return float(roofs[room_id]["hp"]) / float(roofs[room_id]["max"])


func debris_at(t: Vector2i) -> float:
	if debris.has(t):
		return float(debris[t]["amount"])
	return 0.0


func stock_text() -> String:
	return "timber %d, paper %d, roof tiles %d, stone %d, spirit stones %d" % [
		int(stock["timber"]), int(stock["paper"]), int(stock["tiles"]), int(stock["stone"]), int(stock["spirit_stones"])]


# ---------------------------------------------------------------- damage

func damage_tile(t: Vector2i, amount: float, cause: String = "blow", by = null) -> bool:
	if not parts.has(t) or amount <= 0.0:
		return false
	var p: Dictionary = parts[t]
	if p["broken"]:
		return false
	if by != null and cause in ["smash", "sabotage"] and sim.get("word") != null and sim.by_id.get(by.get("id")) == by:
		sim.word.saw_deed(by, "array_sabotage" if p["kind"] == "node" else "property_damage",
			("damaging the %s" if p["kind"] == "node" else "smashing the %s") % p["name"])
	var mult: float = MATERIALS[p["mat"]].get(cause, 1.0)
	var dealt: float = amount * mult
	if dealt <= 0.0:
		return false
	p["hp"] = maxf(0.0, float(p["hp"]) - dealt)
	if p["kind"] == "node":
		array.on_node_damaged(t, dealt, cause, by)
	var frac: float = float(p["hp"]) / float(p["max"])
	if p["hp"] <= 0.0 or frac < 0.5 and not p["cracked"]:
		_note_damage(p, cause, by)
	if p["hp"] <= 0.0:
		_break(t, cause, by)
		return true
	if frac < 0.5 and not p["cracked"]:
		p["cracked"] = true
		var how := _cause_text(cause, by)
		var verb := "tears" if p["mat"] == "paper" else "cracks"
		sim.log_event("The %s %s%s." % [p["name"], verb, how], true)
		_vandal_seen(t, p, by, false)
		structure_changed.emit(t, false, cause)
	if rng.randf() < 0.25:
		add_debris(_debris_spot(t), dealt / float(p["max"]) * 0.6, p["mat"])
	return false


## How it came to be damaged, for the Why Scroll.
func _note_damage(p: Dictionary, cause: String, by) -> void:
	var who := -1
	var how: String = "in a fight" if cause == "fight" else _cause_text(cause, by).strip_edges()
	if how == "":
		how = "by %s" % by.short_name() if by != null and by.has_method("short_name") else "(%s)" % cause
	if by != null and by.get("rel") != null and sim.by_id.get(by.get("id")) == by:
		who = by.id
	p["why"] = {"day": sim.day(), "time": sim.minute_of_day(), "how": how, "by": who, "then": {} if who < 0 else by.choice}


## A fight sent this piece of furniture flying and it broke where it landed. The Hall of Works
## mends it like anything else; until then the place where it stood is empty.
func wreck(t: Vector2i, landed: Vector2i, part_name: String, mat: String) -> void:
	if not map.objects.has(t):
		return
	if not parts.has(t):
		_add_part(t, mat, 0.6, "furniture", part_name)
	var p: Dictionary = parts[t]
	if p["broken"]:
		return
	p["hp"] = 0.0
	p["broken"] = true
	p["cracked"] = true
	_note_damage(p, "fight", null)
	if map.kind[map.idx(t)] == TempleMap.SOLID:
		p["opened"] = true
		map.kind[map.idx(t)] = _floor_beside(t)
		map.astar.set_point_solid(t, not map.walkable(t))
	add_debris(landed, 0.7, mat)
	sim.log_event("The %s is smashed to splinters in the fight." % part_name, true)
	structure_changed.emit(t, true, "fight")


## A fight sent this thing flying and it landed in one piece. It stands there from now on.
func shift_object(from: Vector2i, to: Vector2i) -> void:
	if not map.objects.has(from) or map.objects.has(to) or not map.walkable(to):
		return
	map.objects[to] = map.objects[from]
	map.objects.erase(from)
	map.moved.erase(to)
	map.moved[from] = to
	var kind: int = map.kind[map.idx(from)]
	map.kind[map.idx(from)] = _floor_beside(from) if kind == TempleMap.SOLID else kind
	if kind == TempleMap.SOLID:
		map.kind[map.idx(to)] = kind
	if parts.has(from):
		parts[to] = parts[from]
		parts.erase(from)
	for t in [from, to]:
		map.astar.set_point_solid(t, not map.walkable(t))
	structure_changed.emit(to, false, "moved")


## What the ground is under a solid thing: the same as beside it.
func _floor_beside(t: Vector2i) -> int:
	for off in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		if map.in_bounds(t + off) and map.kind[map.idx(t + off)] in [TempleMap.GROUND, TempleMap.FLOOR]:
			return map.kind[map.idx(t + off)]
	return TempleMap.GROUND


func burn_tile(t: Vector2i, heat: float) -> bool:
	return damage_tile(t, heat, "fire")


func damage_area(center: Vector2i, radius: int, amount: float, cause: String, by = null) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var t := center + Vector2i(dx, dy)
			if parts.has(t):
				damage_tile(t, amount * rng.randf_range(0.5, 1.0), cause, by)


func damage_roof(room_id: String, amount: float, cause: String = "weather") -> void:
	if not roofs.has(room_id) or amount <= 0.0:
		return
	var r: Dictionary = roofs[room_id]
	if r["broken"]:
		return
	var dealt: float = amount * float(MATERIALS["tile"].get(cause, 1.0))
	var before: float = float(r["hp"]) / float(r["max"])
	r["hp"] = maxf(0.0, float(r["hp"]) - dealt)
	var after: float = float(r["hp"]) / float(r["max"])
	# Falling tiles land on the floor as shards.
	if rng.randf() < 0.3:
		var spot := _random_floor_in(room_id)
		if spot.x >= 0:
			add_debris(spot, 0.3, "tile")
	if r["hp"] <= 0.0:
		r["broken"] = true
		roof_changed.emit()
		if sim.get("conversations") != null:
			sim.conversations.news.happened("roof", [], map.rooms[room_id].rect.get_center(), "", room_id)
		sim.log_event("[b]Half the roof of the %s comes down![/b] The room is open to the sky." % map.room_name(room_id), true)
		_mood_hit_room(room_id, 0.15, "Saw the roof of the %s come down." % map.room_name(room_id))
	elif before >= 0.6 and after < 0.6:
		sim.log_event("Roof tiles slide off the %s and smash in the yard." % map.room_name(room_id), true)


func _break(t: Vector2i, cause: String, by) -> void:
	var p: Dictionary = parts[t]
	p["broken"] = true
	p["cracked"] = true
	var how := _cause_text(cause, by)
	match p["kind"]:
		"wall", "outer", "gate":
			_open_tile(t, true)
			sim.log_event("[b]The %s gives way%s.[/b] There is a hole in it now." % [p["name"], how], true)
		"screen":
			_open_tile(t, true)
			sim.log_event("The %s is torn right through%s." % [p["name"], how], true)
		"node":
			sim.log_event("[b]The %s cracks apart%s![/b]" % [p["name"], how], true)
		_:
			if p["name"] == "the holy focus":
				sim.log_event("[b][color=#ff8080]%s is damaged%s![/color][/b] The whole temple gasps." % [sim.focus["name"].capitalize(), how], true)
				for d in sim.cast:
					d.mood = maxf(-1.0, d.mood - 0.3)
			else:
				sim.log_event("The %s is smashed to splinters%s." % [p["name"], how], true)
	add_debris(_debris_spot(t), 0.9, p["mat"])
	for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if rng.randf() < 0.5:
			add_debris(t + n, 0.4, p["mat"])
	if cause == "blow":
		_vandal_seen(t, p, by, true)
	structure_changed.emit(t, true, cause)


## Somebody smashing the temple is not ignored. Witnesses are upset and the one who cares most
## goes to an Elder, who summons the culprit. Damage nobody saw leaves the Master of Works asking.
func _vandal_seen(t: Vector2i, p: Dictionary, by, broke: bool) -> void:
	if by != null and by.get("rel") == null:
		return   # a beast or the weather: nobody to blame
	if by == null:
		if broke and p["kind"] != "node":
			var mw = master_of_works()
			if mw != null:
				mw.say("Who did this? This was a good %s." % p["name"].trim_prefix("the "))
				_mood_hit_room(map.room_at(t), 0.05, "Someone smashed the %s and nobody owns up." % p["name"])
		return
	if sim.combat.beast_active() or by.get("fight") != null:
		return   # in the middle of a fight, nobody stops to keep score
	var witnesses: Array = []
	for d in sim.cast:
		if d != by and not d.asleep and not d.is_down() and not d.gone and not d.dead and absi(d.tile.x - t.x) + absi(d.tile.y - t.y) <= 7:
			witnesses.append(d)
	if witnesses.is_empty():
		return
	var reporter = null
	var best := -1.0
	for d in witnesses:
		d.add_memory("Saw %s %s the %s." % [by.short_name(), "smash" if broke else "damage", p["name"]], 0.5 if broke else 0.3)
		d.mood = maxf(-1.0, d.mood - 0.05)
		d.add_grudge(by, 0.08 if broke else 0.04, "damaged the temple")
		var care: float = d.tv("piety") * 0.4 + d.tv("diligence") * 0.3 + d.tv("honesty") * 0.3 - float(d.rel_to(by.id)["affection"]) * 0.5
		if d.role in ["elder", "prior"] or is_builder(d):
			care += 0.3
		if care > best:
			best = care
			reporter = d
	reporter.say("Hey! Stop that! That is the temple!" if broke else "Careful! You are cracking the %s!" % p["name"].trim_prefix("the "))
	by.face -= 0.05
	for d in witnesses:
		if d != reporter and d.tv("courage") > 0.5 and rng.randf() < 0.5:
			d.say(["Are you mad?!", "Stop! Somebody get the Elders!", "That was the temple!"][rng.randi_range(0, 2)])
	# Breaking the temple, seen: expulsion. Cracking it: a summons, and they will remember.
	vandal_marks[by.id] = int(vandal_marks.get(by.id, 0)) + 1
	if sim.get("word") != null and sim.by_id.get(by.id) == by:
		# The news has to walk to an Elder; whoever saw it may run (word.gd), and can be stopped.
		for d in witnesses:
			if sim.word.can_see(d, by):
				sim.word.witness(d, by, "wrecking" if broke else "property_damage", "%s the %s" % ["smashing" if broke else "damaging", p["name"]])
		return
	if broke and sim.get("law") != null and sim.law.has_method("expel_for"):
		sim.log_event("%s saw %s smash the %s and runs for the Elders." % [sim.link(reporter), sim.link(by), p["name"]], true)
		var judge = sim.law.get("judge")
		sim.law.expel_for(by, "smashed the %s" % p["name"], judge if judge != null and judge != by else null)
	elif best > 0.35 and sim.get("elders") != null and (vandal_marks[by.id] >= 2 or reporter.role in ["elder", "prior"]):
		sim.elders.summon(by, "kept damaging the %s" % p["name"], 0.3)


func _cause_text(cause: String, by) -> String:
	var who := ""
	if by != null and by.has_method("short_name"):
		who = by.short_name()
	match cause:
		"fire":
			return " in the fire"
		"weather":
			return " in the storm"
		"tremor":
			return " as the ground shakes"
		"blow":
			if who != "":
				return " under a blow from %s" % who
	return ""


## Walls and screens become passable when broken, and solid again when rebuilt.
func _open_tile(t: Vector2i, open: bool) -> void:
	var i: int = map.idx(t)
	if open:
		map.kind[i] = TempleMap.FLOOR
		map.astar.set_point_solid(t, false)
	else:
		map.kind[i] = parts[t]["orig_kind"]
		map.astar.set_point_solid(t, not map.walkable(t))
	var env = sim.get("env")
	if env != null and env.has_method("rebuild_rooms"):
		env.rebuild_rooms()


func _debris_spot(t: Vector2i) -> Vector2i:
	if map.walkable(t):
		return t
	var opts: Array = []
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if map.walkable(t + off):
			opts.append(t + off)
	if opts.is_empty():
		return t
	return opts[rng.randi_range(0, opts.size() - 1)]


func add_debris(t: Vector2i, amount: float, mat: String) -> void:
	if not map.in_bounds(t) or not map.walkable(t) or amount <= 0.0:
		return
	var d: Dictionary = debris.get(t, {"amount": 0.0, "mat": mat})
	d["amount"] = minf(1.0, float(d["amount"]) + amount)
	d["mat"] = mat
	debris[t] = d
	debris_changed.emit()
	# Rubble is dusty: it powders the floor it lands on.
	if map.is_indoor_floor(t):
		var i: int = map.idx(t)
		map.dust[i] = minf(1.0, map.dust[i] + amount * 0.3)


func _random_floor_in(room_id: String) -> Vector2i:
	if not map.rooms.has(room_id):
		return Vector2i(-1, -1)
	var r: Rect2i = map.rooms[room_id]["rect"]
	for _i in 20:
		var t := Vector2i(rng.randi_range(r.position.x + 1, r.end.x - 2), rng.randi_range(r.position.y + 1, r.end.y - 2))
		if map.walkable(t):
			return t
	return Vector2i(-1, -1)


func _mood_hit_room(room_id: String, amount: float, memory: String) -> void:
	for d in sim.cast:
		if map.room_at(d.tile) == room_id:
			d.mood = maxf(-1.0, d.mood - amount)
			d.add_memory(memory, 0.5)


## The ground shakes: random walls, roofs, furniture and Array nodes all take a knock.
func tremor(strength: float) -> void:
	var keys: Array = parts.keys()
	var hits := int(6.0 + 30.0 * strength)
	for _i in hits:
		var t: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
		damage_tile(t, rng.randf_range(4.0, 14.0) * strength, "tremor")
	for id in roofs.keys():
		if rng.randf() < 0.6:
			damage_roof(id, rng.randf_range(2.0, 10.0) * strength, "tremor")
	for d in sim.cast:
		if not d.asleep:
			d.mood = maxf(-1.0, d.mood - 0.05 * strength)


# ---------------------------------------------------------------- the clock

func _process(delta: float) -> void:
	if sim == null:
		return
	if ruined:
		if sim.speed_index != 0:
			sim.set_speed(0)
		return
	_redraw -= delta
	if _redraw <= 0.0:
		_redraw = 0.25
		queue_redraw()
		_status_label.text = "Guardian Array %d%%  ·  Stockpile: %s" % [int(array.strength() * 100.0), stock_text()]


## Called by main._sim_step after combat. Runs whole minutes.
func step(_m: float) -> void:
	if ruined:
		return
	_minute()   # main.gd steps the sim in whole game minutes


func _minute() -> void:
	if sim.day_started != _day:   # follows the sim's 4 a.m. rollover
		_day = sim.day_started
		_new_day()
	_combat_damage()
	_beast_damage()
	_weather_damage()
	array.minute()
	for k in reserved.keys():
		if float(reserved[k]["until"]) < sim.total_minutes:
			reserved.erase(k)


func _new_day() -> void:
	if builders.is_empty():
		_choose_builders()
	if _day > 1:
		for k in DELIVERY.keys():
			stock[k] = float(stock[k]) + float(DELIVERY[k])
		sim.log_event("Porters climb up from the village with timber, paper, roof tiles and stone for the woodshed.", true)
	# Fallback storms, only when there is no weather system.
	if sim.get("weather") == null and _day > 1 and rng.randf() < 0.2:
		var start: float = (_day - 1) * 1440.0 + rng.randf_range(300.0, 1300.0)
		storm = {"start": start, "until": start + rng.randf_range(60.0, 200.0), "strength": rng.randf_range(0.3, 1.0), "announced": false}
	array.new_day()


## The Hall of Works: the most diligent, handiest people volunteer. The best is Master of Works.
func _choose_builders() -> void:
	var ranked: Array = []
	for d in sim.cast:
		if d.role == "prior" or d.role == "cook":
			continue
		var knack := fposmod(sin(float(d.id) * 91.7 + float(sim.season_seed)) * 4375.85, 1.0)
		var score: float = 0.5 * d.tv("diligence") + 0.2 * d.tv("kindness") + 0.3 * knack
		ranked.append([score, d])
	ranked.sort_custom(func(a, b): return a[0] > b[0])
	var n := mini(3, ranked.size())
	for i in n:
		var d = ranked[i][1]
		builders[d.id] = {"skill": clampf(0.35 + ranked[i][0] * 0.6, 0.3, 0.95), "master": i == 0, "repairs": 0}
		if d.hall == "No hall" or d.hall == "":
			d.hall = "Hall of Works" + (" (Master of Works)" if i == 0 else "")
	if n > 0:
		var master = ranked[0][1]
		sim.log_event("%s is named Master of Works, and keeps the Guardian Array." % sim.link(master), true)


func master_of_works():
	for id in builders.keys():
		if builders[id]["master"] and sim.by_id.has(id):
			return sim.by_id[id]
	return null


# ---------------------------------------------------------------- damage sources

## Fights wreck rooms: a missed kick goes through a screen, a thrown body cracks a bench.
func _combat_damage() -> void:
	if sim.combat == null:
		return
	for f in sim.combat.fights:
		var chance := 0.06 if f["kind"] == "spar" else 0.22
		for who in [f["a"], f["b"]]:
			if rng.randf() >= chance:
				continue
			var t := _part_near(who.tile, 2)
			if t.x < 0:
				continue
			var power: float = 4.0 + 10.0 * who.combat_skill()
			if who.blade != null:
				power *= 1.4
			damage_tile(t, power * rng.randf_range(0.6, 1.3), "blow", who)


## Find the narrowest breach needed along the line across a step. An even
## width can straddle either edge of the path tile. Prefer the clearer side.
func _blocking_parts(at: Vector2i, across: Vector2i, width: int, start: int) -> Array[Vector2i]:
	var blocked: Array[Vector2i] = []
	for offset in range(start, start + width):
		var t := at + across * offset
		# Only physical, destructible obstacles can hold up a step. Never
		# wait for an off-map tile, mountain or a decorative floor object.
		if parts.has(t) and not parts[t]["broken"] and parts[t]["orig_kind"] in [TempleMap.WALL, TempleMap.SOLID]:
			blocked.append(t)
	return blocked


func clear_for_beast(beast, at: Vector2i, across: Vector2i, size: Vector2, room: String) -> bool:
	var width := maxi(1, ceili(size.x))
	var start := -floori(width * 0.5)
	var blocked := _blocking_parts(at, across, width, start)
	if width % 2 == 0:
		var other := _blocking_parts(at, across, width, start + 1)
		# On a tie, widen both jambs of a double door evenly.
		var toward_open: bool = map.walkable(at + across) and not map.walkable(at - across)
		if other.size() < blocked.size() or (other.size() == blocked.size() and toward_open):
			blocked = other
	var power: float = 30.0 * beast.scale_f
	for t in blocked:
		damage_tile(t, power, "blow", beast)
	var roof := str(map.rooms[room].get("shared_roof", room))
	var too_tall: bool = size.y > TempleMap.WALL_HEIGHT and roofs.has(roof) and not roofs[roof]["broken"]
	if too_tall:
		damage_roof(roof, power * 3.0, "blow")
	return blocked.is_empty() and not too_tall


## A beast smashes what it passes. Flame beasts set things smouldering, horned ones gore walls.
func _beast_damage() -> void:
	if sim.combat == null or not sim.combat.beast_active():
		return
	var b = sim.combat.beast
	var power: float = 6.0 + 4.0 * float(b.abilities.size() + b.aspect_ids.size())
	if b.parts.any(func(p): return p["kind"] == "horn"):   # horned beasts gore walls
		power *= 1.5
	for off in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var t: Vector2i = b.tile + off
		if parts.has(t) and rng.randf() < 0.35:
			damage_tile(t, power * rng.randf_range(0.5, 1.2), "blow", b)
			if b.has_ability("burning_steps"):
				damage_tile(t, power * 0.5, "fire", b)
	if rng.randf() < 0.1:
		add_debris(b.tile, 0.15, "stone")
	var rid: String = map.room_at(b.tile)
	if roofs.has(rid) and rng.randf() < 0.05:
		damage_roof(rid, power, "blow")


func storm_strength() -> float:
	var w = sim.get("weather")
	if w != null and w.has_method("storm_strength"):
		return float(w.storm_strength())
	if storm.is_empty():
		return 0.0
	var now: float = sim.total_minutes
	if now < float(storm["start"]):
		return 0.0
	if now > float(storm["until"]):
		sim.log_event("The storm blows itself out over the mountain.", true)
		storm = {}
		_storm_room_warned.clear()
		return 0.0
	if not storm["announced"]:
		storm["announced"] = true
		sim.log_event("[b]A storm comes over the ridge.[/b] Wind rattles the paper screens.", true)
	return float(storm["strength"])


func _weather_damage() -> void:
	var s := storm_strength()
	if s <= 0.05:
		return
	for id in roofs.keys():
		if rng.randf() < 0.15 * s:
			damage_roof(id, rng.randf_range(1.0, 5.0) * s, "weather")
		# Rain through a broken roof: sleepers there have a miserable night.
		if roof_frac(id) < 0.5 and not _storm_room_warned.has(id):
			_storm_room_warned[id] = true
			sim.log_event("Rain pours through the broken roof of the %s." % map.room_name(id), true)
			_mood_hit_room(id, 0.2, "Got soaked when rain came through the roof of the %s." % map.room_name(id))
	if rng.randf() < 0.3 * s:
		var screens: Array = parts.keys().filter(func(t): return parts[t]["kind"] == "screen" and not parts[t]["broken"])
		if not screens.is_empty():
			damage_tile(screens[rng.randi_range(0, screens.size() - 1)], rng.randf_range(2.0, 6.0) * s, "weather")


func _part_near(c: Vector2i, r: int) -> Vector2i:
	var opts: Array = []
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t := c + Vector2i(dx, dy)
			if parts.has(t) and not parts[t]["broken"] and parts[t]["kind"] != "outer":
				opts.append(t)
	if opts.is_empty():
		return Vector2i(-1, -1)
	return opts[rng.randi_range(0, opts.size() - 1)]


# ---------------------------------------------------------------- jobs for the minds (disciple.gd)

## All the work that needs doing, most urgent first. Each: {key, kind, tile/room, urgency, text}.
func _jobs() -> Array:
	var out: Array = []
	for t in parts.keys():
		var p: Dictionary = parts[t]
		var frac: float = float(p["hp"]) / float(p["max"])
		if frac >= 0.999:
			continue   # anything less than whole still shows cracks, so it stays on the list
		var base := 0.4
		match p["kind"]:
			"gate", "outer":
				base = 0.9
			"node":
				base = 1.0
			"wall":
				base = 0.75
			"screen":
				base = 0.45
			_:
				base = 0.8 if p["name"] == "the holy focus" else 0.35
		var u: float = base * (1.0 - frac) + (0.25 if p["broken"] else 0.0)
		var key := "tile:%d,%d" % [t.x, t.y]
		if work_orders.has(key):
			u += 0.5
		out.append({"key": key, "kind": "repair", "tile": t, "urgency": u, "mat": p["mat"], "name": p["name"]})
	for id in roofs.keys():
		var f := roof_frac(id)
		if f < 0.98:
			var key: String = "roof:" + id
			var u2: float = 0.8 * (1.0 - f) + (0.5 if work_orders.has(key) else 0.0)
			out.append({"key": key, "kind": "roof", "room": id, "urgency": u2, "mat": "tile", "name": "roof of the " + map.room_name(id)})
	for i in array.nodes.size():
		var nd: Dictionary = array.nodes[i]
		var need: float = 1.0 - float(nd["charge"])
		if need > 0.35 or not nd["inscription_ok"]:
			out.append({"key": "node:%d" % i, "kind": "node", "node": i, "urgency": need * 1.3 + (0.3 if not nd["inscription_ok"] else 0.0),
				"name": nd["name"]})
	out.sort_custom(func(a, b): return a["urgency"] > b["urgency"])
	return out


func _rubble_job(d) -> Dictionary:
	var best := Vector2i(-1, -1)
	var best_s := 0.0
	for t in debris.keys():
		if reserved.has("rubble:%d,%d" % [t.x, t.y]):
			continue
		var s: float = float(debris[t]["amount"]) - 0.02 * float(absi(t.x - d.tile.x) + absi(t.y - d.tile.y))
		if s > best_s:
			best_s = s
			best = t
	if best.x < 0:
		return {}
	return {"key": "rubble:%d,%d" % [best.x, best.y], "kind": "rubble", "tile": best, "urgency": float(debris[best]["amount"])}


func _free_job(d, jobs: Array) -> Dictionary:
	for j in jobs:
		var r = reserved.get(j["key"])
		if r != null and r["who"] != d.id:
			continue
		if j["kind"] == "repair" or j["kind"] == "roof":
			if float(stock[MATERIALS[j["mat"]]["stock"]]) < 1.0:
				continue
		return j
	return {}


func is_builder(d) -> bool:
	return builders.has(d.id)


## Goal candidates this system offers a disciple. Called from disciple.candidates().
func candidates_for(d) -> Array:
	var c: Array = []
	if ruined or d.is_down() or sim.is_night_for(d) or sim.combat.beast_active():
		return c
	var dil: float = d.tv("diligence")
	if is_builder(d):
		var j := _free_job(d, _jobs())
		if not j.is_empty():
			var skill: float = builders[d.id]["skill"]
			var score: float = 0.35 + 0.5 * minf(1.0, j["urgency"]) + 0.2 * dil + 0.05 * skill + d._jitter("works")
			if j["kind"] == "node" and builders[d.id]["master"]:
				score += 0.1
			c.append({"key": "works:job", "score": score})
	elif d.role == "incense":
		# The incense keeper also brings offerings to the Array nodes when they run low.
		for j in _jobs():
			if j["kind"] == "node" and j["urgency"] > 0.8 and not reserved.has(j["key"]):
				c.append({"key": "works:job", "score": 0.5 + 0.3 * d.tv("piety")})
				break
	if not debris.is_empty() and (dil > 0.55 or is_builder(d)):
		var total := 0.0
		for t in debris.keys():
			total += float(debris[t]["amount"])
		c.append({"key": "works:rubble", "score": 0.2 + 0.25 * dil + minf(0.25, total * 0.03) + d._jitter("rubble")})
	return c


## Turns a "works:" goal into walk/act steps. Called from disciple.make_plan().
func make_plan(d, key: String) -> Array:
	if key == "works:rubble":
		var rj := _rubble_job(d)
		if rj.is_empty():
			return []
		_reserve(rj["key"], d)
		var rt: Vector2i = rj["tile"]
		return [{"walk": rt, "text": "Going to clear rubble"},
			{"act": "clear_rubble", "mins": 10.0 - 4.0 * d.tv("diligence"), "text": "Clearing rubble and sweeping up splinters",
				"done": _cleared.bind(d, rt)}]
	var jobs: Array = _jobs()
	if not is_builder(d):
		jobs = jobs.filter(func(x): return x["kind"] == "node")
	var j := _free_job(d, jobs)
	if j.is_empty():
		return []
	_reserve(j["key"], d)
	match j["kind"]:
		"node":
			var nd: Dictionary = array.nodes[j["node"]]
			var stand := _stand_tile(nd["tile"], d)
			return [{"walk": map.INCENSE_SPOT if d.role == "incense" else STORE_SPOT, "text": "Gathering offerings and a spirit stone"},
				{"walk": stand, "text": "Carrying offerings to the %s" % nd["name"]},
				{"act": "tend_node", "mins": 20.0, "text": "Re-inking the seals of the %s" % nd["name"], "cover": "Kneeling at a carved stone",
					"done": _tended.bind(d, j["node"])}]
		"roof":
			var spot := _random_floor_in(j["room"])
			if spot.x < 0:
				return []
			return [{"walk": STORE_SPOT, "text": "Fetching roof tiles from the woodshed"},
				{"walk": spot, "text": "Carrying a ladder to the %s" % map.room_name(j["room"])},
				{"act": "repair", "mins": MATERIALS["tile"]["mins"] * (1.6 - _skill(d)), "text": "Up a ladder re-tiling the %s" % map.room_name(j["room"]),
					"done": _roofed.bind(d, j["room"])}]
		_:
			var t: Vector2i = j["tile"]
			var mat: String = j["mat"]
			var verb := "Patching" if mat == "paper" else ("Re-setting" if mat == "stone" else "Mending")
			return [{"walk": STORE_SPOT, "text": "Fetching %s from the woodshed" % MATERIALS[mat]["name"]},
				{"walk": _stand_tile(t, d), "text": "Carrying %s to the %s" % [MATERIALS[mat]["name"], j["name"]]},
				{"act": "repair", "mins": float(MATERIALS[mat]["mins"]) * (1.6 - _skill(d)), "text": "%s the %s" % [verb, j["name"]],
					"done": _repaired.bind(d, t)}]


func _skill(d) -> float:
	if builders.has(d.id):
		return float(builders[d.id]["skill"])
	return 0.2 + 0.3 * d.tv("diligence")


func _reserve(key: String, d) -> void:
	reserved[key] = {"who": d.id, "until": sim.total_minutes + RESERVE_MINUTES}


## Somewhere walkable beside a tile (walls and furniture can't be stood on).
func _stand_tile(t: Vector2i, d) -> Vector2i:
	# Never stand in the gap you are rebuilding.
	if map.walkable(t) and not parts.has(t):
		return t
	var best := Vector2i(-1, -1)
	var best_d := 9999
	for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var n: Vector2i = t + off
		if map.walkable(n):
			var dist := absi(n.x - d.tile.x) + absi(n.y - d.tile.y)
			if dist < best_d:
				best_d = dist
				best = n
	return best if best.x >= 0 else d.tile


# ---------------------------------------------------------------- finishing work

func _spend(mat: String, amount: float) -> float:
	var key: String = MATERIALS[mat]["stock"]
	var got: float = minf(float(stock[key]), amount)
	stock[key] = float(stock[key]) - got
	return got / amount if amount > 0.0 else 1.0


func repair_tile(t: Vector2i, quality: float, _by = null) -> bool:
	if not parts.has(t):
		return false
	var p: Dictionary = parts[t]
	if p["broken"] and _occupied(t):
		return false
	var was_cracked: bool = p["cracked"]
	p["hp"] = minf(float(p["max"]), float(p["hp"]) + float(p["max"]) * quality)
	if p["hp"] >= float(p["max"]) * 0.5:
		p["cracked"] = false
	if p["broken"] and p["hp"] > 0.0:
		p["broken"] = false
		if p["kind"] in ["wall", "outer", "gate", "screen"]:
			_open_tile(t, false)
		elif p.has("opened"):
			p.erase("opened")
			map.kind[map.idx(t)] = p["orig_kind"]
			map.astar.set_point_solid(t, true)
		structure_changed.emit(t, false, "repair")
	elif was_cracked and not p["cracked"]:
		structure_changed.emit(t, false, "repair")
	return true


func _occupied(t: Vector2i) -> bool:
	for d in sim.cast:
		if d.tile == t:
			return true
	if sim.combat.beast != null and sim.combat.beast.tile == t:
		return true
	return false


func _repaired(d, t: Vector2i) -> void:
	reserved.erase("tile:%d,%d" % [t.x, t.y])
	if not parts.has(t):
		return
	var p: Dictionary = parts[t]
	var paid := _spend(p["mat"], float(MATERIALS[p["mat"]]["cost"]))
	var q: float = (0.45 + 0.5 * _skill(d)) * paid
	var botched: bool = not sim.roll(d, 0.75 + 0.2 * _skill(d))
	if botched:
		q *= 0.4
	if not repair_tile(t, q):
		d.say("Move, please. I am fixing the wall.")
		return
	_credit(d)
	work_orders.erase("tile:%d,%d" % [t.x, t.y])
	if botched:
		sim.log_event("%s tries to mend the %s, but the joint won't sit right." % [sim.link(d), p["name"]], true)
	else:
		sim.log_event("%s mends the %s (%s used)." % [sim.link(d), p["name"], MATERIALS[p["mat"]]["name"]], true)
	d.mood = minf(1.0, d.mood + 0.05)


func _roofed(d, room_id: String) -> void:
	reserved.erase("roof:" + room_id)
	var paid := _spend("tile", 3.0)
	var r: Dictionary = roofs[room_id]
	var q: float = (0.3 + 0.35 * _skill(d)) * paid
	r["hp"] = minf(float(r["max"]), float(r["hp"]) + float(r["max"]) * q)
	if r["hp"] > 0.0 and r["broken"]:
		r["broken"] = false
		roof_changed.emit()
	_credit(d)
	work_orders.erase("roof:" + room_id)
	sim.log_event("%s re-tiles part of the roof of the %s (roof %d%%)." % [sim.link(d), map.room_name(room_id), int(roof_frac(room_id) * 100.0)], true)


func _tended(d, i: int) -> void:
	reserved.erase("node:%d" % i)
	array.tend(i, d)
	_credit(d)


func _cleared(d, t: Vector2i) -> void:
	reserved.erase("rubble:%d,%d" % [t.x, t.y])
	var salvaged := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := t + Vector2i(dx, dy)
			if not debris.has(n):
				continue
			var a: float = float(debris[n]["amount"])
			var take: float = minf(a, 0.7)
			var mat: String = debris[n]["mat"]
			salvaged += take
			# A little of every heap is still usable.
			var key: String = MATERIALS[mat]["stock"]
			stock[key] = float(stock[key]) + take * 0.25
			if a - take <= 0.02:
				debris.erase(n)
				debris_changed.emit()
			else:
				debris[n]["amount"] = a - take
	if salvaged > 0.0:
		sim.add_dust_credit(d, salvaged * 0.3)
		d.mood = minf(1.0, d.mood + 0.03)
		if salvaged > 0.8:
			sim.log_event("%s clears a heap of rubble near the %s." % [sim.link(d), map.room_name(map.room_at(t))], true)


func _credit(d) -> void:
	if builders.has(d.id):
		builders[d.id]["repairs"] += 1


# ---------------------------------------------------------------- the player

func _unhandled_input(event: InputEvent) -> void:
	if sim == null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var t: Vector2i = sim.selected_tile
	match event.keycode:
		KEY_X:
			if t.x < 0:
				return
			var pl = sim.mode.get("player") if sim.get("mode") != null else null
			var playing: bool = pl != null and not bool(sim.mode.get("watch")) and pl.get("controlled") == true
			if playing:
				# In play mode, smashing is something your character does: stand next to it, and it takes time.
				get_viewport().set_input_as_handled()
				if not parts.has(t) or bool(parts[t]["broken"]):
					sim.log_event("There is nothing there you can smash.", false)
				elif maxi(absi(pl.tile.x - t.x), absi(pl.tile.y - t.y)) > 1:
					sim.log_event("You are too far away. Stand right next to the %s to smash it." % parts[t]["name"], true)
				elif pl.is_busy():
					pass
				else:
					player_smash(pl, t)
			else:
				# Watch-mode nudge (like B for a beast), journaled so saved Seasons replay it.
				sim.mode.act("nudge", ["structures:knock", t.x, t.y])
				get_viewport().set_input_as_handled()
		KEY_Q:
			sim.mode.act("nudge", ["structures:tremor"])
			get_viewport().set_input_as_handled()
	sim.ui.refresh()


## Watch-mode nudges, through sim.nudge() so saved Seasons replay them.
func nudge(what: String, a: Array) -> void:
	match what:
		"knock":
			# Like B for a beast: give the selected tile a hard knock.
			var t := Vector2i(int(a[0]), int(a[1]))
			if parts.has(t):
				damage_tile(t, float(parts[t]["max"]) * 0.45, "blow")
			else:
				var rid: String = map.room_at(t)
				if roofs.has(rid):
					damage_roof(rid, float(roofs[rid]["max"]) * 0.3, "blow")
		"tremor":
			tremor(0.6)
			sim.log_event("[b]The ground shudders.[/b] (watch-mode nudge)", true)
## The player smashes the part at t: a few minutes of kicking and hammering, facing it, then the blow.
## Anyone nearby sees it happen (see _vandal_seen).
func player_smash(pl, t: Vector2i) -> void:
	var p: Dictionary = parts[t]
	var mins: float = clampf(float(MATERIALS[p["mat"]].get("mins", 20.0)) * 0.15, 2.0, 8.0)
	pl.face_tile = t
	pl.facing = Vector2i(signi(t.x - pl.tile.x), signi(t.y - pl.tile.y)) if t != pl.tile else pl.facing
	if pl.facing.x != 0 and pl.facing.y != 0:
		pl.facing.y = 0   # four-way facing: prefer the sideways look
	pl._start("smash", mins, "Smashing the %s" % p["name"], _smash_done.bind(pl, t))
	pl.face_tile = t


func _smash_done(pl, t: Vector2i) -> void:
	if not parts.has(t):
		return
	damage_tile(t, float(parts[t]["max"]) * 0.55, "blow", pl)
	sim.ui.refresh()


## The player lends a hand: repairs the selected tile, tends a node, or clears its rubble.
func player_repair(t: Vector2i) -> void:
	var ni: int = array.node_index_at(t)
	if ni >= 0 and hp_frac(t) >= 0.8:
		array.tend(ni, null)
		return
	if parts.has(t) and hp_frac(t) < 1.0:
		var p: Dictionary = parts[t]
		var key: String = MATERIALS[p["mat"]]["stock"]
		var cost := float(MATERIALS[p["mat"]]["cost"])
		if float(stock[key]) < cost:
			sim.log_event("You go to mend the %s, but the woodshed has no %s left." % [p["name"], MATERIALS[p["mat"]]["name"]], true)
			return
		if not repair_tile(t, 1.0):
			sim.log_event("Someone is standing in the gap. You can't rebuild the %s yet." % p["name"], true)
			return
		stock[key] = float(stock[key]) - cost
		sim.log_event("You roll up your sleeves and mend the %s yourself (%s -%d)." % [p["name"], MATERIALS[p["mat"]]["name"], int(cost)], true)
		return
	var rid: String = map.room_at(t)
	if roofs.has(rid) and roof_frac(rid) < 1.0 and not parts.has(t):
		if float(stock["tiles"]) < 3.0:
			sim.log_event("Not enough roof tiles in the woodshed to fix the %s roof." % map.room_name(rid), true)
			return
		stock["tiles"] = float(stock["tiles"]) - 3.0
		var r: Dictionary = roofs[rid]
		r["hp"] = minf(float(r["max"]), float(r["hp"]) + float(r["max"]) * 0.5)
		r["broken"] = false
		sim.log_event("You climb up and re-tile the %s roof (roof %d%%)." % [map.room_name(rid), int(roof_frac(rid) * 100.0)], true)
		return
	if debris.has(t):
		var mat: String = debris[t]["mat"]
		stock[MATERIALS[mat]["stock"]] = float(stock[MATERIALS[mat]["stock"]]) + float(debris[t]["amount"]) * 0.25
		debris.erase(t)
		debris_changed.emit()
		sim.log_event("You clear the rubble by hand.", true)


func post_work_order(t: Vector2i) -> void:
	var key := ""
	var what := ""
	if parts.has(t) and hp_frac(t) < 1.0:
		key = "tile:%d,%d" % [t.x, t.y]
		what = parts[t]["name"]
	elif roofs.has(map.room_at(t)) and roof_frac(map.room_at(t)) < 1.0:
		key = "roof:" + map.room_at(t)
		what = "roof of the " + map.room_name(map.room_at(t))
	if key == "":
		return
	work_orders[key] = true
	sim.notices.append({"kind": "works", "title": "WORK ORDER", "by": "the Abbot",
		"text": "WORK ORDER. The %s is need fixing. Hall of Works, please to do it before anything else. Thank you." % what})
	sim.notices_version += 1
	sim.log_event("A work order for the %s goes up on the notice board." % what, true)


# ---------------------------------------------------------------- inspect text

func describe_tile(t: Vector2i) -> String:
	var s := "\n"
	if parts.has(t):
		var p: Dictionary = parts[t]
		var state := "broken" if p["broken"] else ("badly damaged" if hp_frac(t) < 0.5 else ("scuffed" if hp_frac(t) < 1.0 else "sound"))
		s += "[b]%s[/b] (%s): %s, %d%%\n" % [p["name"].capitalize(), MATERIALS[p["mat"]]["name"], state, int(hp_frac(t) * 100.0)]
	var rid: String = map.room_at(t)
	if roofs.has(rid):
		s += "Roof of the %s: %d%%%s\n" % [map.room_name(rid), int(roof_frac(rid) * 100.0), " (open to the sky)" if roofs[rid]["broken"] else ""]
	if debris.has(t):
		s += "Rubble here (%s): %d%%\n" % [MATERIALS[debris[t]["mat"]]["name"], int(float(debris[t]["amount"]) * 100.0)]
	var ni: int = array.node_index_at(t)
	if ni >= 0:
		s += array.describe_node(ni)
	var keys: Array = reserved.keys().filter(func(k): return k == "tile:%d,%d" % [t.x, t.y] or k == "roof:" + rid)
	for k in keys:
		var who = sim.by_id.get(reserved[k]["who"])
		if who != null:
			s += "%s is on the way to fix it.\n" % who.short_name()
	s += "[b]Stockpile[/b] (woodshed): %s\n" % stock_text()
	s += "[color=#a89a80]E: fix it yourself · O: post a work order · X: smash it (nudge) · T: tremor[/color]\n"
	return s


# ---------------------------------------------------------------- Ruin

## key is a season.gd RUINS key ("seal"); text is the feed line; blame is a name or "".
func end_in_ruin(key: String, text: String, blame: String) -> void:
	if ruined:
		return
	ruined = true
	var said_by_season: bool = sim.season != null and not sim.season.ended   # the ending line names the culprit
	sim.log_event("[b][color=#ff6060]RUIN.[/color][/b] %s%s" % [text, "" if said_by_season or blame == "" else " The Chronicle blames %s." % blame], true)
	sim.end_season("ruin", key, blame)


# ---------------------------------------------------------------- drawing (placeholder art)

func _draw() -> void:
	var ts := float(TempleMap.TILE)
	# Roof damage: patches of daylight on the floor where tiles are missing.
	for id in roofs.keys():
		var f := roof_frac(id)
		if f >= 0.85:
			continue
		var r: Rect2i = map.rooms[id]["rect"]
		var holes := int((1.0 - f) * 10.0)
		for k in holes:
			var hx: int = r.position.x + 1 + int(fposmod(sin(float(k) * 12.7 + float(r.position.x)) * 997.0, 1.0) * float(r.size.x - 2))
			var hy: int = r.position.y + 1 + int(fposmod(sin(float(k) * 7.3 + float(r.position.y)) * 571.0, 1.0) * float(r.size.y - 2))
			draw_rect(Rect2(Vector2(hx, hy) * ts, Vector2(ts, ts)), Color(0.85, 0.9, 1.0, 0.18))
	for t in parts.keys():
		var p: Dictionary = parts[t]
		var frac: float = float(p["hp"]) / float(p["max"])
		var pos := Vector2(t.x, t.y) * ts
		if p["kind"] == "node":
			array.draw_node(self, t, pos)
		if p["kind"] == "screen" and not p["broken"]:
			draw_rect(Rect2(pos + Vector2(4, 4), Vector2(ts - 8, ts - 8)), Color(0.94, 0.90, 0.78, 0.85))
			draw_line(pos + Vector2(ts * 0.5, 4), pos + Vector2(ts * 0.5, ts - 4), Color(0.35, 0.22, 0.12), 1.5)
			draw_line(pos + Vector2(4, ts * 0.5), pos + Vector2(ts - 4, ts * 0.5), Color(0.35, 0.22, 0.12), 1.5)
		if p["broken"]:
			if p["kind"] in ["wall", "outer", "gate", "screen"]:
				draw_rect(Rect2(pos, Vector2(ts, ts)), Color(0.20, 0.14, 0.10))
				draw_rect(Rect2(pos + Vector2(3, 3), Vector2(ts - 6, ts - 6)), Color(0.42, 0.36, 0.28))
			else:
				draw_rect(Rect2(pos + Vector2(2, 2), Vector2(ts - 4, ts - 4)), Color(0.15, 0.1, 0.07, 0.55))
			_draw_cracks(pos, 1.0, MATERIALS[p["mat"]]["color"].darkened(0.5))
		elif frac < 1.0:
			_draw_cracks(pos, 1.0 - frac, Color(0.08, 0.05, 0.03, 0.9) if p["mat"] != "paper" else Color(0.3, 0.2, 0.15))
	for t in debris.keys():
		var a: float = float(debris[t]["amount"])
		var col: Color = MATERIALS[debris[t]["mat"]]["color"]
		var pos2 := Vector2(t.x, t.y) * ts
		var n := 2 + int(a * 6.0)
		for k in n:
			var ox := fposmod(sin(float(k * 31 + t.x * 7 + t.y * 13)) * 431.0, 1.0) * (ts - 8.0) + 4.0
			var oy := fposmod(sin(float(k * 17 + t.x * 3 + t.y * 29)) * 389.0, 1.0) * (ts - 8.0) + 4.0
			draw_rect(Rect2(pos2 + Vector2(ox - 2, oy - 2), Vector2(4 + a * 3, 3 + a * 2)), col.darkened(0.15 * float(k % 3)))


func _draw_cracks(pos: Vector2, amount: float, col: Color) -> void:
	var n := 1 + int(amount * 4.0)
	var ts := float(TempleMap.TILE)
	for k in n:
		var a := pos + Vector2(fposmod(sin(pos.x * 0.13 + float(k) * 3.1) * 77.0, 1.0), fposmod(sin(pos.y * 0.17 + float(k) * 5.3) * 91.0, 1.0)) * ts
		var b := a + Vector2(sin(float(k) * 2.3 + pos.x), cos(float(k) * 1.7 + pos.y)) * ts * 0.4
		var c := b + Vector2(cos(float(k) * 4.1), sin(float(k) * 3.7)) * ts * 0.25
		draw_line(a, b, col, 1.5)
		draw_line(b, c, col, 1.0)
