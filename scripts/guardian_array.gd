extends RefCounted
## The Guardian Array (systems-map.md §5): a sealing formation powered by spirit stones that holds
## something old under the temple. Its nodes stand around the grounds and slowly lose charge.
## The Hall of Works keeps them with offerings, fresh spirit stones and correct inscriptions.
##   kept well   -> qi flows, people sleep easy
##   neglected   -> tremors, nightmares, a WARNING on the board
##   broken      -> the thing escapes and the Season ends in Ruin
##
## Other systems: strength() 0..1, nodes[i] = {name, tile, charge, inscription_ok, ...},
## sabotage(i, amount, by) for a Planted Disciple or raiders.

const TempleMap = preload("res://scripts/temple_map.gd")

const DECAY_PER_DAY := 0.11          # an untended node runs dry in about a week
const BREAK_AFTER_EMPTY := 360.0     # minutes a node may sit empty before the seal fails
const SEALED := ["a sleeping Calamity Beast", "a buried demon general", "a flooded dragon vein", "the First Abbot's restless shadow"]

## Where nodes may stand: the hall node always, plus three of the rest each Season.
const SPOTS := [
	{"tile": Vector2i(16, 2), "name": "Hall Node, behind the altar"},
	{"tile": Vector2i(30, 15), "name": "Well Node"},
	{"tile": Vector2i(30, 1), "name": "Back Cliff Node"},
	{"tile": Vector2i(19, 27), "name": "Gate Node"},
	{"tile": Vector2i(13, 13), "name": "West Court Node"},
	{"tile": Vector2i(33, 13), "name": "East Court Node"},
]

var structures
var sim
var map
var rng: RandomNumberGenerator
var nodes: Array = []
var sealed_thing := ""
var mood := "steady"          # steady, uneasy, failing
var last_tended := {}         # node index -> total_minutes
var tended_by := {}           # disciple id -> count this Season
var warned := false


func place_nodes() -> void:
	sealed_thing = SEALED[rng.randi_range(0, SEALED.size() - 1)]
	var pool: Array = SPOTS.slice(1)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var chosen: Array = [SPOTS[0]] + pool.slice(0, 3)
	for s in chosen:
		var t: Vector2i = _free_spot(s["tile"])
		if t.x < 0:
			continue
		nodes.append({"name": s["name"], "tile": t, "charge": rng.randf_range(0.6, 0.85), "inscription_ok": true, "empty_for": 0.0})
		structures.add_node_part(t, s["name"])
		last_tended[nodes.size() - 1] = 0.0


## The preferred tile if it is free, else the nearest open tile that keeps a walkable neighbour.
func _free_spot(want: Vector2i) -> Vector2i:
	var keep_off := {}
	if map.has_method("spare_plot_tiles"):
		for t in map.spare_plot_tiles():   # left open for the Medicine Hall
			keep_off[t] = true
	for r in 4:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := want + Vector2i(dx, dy)
				if not map.walkable(t) or map.objects.has(t) or map.room_at(t) == "" or keep_off.has(t):
					continue
				var open := 0
				for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if map.walkable(t + off):
						open += 1
				if open >= 3:
					return t
	return Vector2i(-1, -1)


func node_index_at(t: Vector2i) -> int:
	for i in nodes.size():
		if nodes[i]["tile"] == t:
			return i
	return -1


func node_power(i: int) -> float:
	var nd: Dictionary = nodes[i]
	return float(nd["charge"]) * clampf(structures.hp_frac(nd["tile"]) * 1.25, 0.0, 1.0)


func strength() -> float:
	if nodes.is_empty():
		return 1.0
	var total := 0.0
	var weakest := 1.0
	for i in nodes.size():
		var p := node_power(i)
		total += p
		weakest = minf(weakest, p)
	# A seal is only as good as its weakest point, but the others hold some of the strain.
	return 0.5 * total / float(nodes.size()) + 0.5 * weakest


# ---------------------------------------------------------------- the clock

