extends Node2D
## The Season (systems-map.md §1): the round of play at the temple, and how it always ends.
##
##   * The Season clock: a generated length in days and a reason the Great Bell will ring.
##   * Descent: the Great Bell rings, an incense stick burns down, and everyone who reaches the
##     Mountain Gate before it goes out "descends the mountain". The Prior can ring it early
##     when things go badly; if the Prior is Down or disgraced, the Elders vote.
##   * Ruin: fire, a broken seal (the Guardian Array), a raid or invading army holding the hall,
##     plague (the Restless Dead), schism, or the temple's god turning away.
##   * The pressures behind those endings (Divine Favour, the Array's charge, a small fallback fire).
##   * Hidden hearts live in hidden_hearts.gd; this file asks them for goals and ends the Season
##     when they win.
##
## Other systems talk to it through main.gd: sim.end_season(kind, cause, blame).
## Disciples ask it for extra goals: extra_candidates(d) / plan_for(d, key) for keys "season:*".

const TempleMap = preload("res://scripts/temple_map.gd")
const Hearts = preload("res://scripts/hidden_hearts.gd")

# Set from the generated map in setup() (the layout moves these).
var GATE := Vector2i(21, 28)
var BACK_CLIFF := Vector2i(30, 1)
var ALTAR_SPOT := Vector2i(20, 3)
const BELL_MINUTES := 120.0          # one stick of incense in the Great Hall
const BELL_HOUR := 900.0             # the scheduled bell rings at 3 p.m. on the last day

const CLOSE_REASONS := [
	{"id": "rite", "text": "the yearly Rite of Descending"},
	{"id": "summons", "text": "a summons from the capital"},
	{"id": "pilgrimage", "text": "the great pilgrimage to the Mother Temple"},
]

## Ruin endings. "line" is the Chronicle's broken-translation verdict.
const RUINS := {
	"fire": {"title": "Ruin by Fire", "line": "Temple is become ash. Ash is not good for sweep."},
	"seal": {"title": "Ruin: the Seal Breaks", "line": "The old thing under the mountain is wake up. It is very rude."},
	"raid": {"title": "Ruin: the Gate Is Overrun", "line": "Black Banner is sit on our altar. Very bad manner."},
	"army": {"title": "Ruin: the Army Takes the Mountain", "line": "Soldier is now live in temple. They do not sweep either."},
	"plague": {"title": "Ruin: the Halls Fall Silent", "line": "Corpse qi is empty the halls. Even the rats is leave."},
	"schism": {"title": "Ruin: the Sect Splits in Two", "line": "Half temple is fight other half. Nobody win. Roof also lose."},
	"forsaken": {"title": "Ruin: Heaven Turns Away", "line": "The god is stop listen. Incense smoke is go down instead of up."},
}

var sim
var rng: RandomNumberGenerator
var hearts

var length_days := 7
var close_reason: Dictionary = {}
var state := "living"                # living, bell, ended
var ended := false
var bell_end := -1.0
var bell_reason := ""
var bell_caller := ""
var ending: Dictionary = {}
var fates := {}                      # disciple id -> fate string
var moments: Array = []              # {day, time, text, weight, kind, who}

# Pressures
var favour := 0.55                   # Divine Favour, 0..1; 0 means the god turns away
var nodes: Array = []                # fallback Guardian Array: {name, tile, charge}
var fires := {}                      # fallback fire: room id -> {i, found, culprit}
var burned := {}                     # room id -> true

var _hud: Label
var _hud_layer: CanvasLayer
var _hud_panel: PanelContainer
var _scroll: PanelContainer
var _t := 0.0


# ---------------------------------------------------------------- setup

