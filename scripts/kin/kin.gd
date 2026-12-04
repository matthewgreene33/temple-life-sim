extends Node2D
## Kin: everything that follows a disciple up the mountain from outside the temple.
##   ghosts.gd   §27  rare ghosts with unfinished business
##   letters.gd  §28  letters from home: news, debts, marriages, requests, pressure, forgeries
##   feuds.gd    §29  family links, feuds inside the temple, escalation and reconciliation
## Families themselves come from family_source.gd (a stub until the world clan generator lands).
##
## main.gd only needs four calls: setup() once, step(m) every sim step, new_day() after its own
## day rollover, and describe(d) for the inspect panel. Anything that kills somebody should call
## report_death(d, cause, killer); deaths are also noticed if a disciple gets `dead = true`.
## Ghosts are drawn by this node, so it should be added after the cast (it draws on top).

const FamilySource = preload("res://scripts/kin/family_source.gd")
const Ghosts = preload("res://scripts/kin/ghosts.gd")
const Letters = preload("res://scripts/kin/letters.gd")
const Feuds = preload("res://scripts/kin/feuds.gd")
const TempleMap = preload("res://scripts/temple_map.gd")

const GATE := Vector2i(21, 28)

var sim
var rng := RandomNumberGenerator.new()
var families
var ghosts
var letters
var feuds
var state := {}            # person id -> per-person kin state
var away: Array = []       # {d, back_day, reason}
var gone := {}             # id -> {d, reason, day}: left for good (married, eloped, fled)
var dead := {}             # id -> {d, cause, killer, day}
var _hour_timer := 0.0
var _ten_timer := 0.0


func setup(s) -> void:
	sim = s
	z_index = 20
	rng.seed = int(sim.season_seed) * 7919 + 17
	families = FamilySource.new(sim, int(sim.season_seed) * 31 + 5)
	ghosts = Ghosts.new()
	letters = Letters.new()
	feuds = Feuds.new()
	for sub in [ghosts, letters, feuds]:
		sub.kin = self
		sub.sim = sim
		sub.rng = rng
	var people := everyone()
	for d in people:
		st(d)
	families.seed_links(people)
	for d in people:
		var f: Dictionary = families.family_of(d)
		# One purse: family silver and the coins in a disciple's sleeve are the same money.
		d.coins = int(round(float(f.get("wealth", 0.5)) * 6.0)) + 1
	feuds.setup()
	letters.setup()
	ghosts.setup()


## Everyone with a family: the cast, plus a player character if one exists and isn't in the cast.
func everyone() -> Array:
	var out: Array = sim.cast.duplicate()
	var p = sim.get("player")
	if p is Object and not out.has(p) and p.get("surname") != null:
		out.append(p)
	return out


func st(d) -> Dictionary:
	if not state.has(d.id):
		state[d.id] = {"silver": 2, "debt": 0, "debt_family": "", "blessing": 0.0, "blessing_days": 0,
			"knows": {}, "writing": null, "letters_in": [], "next_letter": 0, "goal": "", "goal_until": 0,
			"wedding": "", "haunted_by": -1, "fear": 0.0}
	return state[d.id]


func present(d) -> bool:
	return d != null and sim.cast.has(d) and not dead.has(d.id)


func alive(d) -> bool:
	return d != null and not dead.has(d.id) and d.get("dead") != true


func able(d) -> bool:
	return present(d) and not d.down and d.fight == null


## Ghost hours: from dusk (evening free time) until the morning bell.
func is_night() -> bool:
	var m: float = sim.minute_of_day()
	return m >= 1170.0 or m < 300.0


func tv(d, t: String) -> float:
	if d.has_method("tv"):
		return d.tv(t)
	return 0.5


func memo(d, text: String, salience: float) -> void:
	if d.has_method("add_memory"):
		d.add_memory(text, salience)


func mood(d, delta: float) -> void:
	if d.get("mood") != null:
		d.mood = clampf(float(d.mood) + delta, -1.0, 1.0)


func link(d) -> String:
	if sim.cast.has(d):
		return sim.link(d)
	return "[b]%s[/b]" % d.short_name()


func feed(text: String, public: bool) -> void:
	sim.log_event(text, public)


func notice(kind: String, title: String, by: String, text: String) -> void:
	sim.notices.append({"kind": kind, "title": title, "by": by, "text": text})
	sim.notices_version += 1