func minute() -> void:
	var now: float = sim.total_minutes
	for i in nodes.size():
		var nd: Dictionary = nodes[i]
		var rate := DECAY_PER_DAY / 1440.0
		if not nd["inscription_ok"]:
			rate *= 1.6
		if structures.hp_frac(nd["tile"]) < 0.5:
			rate *= 2.0
		nd["charge"] = maxf(0.0, float(nd["charge"]) - rate)
		if node_power(i) <= 0.02:
			nd["empty_for"] = float(nd["empty_for"]) + 1.0
			if is_equal_approx(float(nd["empty_for"]), 60.0):
				sim.log_event("[b]The %s has gone dark and cold.[/b] Something below pushes against it." % nd["name"], true)
			if nd["empty_for"] >= BREAK_AFTER_EMPTY:
				_break_seal(i)
				return
		else:
			nd["empty_for"] = 0.0
	var s := strength()
	if s < 0.08:
		_break_seal(-1)
		return
	_update_mood(s)
	# A weak seal shakes the mountain.
	var tremor_chance := 0.0
	if s < 0.5:
		tremor_chance = (0.5 - s) * 0.004
	if tremor_chance > 0.0 and rng.randf() < tremor_chance:
		var strength_of := clampf(0.25 + (0.5 - s) * 1.5, 0.2, 1.0)
		sim.log_event("[b]The ground shudders.[/b] Bowls rattle, dust sifts from the beams. The Array is weak." if strength_of > 0.5
			else "A small tremor runs under the temple. A few people look at the ground.", true)
		structures.tremor(strength_of)


func _update_mood(s: float) -> void:
	var m := "steady" if s >= 0.5 else ("uneasy" if s >= 0.25 else "failing")
	if m == mood:
		return
	var worse := (mood == "steady") or (mood == "uneasy" and m == "failing")
	mood = m
	if not worse:
		sim.log_event("The Guardian Array steadies. The air in the halls feels lighter.", true)
		return
	if m == "uneasy":
		sim.log_event("The Guardian Array grows weak. Animals are restless and the incense smoke leans the wrong way.", true)
	else:
		sim.log_event("[b][color=#ff9060]The Guardian Array is failing.[/color][/b] Something under the temple is awake.", true)
		if not warned:
			warned = true
			var m_o = structures.master_of_works()
			sim.notices.append({"kind": "warning", "title": "THE SEAL WEAKENS", "by": m_o.full_title() if m_o != null else "the Prior",
				"text": "URGENT. The Guardian Array is very weak. Spirit stones to the nodes, quick quick. If the seal is break, %s is come out and then nobody need to do chores ever again (because we are all dead)." % sealed_thing})
			sim.notices_version += 1


func new_day() -> void:
	var s := strength()
	for d in sim.cast:
		if s >= 0.7:
			d.mood = minf(1.0, d.mood + 0.03)
		elif s < 0.5:
			# Nightmares of something stirring below.
			var hit := 0.06 if s >= 0.25 else 0.14
			d.mood = maxf(-1.0, d.mood - hit)
			if rng.randf() < 0.3:
				d.add_memory("Dreamt of %s stirring under the temple." % sealed_thing, 0.4 if s >= 0.25 else 0.7)
	if s < 0.5:
		sim.log_event("Several people wake from the same bad dream.", true)
	elif s >= 0.7 and sim.day() > 1:
		sim.log_event("The Guardian Array hums quietly. Qi flows well through the halls today.", false)


# ---------------------------------------------------------------- keeping it

## Offerings, a fresh spirit stone when the node is low, and re-inked inscriptions.
## d may be null when the player does it.
func tend(i: int, d) -> void:
	if i < 0 or i >= nodes.size():
		return
	var nd: Dictionary = nodes[i]
	var who: String = "You" if d == null else sim.link(d)
	var gain := 0.25
	var used_stone := false
	if float(nd["charge"]) < 0.6 and float(structures.stock["spirit_stones"]) >= 1.0:
		structures.stock["spirit_stones"] = float(structures.stock["spirit_stones"]) - 1.0
		gain += 0.4
		used_stone = true
	var good := true
	if d != null:
		var skill: float = structures._skill(d)
		good = sim.roll(d, 0.65 + 0.3 * skill + 0.1 * d.tv("piety"))
	if good:
		nd["inscription_ok"] = true
	else:
		gain *= 0.5
		if rng.randf() < 0.5:
			nd["inscription_ok"] = false
			sim.log_event("%s re-inks the %s, but one character is subtly wrong." % [who, nd["name"]], false)
	nd["charge"] = minf(1.0, float(nd["charge"]) + gain)
	nd["empty_for"] = 0.0
	last_tended[i] = sim.total_minutes
	if d != null:
		tended_by[d.id] = int(tended_by.get(d.id, 0)) + 1
		d.add_memory("Tended the %s of the Guardian Array." % nd["name"], 0.3)
	sim.log_event("%s %s the %s%s (charge %d%%)." % [who, "tend" if d == null else "tends", nd["name"],
		", setting in a fresh spirit stone" if used_stone else " with offerings", int(float(nd["charge"]) * 100.0)], true)