func setup() -> void:
	z_index = 2
	GATE = sim.map.GATE_INSIDE
	ALTAR_SPOT = sim.map.INCENSE_SPOT
	BACK_CLIFF = _back_of_temple()
	length_days = rng.randi_range(Tuning.SEASON_DAYS_MIN, Tuning.SEASON_DAYS_MAX)
	close_reason = CLOSE_REASONS[rng.randi_range(0, CLOSE_REASONS.size() - 1)]
	if _external_array() == null:
		var spots := [["Bell Stone", GATE + Vector2i(4, -2)], ["Well Stone", sim.map.WELL_SIDE + Vector2i(1, -1)],
			["Altar Stone", ALTAR_SPOT + Vector2i(4, 0)], ["Back Cliff Stone", BACK_CLIFF + Vector2i(0, 2)]]
		for s in spots:
			nodes.append({"name": s[0], "tile": _walkable_near(s[1]), "charge": rng.randf_range(0.7, 0.95)})
	hearts = Hearts.new()
	hearts.sim = sim
	hearts.season = self
	hearts.rng = rng
	hearts.setup()
	_build_hud()
	sim.log_event("The Great Bell will ring on [b]Day %d[/b] for %s. Whoever reaches the Mountain Gate before the incense burns out will descend the mountain." % [length_days, close_reason["text"]], true)


## The back cliff: on the hand-made map its fixed tile; on a generated temple the walkable
## courtyard tile farthest back (smallest y) that can be reached, nearest the middle.
func _back_of_temple() -> Vector2i:
	var m = sim.map
	if m.layout.is_empty():
		return BACK_CLIFF
	var mid: int = m.temple_w / 2
	var seen: Dictionary = m._reach(m.BOARD_FRONT)
	for y in m.temple_h:
		var best := Vector2i(-1, -1)
		for x in m.temple_w:
			var t := Vector2i(x, y)
			if seen.has(t) and m.room_at(t) == "courtyard" and (best.x < 0 or absi(x - mid) < absi(best.x - mid)):
				best = t
		if best.x >= 0:
			return best
	return GATE


func _walkable_near(t: Vector2i) -> Vector2i:
	for r in 4:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := t + Vector2i(dx, dy)
				if sim.map.walkable(c):
					return c
	return t


# ---------------------------------------------------------------- clock

func step(_m: float) -> void:
	if ended:
		return
	_minute()   # main.gd steps the sim in whole game minutes


func _minute() -> void:
	var mod: float = sim.minute_of_day()
	hearts.minute()
	if ended:
		return
	_fire_minute()
	# The scheduled bell.
	if state == "living" and sim.day() >= length_days and mod >= BELL_HOUR:
		ring_bell("the Elders", close_reason["text"])
	# Once an hour the Prior (or the Elders) judge whether to ring the bell early.
	if state == "living" and int(mod) % 60 == 0:
		_consider_early_bell()
	if state == "bell" and sim.total_minutes >= bell_end:
		_finish_descent()
		return
	_check_ruin()


func new_day() -> void:
	if _hud_panel != null:
		_hud_panel.visible = true   # the closed Season panel comes back each morning
	if ended:
		return
	if sim.day() > 1:
		# Divine Favour: the god notices who came to dawn prayer, and whether incense was lit.
		# With the rites system present, it counts dawn prayer itself (on the same meter), so skip it here.
		var prayed := 0
		var rites_count_prayer: bool = sim.get("rituals") != null
		for d in sim.cast:
			if d.prayed_minutes >= 10.0:
				prayed += 1
		var frac := float(prayed) / maxf(1.0, float(sim.cast.size()))
		var change := (frac - 0.4) * 0.12 + (0.02 if sim.incense_lit else -0.06)
		if not rites_count_prayer:
			add_favour(change, "")
		elif not sim.incense_lit:
			add_favour(-0.03, "no incense on the altar")
		if favour < 0.3:
			var omens := ["The incense smoke falls downward instead of up.", "A crow sits on the altar and will not leave.",
				"The divination sticks all come out blank.", "The bronze bell rings once by itself at midnight."]
			sim.log_event("[color=#d0a0ff]Omen:[/color] %s The god is not pleased." % omens[rng.randi_range(0, omens.size() - 1)], true)
		# The fallback Array slowly loses charge.
		for n in nodes:
			n["charge"] = maxf(0.0, float(n["charge"]) - 0.07)
		if seal_strength() < 0.4:
			sim.log_event("[color=#a0c0ff]A tremor runs through the mountain.[/color] Tiles fall from the roof. The Guardian Array is weak.", true)
			for d in sim.cast:
				d.mood = maxf(-1.0, d.mood - 0.1)
	hearts.new_day()
	if sim.day() > 1 and state == "living":
		var left: int = length_days - sim.day()
		if left == 1:
			sim.log_event("Tomorrow the Great Bell rings for %s." % close_reason["text"], true)
		elif left == 0:
			sim.log_event("[b]Today the Great Bell rings[/b] at the Hour of the Monkey.", true)