## The Chronicle (§1) belongs to another system; write to it if it is there.
func chronicle(text: String) -> void:
	var c = sim.get("chronicle")
	if c is Object and c.has_method("add"):
		c.add(text)
	elif sim.has_method("chronicle_add"):
		sim.chronicle_add(text)


## Tells another system something happened, if it is listening (e.g. the Discipline Hall).
func notify(what: String, data: Dictionary) -> void:
	for nm in ["discipline", "chronicle", "rituals"]:
		var o = sim.get(nm)
		if o is Object and o.has_method("on_kin_event"):
			o.on_kin_event(what, data)


func gate_tile() -> Vector2i:
	if sim.map.walkable(GATE):
		return GATE
	return sim.map.BOARD_FRONT


func is_ghost_month() -> bool:
	if sim.has_method("is_ghost_month"):
		return bool(sim.is_ghost_month())
	for nm in ["rituals", "calendar"]:
		var o = sim.get(nm)
		if o is Object and o.has_method("is_ghost_month"):
			return bool(o.is_ghost_month())
	return false


## How much the temple's god draws or repels ghosts (pantheon.md §4).
func ghost_affinity() -> float:
	var mult := 1.0
	var god = sim.get("god")
	if god is Dictionary:
		var domains: Array = god.get("domains", [])
		if domains.has("death") or domains.has("ancestors"):
			mult *= 1.75
		if domains.has("bell"):
			mult *= 0.35
	if sim.focus.get("id", "") == "bell":
		mult *= 0.35
	return mult


## Liked people get a posted goodbye (§25).
func liked(d) -> bool:
	var friends := 0
	for o in sim.cast:
		if o != d and float(o.rel_to(d.id)["affection"]) >= 0.25:
			friends += 1
	return friends >= 2


## Someone leaves the temple. days <= 0 means for good.
func depart(d, reason: String, days: int) -> void:
	if not present(d) or d.fight != null:
		return
	d._abort()
	sim.cast.erase(d)
	d.visible = false
	d.set_process(false)
	if sim.selected == d:
		sim.select(null)
	if days > 0:
		away.append({"d": d, "back_day": sim.day() + days, "reason": reason})
		feed("%s walks down through the Mountain Gate (%s). Back in %d days, they say." % [link(d), reason, days], true)
	else:
		gone[d.id] = {"d": d, "reason": reason, "day": sim.day()}
		feed("[b]%s leaves the temple for good[/b] (%s)." % [link(d), reason], true)
		chronicle("Day %d: %s left the temple (%s)." % [sim.day(), d.full_title(), reason])
		if liked(d):
			notice("farewell", "FAREWELL", "friends of " + d.short_name(),
				"FAREWELL to %s, who is leave us (%s). Road is long, heart is longer. Please write." % [d.full_title(), reason])
			feed("Friends gather at the gate to see %s off. Someone cries and says it is the incense." % d.short_name(), true)
			for o in sim.cast:
				if float(o.rel_to(d.id)["affection"]) >= 0.25:
					mood(o, -0.15)
					memo(o, "Said goodbye to %s at the gate." % d.short_name(), 0.6)


func _return(entry: Dictionary) -> void:
	var d = entry["d"]
	if dead.has(d.id):
		return
	d.tile = gate_tile()
	d.path.clear()
	d.plan.clear()
	d.visible = true
	d.set_process(true)
	sim.cast.append(d)
	feed("%s comes back up the mountain, dusty and tired (%s)." % [link(d), entry["reason"]], true)
	letters.on_returned(d, entry)


## Anything that kills a person calls this. cause: "beast", "duel", "murder", "poison", "fire",
## "illness", "accident", "execution" ... killer may be null. witnesses = people who saw it.
func report_death(d, cause: String, killer = null, witnesses: Array = []) -> void:
	if d == null or dead.has(d.id):
		return
	dead[d.id] = {"d": d, "cause": cause, "killer": killer, "day": sim.day(), "witnesses": witnesses,
		"room": sim.map.room_at(d.tile), "tile": d.tile}
	feuds.on_death(d, cause, killer)
	ghosts.on_death(d, cause, killer, witnesses)