func on_node_damaged(t: Vector2i, amount: float, cause: String, by) -> void:
	var i := node_index_at(t)
	if i < 0:
		return
	# A knock spills some charge too.
	nodes[i]["charge"] = maxf(0.0, float(nodes[i]["charge"]) - amount * 0.004)
	if cause == "blow" and by != null and rng.randf() < 0.3:
		nodes[i]["inscription_ok"] = false


## For saboteurs and raiders (villains thread): chip a node's stone and scratch its inscription.
func sabotage(i: int, amount: float, by = null) -> void:
	if i < 0 or i >= nodes.size():
		return
	var nd: Dictionary = nodes[i]
	nd["inscription_ok"] = false
	nd["charge"] = maxf(0.0, float(nd["charge"]) - amount)
	structures.damage_tile(nd["tile"], amount * 60.0, "sabotage", by)
	if by != null and by.has_method("short_name"):
		sim.log_event("%s chips at the %s in the dark." % [by.short_name(), nd["name"]], false)


# ---------------------------------------------------------------- Ruin

func _break_seal(i: int) -> void:
	var where := "The Guardian Array" if i < 0 else "The %s" % nodes[i]["name"]
	var cause := "%s fails. The seal breaks, and %s rises from beneath the temple." % [where, sealed_thing]
	structures.end_in_ruin(cause, _blame())


## The Chronicle wants a name.
func _blame() -> String:
	var m_o = structures.master_of_works()
	var now: float = sim.total_minutes
	var recent := 0.0
	for k in last_tended.keys():
		recent = maxf(recent, float(last_tended[k]))
	if m_o != null:
		var n := int(tended_by.get(m_o.id, 0))
		if n == 0:
			return "The Chronicle blames %s, Master of Works, who never once tended the Array." % m_o.full_title()
		if now - recent > 2880.0:
			return "The Chronicle blames %s, Master of Works, for letting the nodes go untended for days." % m_o.full_title()
	return "The Chronicle blames the whole temple: everyone thought somebody else would see to it."


# ---------------------------------------------------------------- inspect and drawing

func describe_node(i: int) -> String:
	var nd: Dictionary = nodes[i]
	var s := "[b]%s[/b] of the Guardian Array\n" % nd["name"]
	s += "Charge: %d%%   Inscription: %s\n" % [int(float(nd["charge"]) * 100.0), "true" if nd["inscription_ok"] or not sim.all_seeing else "[color=#ff8080]flawed[/color]"]
	s += "Whole Array: %d%% (%s). It holds %s.\n" % [int(strength() * 100.0), mood, sealed_thing if sim.all_seeing else "something old"]
	var lt: float = float(last_tended.get(i, 0.0))
	s += "Last tended: %s\n" % ("never this Season" if lt <= 0.0 else "Day %d" % (int(lt / 1440.0) + 1))
	return s


func draw_node(canvas: CanvasItem, t: Vector2i, pos: Vector2) -> void:
	var i := node_index_at(t)
	if i < 0:
		return
	var p := node_power(i)
	var c := pos + Vector2(16, 16)
	var glow := Color(0.35, 0.9, 1.0).lerp(Color(0.9, 0.2, 0.15), 1.0 - p)
	canvas.draw_circle(c, 15, Color(glow, 0.18 + 0.25 * p))
	canvas.draw_rect(Rect2(pos + Vector2(9, 5), Vector2(14, 24)), Color(0.48, 0.48, 0.46))
	canvas.draw_rect(Rect2(pos + Vector2(11, 8), Vector2(10, 4)), Color(glow, 0.6 + 0.4 * p))
	canvas.draw_rect(Rect2(pos + Vector2(11, 15), Vector2(10, 2)), Color(glow, 0.4 + 0.4 * p))
	canvas.draw_rect(Rect2(pos + Vector2(4, 30), Vector2(24, 3)), Color(0, 0, 0, 0.6))
	canvas.draw_rect(Rect2(pos + Vector2(4, 30), Vector2(24.0 * float(nodes[i]["charge"]), 3)), glow)