# ---------------------------------------------------------------- Divine Favour and the Array

func add_favour(amount: float, why: String) -> void:
	favour = clampf(favour + amount, 0.0, 1.0)
	if why != "":
		sim.log_event("Divine Favour %+.2f (%s). Now %.2f." % [amount, why, favour], false)


func favour_word() -> String:
	if favour > 0.7:
		return "pleased"
	if favour > 0.4:
		return "watching"
	if favour > 0.15:
		return "cold"
	return "turning away"


func _external_array():
	var st = sim.get("structures")
	if st == null:
		return null
	var arr = st.get("array")
	return arr


func seal_strength() -> float:
	var arr = _external_array()
	if arr != null and arr.has_method("strength"):
		return float(arr.strength())
	if nodes.is_empty():
		return 1.0
	var s := 0.0
	for n in nodes:
		s += float(n["charge"])
	return s / float(nodes.size())


func seal_word() -> String:
	var s := seal_strength()
	if s > 0.7:
		return "humming"
	if s > 0.45:
		return "steady"
	if s > 0.25:
		return "flickering"
	return "failing"


func node_count() -> int:
	var arr = _external_array()
	if arr != null:
		return (arr.get("nodes") as Array).size()
	return nodes.size()


func node_tile(i: int) -> Vector2i:
	var arr = _external_array()
	if arr != null:
		var t = arr.get("nodes")[i].get("tile", GATE)
		return _walkable_near(t)
	return nodes[i]["tile"]


func node_name(i: int) -> String:
	var arr = _external_array()
	if arr != null:
		return str(arr.get("nodes")[i].get("name", "an Array stone"))
	return nodes[i]["name"]


func node_charge(i: int) -> float:
	var arr = _external_array()
	if arr != null:
		return float(arr.get("nodes")[i].get("charge", 1.0))
	return float(nodes[i]["charge"])


func strongest_node() -> int:
	var best := 0
	for i in node_count():
		if node_charge(i) > node_charge(best):
			best = i
	return best


func weakest_node() -> int:
	var best := 0
	for i in node_count():
		if node_charge(i) < node_charge(best):
			best = i
	return best


func sabotage_node(i: int, amount: float, by) -> void:
	var arr = _external_array()
	if arr != null and arr.has_method("sabotage"):
		arr.sabotage(i, amount, by)
		return
	nodes[i]["charge"] = maxf(0.0, float(nodes[i]["charge"]) - amount)


func tend_node(i: int, d) -> void:
	if _external_array() != null:
		return
	nodes[i]["charge"] = minf(1.0, float(nodes[i]["charge"]) + 0.35)
	sim.log_event("%s renews the inscriptions on the %s." % [d.label(), nodes[i]["name"]], true)


# ---------------------------------------------------------------- fire (only if the fire system isn't there)

func start_fire(t: Vector2i, culprit, reason: String) -> void:
	if sim.has_method("start_fire"):
		sim.start_fire(t, culprit, reason)
		return
	var env = sim.get("env")
	if env != null and env.has_method("ignite"):
		env.ignite(t, reason)
		return
	var room: String = sim.map.room_at(t)
	if room == "courtyard" or burned.has(room) or fires.has(room):
		return
	var who := ""
	if culprit != null and culprit is Object and culprit.has_method("short_name"):
		who = culprit.short_name()
	fires[room] = {"i": 0.05, "found": false, "culprit": who, "reason": reason}
	sim.log_event("A fire starts in the %s (%s)." % [sim.map.room_name(room), reason], false)