func step(m: float) -> void:
	# Deaths reported by other systems the lazy way: a `dead` flag, or someone vanished while down.
	for d in sim.cast:
		if d.get("dead") == true and not dead.has(d.id):
			report_death(d, String(d.get("death_cause")) if d.get("death_cause") != null else "unknown", d.get("killer"))
	_ten_timer -= m
	if _ten_timer <= 0.0:
		_ten_timer = 10.0
		ghosts.tick10()
		feuds.tick10()
		letters.tick10()
	_hour_timer -= m
	if _hour_timer <= 0.0:
		_hour_timer = 60.0
		feuds.tick_hour()
	letters.step(m)
	ghosts.step(m)
	feuds.step(m)
	# Blessings from settled ghosts: extra Fortune after morning prayer has set the day's value.
	if sim.minute_of_day() >= 362.0 and sim._once("kin_blessings"):
		for d in sim.cast:
			var s := st(d)
			if int(s["blessing_days"]) > 0:
				d.fortune += float(s["blessing"])
				s["blessing_days"] = int(s["blessing_days"]) - 1
				feed("%s feels a ghost's blessing: Fortune +%d%% today." % [link(d), int(float(s["blessing"]) * 100.0)], false)


func new_day() -> void:
	for entry in away.duplicate():
		if sim.day() >= int(entry["back_day"]):
			away.erase(entry)
			_return(entry)
	letters.new_day()
	feuds.new_day()
	ghosts.new_day()


# ---------------------------------------------------------------- drawing ghosts

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if ghosts == null:
		return
	var font := ThemeDB.fallback_font
	var night := is_night()
	var t := Time.get_ticks_msec() / 1000.0
	for g in ghosts.list:
		if g["state"] == "settled":
			continue
		if not night and not sim.all_seeing:
			continue
		var a := 0.55 if night else 0.18
		if g["state"] == "poltergeist":
			a += 0.15
		var p: Vector2 = sim.map.tile_center(g["tile"]) + Vector2(sin(t * 1.3 + g["id"]) * 4.0, sin(t * 2.1 + g["id"]) * 3.0 - 6.0)
		# Ghost palette (disciple-sprites.md §5): pale blue-green, no feet, a trailing wisp.
		var body := Color(0.62, 0.92, 0.88, a)
		if g["state"] == "poltergeist":
			body = Color(0.75, 0.75, 1.0, a)
		draw_circle(p + Vector2(0, 2), 10, body)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-10, 4), p + Vector2(10, 4), p + Vector2(4, 22), p + Vector2(-2, 16), p + Vector2(-6, 24)]), body)
		draw_circle(p + Vector2(0, -10), 6.5, Color(0.85, 1.0, 0.97, a))
		draw_circle(p + Vector2(-2, -11), 1.2, Color(0.1, 0.2, 0.25, a))
		draw_circle(p + Vector2(2, -11), 1.2, Color(0.1, 0.2, 0.25, a))
		if sim.all_seeing or not g["seen_by"].is_empty():
			draw_string(font, p + Vector2(-40, 36), "ghost of " + g["given"], HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color(0.8, 1, 0.95, minf(1.0, a + 0.3)))


# ---------------------------------------------------------------- watch-mode nudges (§24b)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_G:
			sim.mode.act("nudge", ["kin:ghost"])
			get_viewport().set_input_as_handled()
		KEY_L:
			sim.mode.act("nudge", ["kin:letter"])
			get_viewport().set_input_as_handled()
		KEY_K:
			sim.mode.act("nudge", ["kin:feud"])
			get_viewport().set_input_as_handled()


## Watch-mode nudges, through sim.nudge() so saved Seasons replay them.
func nudge(what: String, _a: Array) -> void:
	match what:
		"ghost":
			ghosts.nudge()
		"letter":
			letters.nudge()
		"feud":
			feuds.nudge()


# ---------------------------------------------------------------- inspect panel

func describe(d) -> String:
	var s := "\n[b]Family[/b]\n"
	var f: Dictionary = families.family_of(d)
	s += "  The %s family of %s: %s.\n" % [f.get("surname", d.surname), f.get("region", d.home), f.get("trade", "?")]
	if sim.all_seeing:
		var rels: Array = []
		for r in f.get("relatives", []):
			rels.append("%s (%s)" % [r["name"], r["relation"]])
		if not rels.is_empty():
			s += "  Relatives: %s\n" % ", ".join(PackedStringArray(rels))
		s += "  They expect: %s\n" % f.get("expectation", "")
		var ks := st(d)
		s += "  Silver: %d%s\n" % [int(d.coins), ("   [color=#ff8080]family debt: %d[/color]" % int(ks["debt"])) if int(ks["debt"]) > 0 else ""]
		if String(ks["goal"]) != "":
			s += "  Goal from home: %s\n" % ks["goal"]
	s += feuds.describe_links(d)
	s += letters.describe(d)
	s += ghosts.describe(d)
	return s