func _fire_minute() -> void:
	for room in fires.keys():
		var f: Dictionary = fires[room]
		var i: float = f["i"]
		i = minf(1.0, i + 0.003 + 0.004 * i)
		f["i"] = i
		if not f["found"] and (i > 0.15 or _awake_in(room)):
			f["found"] = true
			sim.log_event("[color=#ff9050][b]FIRE![/b][/color] Smoke pours from the %s! Somebody beats the alarm gong." % sim.map.room_name(room), true)
			sim.conversations.news.happened("fire", [], sim.map.rooms[room].rect.get_center(), "", room)
			add_moment("Fire broke out in the %s." % sim.map.room_name(room), 0.7, "fire", [])
		for d in sim.cast:
			if sim.map.room_at(d.tile) == room and not d.is_down():
				d.take_hit("burn", 0.0012 * i)
		if i >= 1.0:
			fires.erase(room)
			burned[room] = true
			sim.log_event("[color=#ff6030][b]The %s burns to the ground.[/b][/color]" % sim.map.room_name(room), true)
			sim.conversations.news.happened("burned", [], sim.map.rooms[room].rect.get_center(), "", room)
			add_moment("The %s burned to the ground." % sim.map.room_name(room), 0.9, "fire", [])
			if room == "buddha_hall" or burned.size() >= 2:
				end_season("ruin", "fire", f["culprit"])
				return


func _awake_in(room: String) -> bool:
	for d in sim.cast:
		if not d.asleep and sim.map.room_at(d.tile) == room:
			return true
	return false


func douse(room: String, d) -> void:
	if not fires.has(room):
		return
	var f: Dictionary = fires[room]
	f["i"] = float(f["i"]) - (0.05 + 0.03 * d.tv("diligence"))
	if float(f["i"]) <= 0.0:
		fires.erase(room)
		sim.log_event("The fire in the %s is out! %s throws the last bucket." % [sim.map.room_name(room), d.label()], true)
		d.fame += 0.1
		d.add_memory("Put out the fire in the %s." % sim.map.room_name(room), 0.7)


func burning_room_found() -> String:
	# The real fire system (scripts/env) takes over from the fallback fire.
	var env = sim.get("env")
	if env != null and env.fire_count() > 0:
		var tiles: Array = env.burning_tiles()
		if not tiles.is_empty():
			var room: String = sim.map.room_at(tiles[0])
			if room != "courtyard":
				return room
	for room in fires.keys():
		if fires[room]["found"]:
			return room
	return ""


# ---------------------------------------------------------------- the Great Bell (Descent)

func ring_bell(caller: String, reason: String) -> void:
	if state != "living" or ended:
		return
	state = "bell"
	bell_end = sim.total_minutes + BELL_MINUTES
	bell_reason = reason
	bell_caller = caller
	sim.log_event("[color=#ffd070][b]BONG. BONG. BONG. The Great Bell rings.[/b][/color] %s call the Season's close: %s. An incense stick is lit in the Great Hall. When it burns out, whoever is at the Mountain Gate descends the mountain." % [caller.left(1).to_upper() + caller.substr(1), reason], true)
	sim.notices.append({"kind": "bell", "title": "GREAT BELL", "by": caller,
		"text": "The Great Bell is ring. Season is close. Please to descend mountain before incense is finish. Do not forget your bowl."})
	sim.notices_version += 1
	add_moment("The Great Bell rang for %s." % reason, 0.6, "bell", [])
	hearts.on_great_bell()


func _consider_early_bell() -> void:
	var danger := ""
	if seal_strength() < 0.25:
		danger = "the Guardian Array is failing"
	elif favour < 0.12:
		danger = "Heaven has gone cold"
	elif burning_room_found() == "buddha_hall" and (not fires.has("buddha_hall") or float(fires["buddha_hall"]["i"]) > 0.6):
		danger = "the Great Hall is burning"
	else:
		danger = hearts.danger_reason()
	if danger == "":
		return
	var prior = null
	for d in sim.cast:
		if d.role == "prior":
			prior = d
	if prior != null and not prior.is_down() and not hearts.is_disgraced(prior):
		if rng.randf() < 0.5 + 0.3 * prior.tv("courage"):
			ring_bell(prior.full_title(), "an early descent, because %s" % danger)
	else:
		sim.log_event("With the Prior unable to lead, the Elders meet and vote on ringing the Great Bell...", true)
		if rng.randf() < 0.5:
			ring_bell("the Elders, by a vote of %d to %d," % [rng.randi_range(3, 5), rng.randi_range(1, 2)], "an early descent, because %s" % danger)
		else:
			sim.log_event("The vote is tied. The Elders argue about procedure until lunch.", true)


func in_gate_zone(t: Vector2i) -> bool:
	return t.y >= 25 and absi(t.x - GATE.x) <= 4


func _gate_spot(d) -> Vector2i:
	var spots: Array = []
	for y in range(25, 29):
		for x in range(GATE.x - 4, GATE.x + 5):
			var t := Vector2i(x, y)
			if sim.map.walkable(t):
				spots.append(t)
	if spots.is_empty():
		return GATE
	return spots[d.id % spots.size()]


func _finish_descent() -> void:
	var n := 0
	for d in sim.cast:
		if fates.has(d.id):
			continue
		if d.is_down():
			fates[d.id] = "left behind, Down"
		elif in_gate_zone(d.tile):
			fates[d.id] = "descended"
			n += 1
		else:
			fates[d.id] = "left behind"
	sim.log_event("[b]The incense burns out.[/b] %d people descend the mountain through the Mountain Gate." % n, true)
	end_season("descent", bell_reason, "")


# ---------------------------------------------------------------- ruin

func _check_ruin() -> void:
	var rites = sim.get("rituals")
	if favour <= 0.0 or (rites != null and bool(rites.get("god_turned_away"))):
		end_season("ruin", "forsaken", hearts.blame_for("forsaken"))
		return
	if _external_array() == null and not nodes.is_empty():
		var any_zero := false
		for n in nodes:
			if float(n["charge"]) <= 0.0:
				any_zero = true
		if seal_strength() <= 0.12 or (any_zero and seal_strength() < 0.3):
			end_season("ruin", "seal", hearts.blame_for("seal"))


## The single way a Season ends. kind is "descent" or "ruin". For a ruin, cause may be one of
## RUINS' keys, or any text from another system (e.g. the fire thread's own cause text).
func end_season(kind: String, cause: String, blame: String) -> void:
	if ended:
		return
	ended = true
	state = "ended"
	if sim.get("director") != null:
		sim.director.season_over()
	var title := "Descent"
	var line := "Everybody is walk down mountain. Knees is complain. Season is finish."
	var cause_key := cause
	if kind == "ruin":
		if RUINS.has(cause):
			title = RUINS[cause]["title"]
			line = RUINS[cause]["line"]
		else:
			title = "Ruin"
			line = cause
			cause_key = "other"
	ending = {"kind": kind, "cause": cause_key, "cause_text": cause, "title": title, "line": line, "blame": blame,
		"day": sim.day(), "time": sim.minute_of_day()}
	for d in sim.cast:
		if fates.has(d.id):
			continue
		var hf: String = hearts.fate_of(d)
		if hf != "":
			fates[d.id] = hf
		elif kind == "ruin":
			fates[d.id] = "fell in the ruin" if d.is_down() else "fled the ruin"
		else:
			fates[d.id] = "left behind"
	hearts.finalize(kind)
	var blame_txt := "" if blame == "" else " The Chronicle blames %s." % blame
	sim.log_event("[color=#ffd070][b]THE SEASON ENDS: %s.[/b][/color] %s%s" % [title, line, blame_txt], true)
	if sim.has_method("on_season_ended"):
		sim.on_season_ended(kind, cause_key)
	add_moment("%s. %s" % [title, line], 1.0, "ruin" if kind == "ruin" else "descent", [])
	var chron = sim.get("chronicle")
	if chron != null and chron.has_method("show"):
		chron.show(chronicle_data())
	else:
		_show_scroll()


func add_moment(text: String, weight: float, kind: String, who: Array) -> void:
	moments.append({"day": sim.day(), "time": sim.minute_of_day(), "text": text, "weight": weight, "kind": kind, "who": who})
	if sim.get("conversations") != null:
		sim.conversations.news.from_season(kind, who, text)


func chronicle_data() -> Dictionary:
	var lives: Array = []
	for d in sim.cast:
		lives.append({"id": d.id, "name": d.full_title(), "rank": d.rank, "fate": fates.get(d.id, "")})
	var escorts = sim.elders.escorts
	if escorts != null:
		for id in escorts.settlements:
			var settled = sim.by_id[id]
			lives.append({"id": id, "name": settled.full_title(), "rank": settled.rank, "fate": escorts.settlements[id]})
		for d in escorts.away_members():
			lives.append({"id": d.id, "name": d.full_title(), "rank": d.rank, "fate": "away on escort duty"})
	var top: Array = moments.duplicate()
	top.sort_custom(func(a, b): return float(a["weight"]) > float(b["weight"]))
	return {"ending": ending.get("kind", ""), "cause": ending.get("cause", ""), "title": ending.get("title", ""),
		"line": ending.get("line", ""), "blame": ending.get("blame", ""), "day": ending.get("day", sim.day()),
		"length_days": length_days, "favour": favour, "seal": seal_strength(),
		"lives": lives, "hearts": hearts.chronicle_rows(), "moments": top.slice(0, 12),
		"storylines": sim.director.summary() if sim.get("director") != null else ""}


# ---------------------------------------------------------------- disciples' extra goals

func extra_candidates(d) -> Array:
	var c: Array = []
	if ended:
		return c
	c.append_array(hearts.candidates(d))
	if sim.get("visitors") != null:
		c.append_array(sim.visitors.candidates(d))
	if state == "bell" and not fates.has(d.id) and not hearts.held(d):
		c.append({"key": "season:descend", "score": 1.3})
	var room := burning_room_found()
	if room != "" and sim.get("env") == null:   # with the real fire system, scripts/env/env_reactions.gd handles fire-fighting
		var brave: float = 0.6 * d.tv("courage") + 0.3 * d.tv("diligence") + (0.3 if d.role == "prior" else 0.0)
		if sim.map.room_at(d.tile) == room and brave < 0.45:
			c.append({"key": "season:flee", "score": 1.16})
		elif brave >= 0.45 and d.health() > 0.4:
			c.append({"key": "season:bucket:" + room, "score": 1.12})
	if d.role == "incense" and _external_array() == null and state == "living":
		var m: float = sim.minute_of_day()
		var w := weakest_node()
		if m >= 435.0 and m < 1020.0 and node_charge(w) < 0.7:
			c.append({"key": "season:tend:%d" % w, "score": 0.93})
	return c


func plan_for(d, key: String) -> Array:
	if key.begins_with("season:v:") and sim.get("visitors") != null:
		return sim.visitors.plan_for(d, key)
	if key.begins_with("season:h:") or key == "season:defend" or key == "season:hide" or key == "season:confined" or key == "season:banished":
		return hearts.plan_for(d, key)
	if key == "season:descend":
		var steps: Array = []
		if not in_gate_zone(d.tile) and d.tv("greed") > 0.3:
			steps.append({"walk": d.bed_tile, "text": "Running to grab belongings"})
			steps.append({"act": "pack", "mins": 4.0, "text": "Stuffing belongings into a bundle"})
		steps.append({"walk": _gate_spot(d), "text": "Hurrying to the Mountain Gate"})
		steps.append({"act": "wait_gate", "mins": BELL_MINUTES + 30.0, "text": "Waiting at the Mountain Gate to descend"})
		return steps
	if key == "season:flee":
		return [{"walk": sim.map.random_courtyard_tile(rng), "text": "Fleeing the smoke"},
			{"act": "cough", "mins": 15.0, "text": "Coughing in the courtyard"}]
	if key.begins_with("season:bucket:"):
		var room := key.substr(14)
		if not fires.has(room):
			return []
		var doors: Array = sim.map.rooms[room]["doors"]
		var door: Vector2i = doors[d.id % doors.size()]
		return [{"walk": sim.map.WELL_SIDE, "text": "Running for a bucket"},
			{"act": "draw_water", "mins": 1.5, "text": "Hauling water from the well"},
			{"walk": door, "text": "Running a bucket to the %s" % sim.map.room_name(room)},
			{"act": "throw_water", "mins": 1.0, "text": "Throwing water on the flames", "done": douse.bind(room, d)}]
	if key.begins_with("season:tend:"):
		var i := int(key.substr(12))
		return [{"walk": node_tile(i), "text": "Carrying spirit stones to the %s" % node_name(i)},
			{"act": "inscribe", "mins": 20.0, "text": "Re-cutting the inscriptions on the %s" % node_name(i), "done": tend_node.bind(i, d)}]
	return []


func describe_extra(d) -> String:
	var s := ""
	if fates.has(d.id):
		s += "[b]Season fate:[/b] %s\n" % fates[d.id]
	s += hearts.describe(d, sim.all_seeing)
	return s


# ---------------------------------------------------------------- HUD and the end scroll

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 5
	add_child(_hud_layer)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.06, 0.05, 0.82)
	sb.border_color = Color(0.7, 0.5, 0.2, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.position = Vector2(10, 150)
	_hud_layer.add_child(p)
	_hud_panel = p
	var row := HBoxContainer.new()
	p.add_child(row)
	_hud = Label.new()
	_hud.add_theme_font_size_override("font_size", 14)
	row.add_child(_hud)
	var close := Button.new()
	close.text = "x"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func(): p.visible = false)
	row.add_child(close)


func hud_text() -> String:
	var s := ""
	if state == "bell":
		var left := maxf(0.0, bell_end - sim.total_minutes)
		var at_gate := 0
		for d in sim.cast:
			if in_gate_zone(d.tile):
				at_gate += 1
		s = "THE GREAT BELL IS RINGING · incense left %d:%02d · at the gate %d/%d" % [int(left / 60.0), int(left) % 60, at_gate, sim.cast.size()]
	elif state == "ended":
		s = "The Season is over: %s" % ending.get("title", "")
	else:
		s = "Season: Day %d of %d · the Great Bell rings on Day %d for %s" % [sim.day(), length_days, length_days, close_reason.get("text", "")]
	s += "\nGuardian Array: %s · Heaven: %s" % [seal_word(), favour_word()]
	if sim.all_seeing:
		s += "  (seal %.2f, favour %.2f)" % [seal_strength(), favour]
	var room := burning_room_found()
	if room != "":
		s += "\nFIRE in the %s!" % sim.map.room_name(room)
	var extra: String = hearts.hud_line(sim.all_seeing)
	if extra != "":
		s += "\n" + extra
	return s


func _show_scroll() -> void:
	if _hud_layer == null:
		return
	_scroll = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.89, 0.78, 0.98)
	sb.border_color = Color(0.35, 0.2, 0.1)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(18)
	_scroll.add_theme_stylebox_override("panel", sb)
	_scroll.set_anchors_preset(Control.PRESET_CENTER)
	_scroll.offset_left = -360
	_scroll.offset_right = 360
	_scroll.offset_top = -320
	_scroll.offset_bottom = 320
	_hud_layer.add_child(_scroll)
	var v := VBoxContainer.new()
	_scroll.add_child(v)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_theme_color_override("default_color", Color(0.12, 0.08, 0.05))
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 15)
	r.text = chronicle_text()
	v.add_child(r)
	var h := HBoxContainer.new()
	v.add_child(h)
	var again := Button.new()
	again.text = "New Season (R)"
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func(): sim.new_season())
	h.add_child(again)
	var close := Button.new()
	close.text = "Look at the temple"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): _scroll.visible = false)
	h.add_child(close)


func chronicle_text() -> String:
	var data := chronicle_data()
	var s := "[center][b]THE CHRONICLE OF THIS SEASON[/b]\n[i]%s[/i]\n%s[/center]\n\n" % [data["title"], data["line"]]
	if data["blame"] != "":
		s += "Blame: [b]%s[/b]\n" % data["blame"]
	s += "The Season lasted %d days.\n\n[b]Lives[/b]\n" % int(data["day"])
	for l in data["lives"]:
		s += "  %s (%s): %s\n" % [l["name"], l["rank"], l["fate"]]
	s += "\n[b]Hidden hearts[/b]\n"
	if (data["hearts"] as Array).is_empty():
		s += "  None. Everybody is honest this Season. Suspicious.\n"
	for h in data["hearts"]:
		s += "  [b]%s[/b], %s%s: %s\n" % [h["title"], h["who_name"], " (exposed)" if h["exposed"] else " (never caught)", h["fate"]]
		for g in h["goals"]:
			s += "      %s %s\n" % ["[color=#2a7a2a]done[/color]" if g["done"] else "[color=#8a2a2a]failed[/color]", g["text"]]
	s += "\n[b]Moments[/b]\n"
	for m in data["moments"]:
		s += "  Day %d: %s\n" % [int(m["day"]), m["text"]]
	return s


func _process(delta: float) -> void:
	_t += delta
	if _hud != null and sim != null:
		_hud.text = hud_text()
		var covered: bool = (sim.ui != null and sim.ui.kungfu.visible) or (sim.battle_sim != null and sim.battle_sim.is_open())
		_hud_layer.visible = (sim.mode == null or sim.mode._conversation_panel == null) and not covered   # it would cover their windows
		# Sit just under the clock panel wherever it ends up.
		if sim.ui != null and sim.ui.clock != null and sim.ui.clock.get_parent() != null:
			var top: Control = sim.ui.clock.get_parent().get_parent()
			_hud_panel.position.y = top.get_global_rect().end.y + 6.0
	queue_redraw()


func _draw() -> void:
	if sim == null or sim.map == null:
		return
	var font := ThemeDB.fallback_font
	var ts := float(TempleMap.TILE)
	# Fallback Array stones: a little pillar with a blue glow for its charge.
	for n in nodes:
		var p: Vector2 = sim.map.tile_center(n["tile"])
		var c: float = n["charge"]
		draw_circle(p, 7.0 + 5.0 * c, Color(0.3, 0.6, 1.0, 0.15 + 0.25 * c * (0.7 + 0.3 * sin(_t * 2.0))))
		draw_rect(Rect2(p + Vector2(-4, -10), Vector2(8, 16)), Color(0.45, 0.45, 0.5))
		draw_line(p + Vector2(0, -8), p + Vector2(0, 4), Color(0.4, 0.8, 1.0, c), 2.0)
	# Burning and burned rooms.
	for room in burned.keys():
		var r: Rect2i = sim.map.rooms[room]["rect"]
		draw_rect(Rect2(Vector2(r.position) * ts, Vector2(r.size) * ts), Color(0.05, 0.04, 0.03, 0.6))
	for room in fires.keys():
		var r: Rect2i = sim.map.rooms[room]["rect"]
		var inten: float = fires[room]["i"]
		draw_rect(Rect2(Vector2(r.position) * ts, Vector2(r.size) * ts), Color(0.3, 0.3, 0.3, 0.25 * inten))
		var n := int(inten * float(r.size.x * r.size.y) * 0.5)
		for k in n:
			var tx := r.position.x + 1 + (k * 7 + 3) % maxi(1, r.size.x - 2)
			var ty := r.position.y + 1 + (k * 5 + 1) % maxi(1, r.size.y - 2)
			var fp := Vector2(tx, ty) * ts + Vector2(ts * 0.5, ts * 0.6)
			var flick := 0.7 + 0.3 * sin(_t * 9.0 + float(k))
			draw_colored_polygon(PackedVector2Array([fp + Vector2(-7, 6), fp + Vector2(0, -14 * flick), fp + Vector2(7, 6)]), Color(1.0, 0.5, 0.1, 0.85))
			draw_colored_polygon(PackedVector2Array([fp + Vector2(-3, 6), fp + Vector2(0, -6 * flick), fp + Vector2(3, 6)]), Color(1.0, 0.9, 0.3, 0.9))
	hearts.draw_marks(self, font, _t)
