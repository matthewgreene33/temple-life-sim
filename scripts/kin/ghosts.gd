extends RefCounted
## Ghosts (systems-map.md §27). Rare on purpose.
##
## - Only 2% of deaths become ghosts (6% in Ghost Month, §30d), and only when the dead person has
##   a reason to haunt: an unjust death, a strong grudge, a secret, an unsent letter, someone they
##   loved still here, or an unfinished goal. The temple's god scales the odds (pantheon.md §4).
## - A ghost lingers with unfinished business. It is seen mostly at night, more easily by the pious.
##   Sceptics need to see it twice before they believe.
## - Someone who believes may take up the business. Settled, the ghost moves on with a blessing for
##   the helper (Fortune, a dream that teaches a technique, a pointer to hidden treasure).
## - Left unsettled it grows angry and becomes a poltergeist: thrown objects, cold rooms, slammed
##   doors, incense blown out.
## - A murdered ghost haunting someone is a clue for the Discipline Hall, but "the ghost told me"
##   is not accepted as proof without something else.

const Why = preload("res://scripts/why/why.gd")
const BASE_CHANCE := 0.02
const GHOST_MONTH_CHANCE := 0.06

const OLD_SURNAMES := ["Mo", "Ge", "Shi", "Fang", "Ren", "Yao", "Kong", "Cao", "Jiang", "Du"]
const OLD_GIVEN := ["Heng", "Rou", "Sheng", "Yue", "Qiu", "Wan", "Lin", "Ji", "Zhu", "Xian"]
const OLD_DEATHS := [
	{"reason": "secret", "business": "guide", "room": "woodshed",
		"text": "died of a fever forty winters ago, with silver hidden where nobody looked",
		"item": "a dead disciple's silver ingot", "where": "under the floor of the Woodshed"},
	{"reason": "secret", "business": "guide", "room": "buddha_hall",
		"text": "fell from the roof while hiding something precious in the rafters",
		"item": "an old jade amulet wrapped in oilcloth", "where": "in the rafters of the main hall"},
	{"reason": "letter", "business": "deliver", "room": "west_dorm",
		"text": "died in the great snow with a letter to their family half finished"},
	{"reason": "unjust", "business": "reveal", "room": "courtyard",
		"text": "was expelled for stealing the temple's silver bowl, and died on the road. They did not take it"},
	{"reason": "goal", "business": "finish", "room": "east_dorm",
		"text": "never finished copying the Diamond Sutra before the coughing sickness took them"},
	{"reason": "goal", "business": "finish", "room": "courtyard",
		"text": "died on the ninety-ninth day of a hundred-day horse stance"},
]

var kin
var sim
var rng: RandomNumberGenerator
var list: Array = []          # active and settled ghosts
var past_dead: Array = []     # the temple's old dead, rolled once per Season
var _next_id := 1
var _night_logged := {}


func setup() -> void:
	# The temple has its old dead. Each gets the same rare roll as anyone else.
	var picks: Array = OLD_DEATHS.duplicate()
	for i in picks.size():
		var od: Dictionary = picks[i]
		var sn: String = OLD_SURNAMES[rng.randi_range(0, OLD_SURNAMES.size() - 1)]
		if od["business"] == "deliver" and not sim.cast.is_empty():
			# The letter was to a family with someone here now.
			sn = sim.cast[rng.randi_range(0, sim.cast.size() - 1)].surname
		var entry := od.duplicate()
		entry["surname"] = sn
		entry["given"] = OLD_GIVEN[rng.randi_range(0, OLD_GIVEN.size() - 1)]
		past_dead.append(entry)
		if rng.randf() < _chance():
			_raise_past(entry)


func _chance() -> float:
	var c := GHOST_MONTH_CHANCE if kin.is_ghost_month() else BASE_CHANCE
	return c * kin.ghost_affinity()


func active() -> Array:
	return list.filter(func(g): return g["state"] != "settled")


# ---------------------------------------------------------------- becoming a ghost

## Why this person might haunt, strongest first. Empty means they rest in peace, no roll at all.
func reasons_for(d, cause: String, killer) -> Array:
	var out: Array = []
	if killer != null and cause not in ["duel", "beast", "illness", "accident"]:
		out.append({"reason": "unjust", "business": "expose", "target": killer.id,
			"why": "was %s by %s" % ["poisoned" if cause == "poison" else "killed", killer.short_name()]})
	elif cause in ["framed", "execution"]:
		out.append({"reason": "unjust", "business": "reveal", "target": -1, "why": "died for something they did not do"})
	var worst = null
	var worst_g := 0.5
	for oid in d.rel.keys():
		var g: float = float(d.rel[oid]["grudge"])
		if g >= worst_g and kin.present(sim.by_id.get(oid)):
			worst_g = g
			worst = sim.by_id[oid]
	if worst != null:
		out.append({"reason": "grudge", "business": "haunt", "target": worst.id,
			"why": "never forgave %s" % worst.short_name()})
	# Only the actual thief knows the hiding place. Having a victim in
	# mind, or carrying something when dying, is not a completed concealment.
	for rec in sim.crime.thefts:
		if rec.thief != d.id or rec.resolved or not rec.has("hidden_at"):
			continue
		if sim.crime.keepsake_at(rec.item,rec.hidden_at.container):
			out.append({"reason":"secret", "business":"guide", "target":rec.victim,
				"item":rec.item, "site":rec.hidden_at.duplicate(), "why":"took %s and hid it" % rec.item.name})
			break
	if kin.letters.forged_by(d) != null:
		out.append({"reason": "secret", "business": "reveal", "target": -1, "why": "forged a letter and never confessed"})
	var ks: Dictionary = kin.st(d)
	if ks["writing"] != null:
		out.append({"reason": "letter", "business": "deliver", "target": -1, "letter": ks["writing"],
			"why": "never sent their letter home"})
	var dearest = null
	var best_a := 0.5
	for oid in d.rel.keys():
		var a: float = float(d.rel[oid]["affection"])
		if a >= best_a and kin.present(sim.by_id.get(oid)):
			best_a = a
			dearest = sim.by_id[oid]
	if dearest != null:
		out.append({"reason": "loved", "business": "watch_over", "target": dearest.id,
			"why": "could not leave %s behind" % dearest.short_name()})
	if int(ks["debt"]) > 0 or (d.fighting < 0.9 and d.tv("diligence") > 0.75):
		out.append({"reason": "goal", "business": "finish", "target": -1,
			"why": "never paid the family's debt" if int(ks["debt"]) > 0 else "never mastered their sword form"})
	return out


func on_death(d, cause: String, killer, witnesses: Array) -> void:
	var reasons := reasons_for(d, cause, killer)
	if reasons.is_empty():
		kin.feed("%s had no reason to linger. They rest." % kin.link(d), false)
		return
	var c := _chance()
	if rng.randf() >= c:
		kin.feed("The dead do not always rest easy, but %s does. (%d%% ghost roll failed; reason was: %s.)" % [kin.link(d), int(c * 100.0), reasons[0]["why"]], false)
		return
	_raise(d, reasons[0], witnesses)


func _raise(d, r: Dictionary, witnesses: Array = []) -> Dictionary:
	var info: Dictionary = kin.dead.get(d.id, {})
	var room: String = info.get("room", d.dorm)
	if r["business"] == "haunt" or r["business"] == "expose" or r["business"] == "watch_over":
		var t = sim.by_id.get(r["target"])
		if t != null:
			room = t.dorm
	elif r["business"] == "guide":
		room = sim.map.room_at(r.site.tile) if r.has("site") else room
	var g := {"id": _next_id, "of": d.id, "name": d.short_name(), "given": d.given_name, "surname": d.surname,
		"reason": r["reason"], "business": r["business"], "why": r["why"], "target": int(r.get("target", -1)),
		"item": r.get("item"), "letter": r.get("letter"), "room": room, "tile": _room_tile(room),
		"state": "lingering", "anger": 0.25 if r["reason"] in ["unjust", "grudge"] else 0.0,
		"seen_by": {}, "believers": {}, "helper": -1, "nights": 0, "witnesses": witnesses, "past": false,
		"refused_by_prior": false, "where": ""}
	if r.has("site"):
		g.site = r.site.duplicate()
	_next_id += 1
	list.append(g)
	kin.feed("[b]%s does not rest.[/b] Their ghost lingers in the %s: they %s." % [kin.link(d), sim.map.room_name(room), r["why"]], false)
	kin.chronicle("Day %d: the ghost of %s began to walk." % [sim.day(), d.short_name()])
	return g


func _raise_past(entry: Dictionary) -> Dictionary:
	var target := -1
	if entry["business"] == "deliver":
		for d in sim.cast:
			if d.surname == entry["surname"]:
				target = d.id
	var g := {"id": _next_id, "of": -1, "name": "%s %s" % [entry["surname"], entry["given"]], "given": entry["given"],
		"surname": entry["surname"], "reason": entry["reason"], "business": entry["business"], "why": entry["text"],
		"target": target, "item": null, "letter": null, "room": entry["room"], "tile": _room_tile(entry["room"]),
		"state": "lingering", "anger": 0.1, "seen_by": {}, "believers": {}, "helper": -1, "nights": 0,
		"witnesses": [], "past": true, "refused_by_prior": false, "where": entry.get("where", "")}
	if entry.has("item"):
		var container := "cache:ghost:%d" % _next_id
		g.site = {"tile":g.tile, "name":entry.where, "container":container}
		sim.item_world.add_container(container,"hidden",-1,{"name":entry.where, "place":str(g.tile)})
		g["item"] = {"id": 90000 + _next_id, "name": entry["item"], "value": 5, "owner": -1,
			"mark": "a seal nobody alive remembers", "location": entry["where"], "missed": false}
		if not sim.register_legacy_item(g.item, container):
			return {}
	_next_id += 1
	list.append(g)
	kin.feed("[b]An old ghost stirs.[/b] %s %s. Their ghost walks the %s." % [g["name"], entry["text"], sim.map.room_name(entry["room"])], false)
	return g


## Watch-mode nudge: raise a ghost now (a recent death that had a reason, else an old one).
func nudge() -> void:
	for id in kin.dead.keys():
		var d = kin.dead[id]["d"]
		if list.any(func(g): return g["of"] == id):
			continue
		var rs := reasons_for(d, kin.dead[id]["cause"], kin.dead[id]["killer"])
		if not rs.is_empty():
			_raise(d, rs[0], kin.dead[id]["witnesses"])
			kin.feed("(Nudge) The ghost of %s rises." % d.short_name(), true)
			return
	var unused: Array = past_dead.filter(func(e): return not list.any(func(g): return g["past"] and g["name"] == "%s %s" % [e["surname"], e["given"]]))
	if unused.is_empty():
		kin.feed("(Nudge) The temple's dead are all already walking or at rest.", true)
		return
	var g := _raise_past(unused[rng.randi_range(0, unused.size() - 1)])
	if g.is_empty():
		return
	kin.feed("(Nudge) Something cold moves in the %s tonight." % sim.map.room_name(g["room"]), true)


func _room_tile(room: String) -> Vector2i:
	if sim.map.rooms.has(room):
		var r: Rect2i = sim.map.rooms[room]["rect"]
		for _i in 30:
			var t := Vector2i(rng.randi_range(r.position.x + 1, r.end.x - 2), rng.randi_range(r.position.y + 1, r.end.y - 2))
			if sim.map.walkable(t):
				return t
		return r.get_center()
	return sim.map.random_courtyard_tile(rng)


# ---------------------------------------------------------------- the night

func step(_m: float) -> void:
	# Helpers do the ghost's business in the afternoon free time.
	if sim.minute_of_day() >= 800.0 and sim.minute_of_day() < 1000.0 and sim._once("kin_ghost_settle"):
		try_settle_all()


func tick10() -> void:
	if not kin.is_night():
		return
	for g in active():
		_drift(g)
		_sightings(g)
		_haunt_target(g)
		if g["state"] == "poltergeist" and rng.randf() < 0.05:
			_poltergeist(g)


func _drift(g: Dictionary) -> void:
	var t = sim.by_id.get(g["target"])
	if g["business"] in ["haunt", "expose", "watch_over"] and t != null and kin.present(t):
		g["tile"] = t.bed_tile + Vector2i(rng.randi_range(-1, 1), 1)
		g["room"] = t.dorm
	elif rng.randf() < 0.2:
		# Restless: drifts out of its own room for a while (dorms, the courtyard, the hall).
		var rooms: Array = ["courtyard", "west_dorm", "east_dorm", "buddha_hall", g["room"]]
		g["tile"] = _room_tile(rooms[rng.randi_range(0, rooms.size() - 1)])
	elif rng.randf() < 0.4:
		g["tile"] = _room_tile(g["room"])


func _sense(d) -> float:
	var s: float = 0.08 + 0.3 * kin.tv(d, "piety")
	if d.get("spirit_sense") == true or d.get("yaoguai") == true:
		s += 0.35
	if kin.is_ghost_month():
		s += 0.1
	return s


func _sightings(g: Dictionary) -> void:
	for d in sim.cast:
		if d.down:
			continue
		var dist: int = absi(d.tile.x - g["tile"].x) + absi(d.tile.y - g["tile"].y)
		if dist > (3 if d.asleep else 5):
			continue
		# Sleepers sometimes wake with the cold and see it standing there.
		if rng.randf() >= _sense(d) * (0.5 if d.asleep else 1.0):
			continue
		var n: int = int(g["seen_by"].get(d.id, 0)) + 1
		g["seen_by"][d.id] = n
		var sceptic: bool = kin.tv(d, "piety") < 0.3
		if sceptic and n < 2:
			d.say("...Is only fog. Too much congee.")
			kin.feed("%s sees a pale shape in the %s and decides it was the congee." % [kin.link(d), sim.map.room_name(g["room"])], true)
			continue
		if g["believers"].has(d.id):
			continue
		g["believers"][d.id] = true
		d.say("G-g-ghost!" if kin.tv(d, "courage") < 0.5 else "Who is there? Speak, spirit.")
		kin.mood(d, -0.2 * (1.0 - kin.tv(d, "courage")))
		kin.memo(d, "Saw the ghost of %s in the %s." % [g["name"], sim.map.room_name(g["room"])], 0.9)
		var extra := ""
		var t = sim.by_id.get(g["target"])
		if g["business"] in ["haunt", "expose"] and t != null and kin.present(t):
			extra = " It is standing over %s's bed." % t.short_name()
			if g["business"] == "expose":
				kin.notify("ghost_evidence", {"ghost": g["name"], "accuses": t.id, "seen_by": d.id})
		kin.feed("[b]%s sees the ghost of %s[/b] in the %s.%s" % [kin.link(d), g["name"], sim.map.room_name(g["room"]), extra], true)


func _haunt_target(g: Dictionary) -> void:
	if not (g["business"] in ["haunt", "expose"]):
		return
	var t = sim.by_id.get(g["target"])
	if t == null or not kin.present(t) or not t.asleep:
		return
	t.energy = maxf(0.0, t.energy - 0.02)
	var ks: Dictionary = kin.st(t)
	ks["fear"] = minf(1.0, float(ks["fear"]) + 0.02)
	ks["haunted_by"] = g["id"]
	var key := "%d:%d" % [sim.day(), g["id"]]
	if not _night_logged.has(key) and rng.randf() < 0.25:
		_night_logged[key] = true
		kin.feed("%s wakes in a cold sweat. Someone was standing by the bed. Nobody is there." % kin.link(t), true)
		kin.mood(t, -0.15)
		kin.memo(t, "Woke up and felt %s standing by my bed." % g["name"], 0.8)


func _poltergeist(g: Dictionary) -> void:
	var room: String = g["room"]
	var here: Array = sim.cast.filter(func(d): return sim.map.room_at(d.tile) == room)
	var kind := rng.randi_range(0, 4)
	match kind:
		0:
			kin.feed("[b]Poltergeist![/b] A bowl flies across the %s and smashes on the wall." % sim.map.room_name(room), true)
		1:
			kin.feed("[b]Poltergeist![/b] The %s turns cold as a well in winter. Breath steams." % sim.map.room_name(room), true)
			for d in here:
				d.wounds["chill"] = float(d.wounds["chill"]) + 0.04
		2:
			kin.feed("[b]Poltergeist![/b] Every door in the %s slams at once." % sim.map.room_name(room), true)
		3:
			if sim.incense_lit:
				sim.incense_lit = false
				kin.feed("[b]Poltergeist![/b] A cold wind blows out the incense before the altar.", true)
			else:
				kin.feed("[b]Poltergeist![/b] The prayer cushions are found stacked in a tower by morning.", true)
		4:
			kin.feed("[b]Poltergeist![/b] Something knocks three times inside the wall of the %s." % sim.map.room_name(room), true)
	for d in here:
		kin.mood(d, -0.12)
		if not d.asleep:
			d.say("Aiya! Ghost is angry!")
	# Throwing about shakes loose what the ghost wants found.
	if g.business == "guide" and g.has("site") and g.tile == g.site.tile and sim.crime.keepsake_at(g.item,g.site.container) and rng.randf() < 0.3:
		kin.feed("Something glints %s." % g.site.name, false)


# ---------------------------------------------------------------- days

func new_day() -> void:
	for g in active():
		g["nights"] = int(g["nights"]) + 1
		var add := 0.08
		if g["reason"] in ["unjust", "grudge"]:
			add += 0.05
		if not g["believers"].is_empty():
			add -= 0.03   # being seen is something
		g["anger"] = clampf(float(g["anger"]) + add, 0.0, 1.0)
		if g["state"] == "lingering" and float(g["anger"]) >= 0.6:
			g["state"] = "poltergeist"
			kin.feed("[b]The ghost of %s grows angry.[/b] Things will start moving in the %s." % [g["name"], sim.map.room_name(g["room"])], g["believers"].size() > 0)
		_take_up(g)
		_prior_rite(g)


## A believer takes up the ghost's business (kind, brave or pious people first).
func _take_up(g: Dictionary) -> void:
	if g["helper"] >= 0 and kin.present(sim.by_id.get(g["helper"])):
		return
	g["helper"] = -1
	for id in g["believers"].keys():
		var d = sim.by_id.get(id)
		if not kin.present(d):
			continue
		var p: float = 0.15 + 0.3 * kin.tv(d, "kindness") + 0.2 * kin.tv(d, "courage") + 0.2 * kin.tv(d, "piety")
		if g["business"] == "guide":
			p += 0.25 * kin.tv(d, "greed")
		if rng.randf() < p:
			g["helper"] = d.id
			kin.memo(d, "Decided to help the ghost of %s." % g["name"], 0.8)
			kin.feed("%s decides to help the ghost of %s." % [kin.link(d), g["name"]], false)
			return


## A pious Prior can calm an angry ghost for a while, but not settle it.
func _prior_rite(g: Dictionary) -> void:
	if g["state"] != "poltergeist":
		return
	for d in sim.cast:
		if d.role == "prior" and kin.able(d) and rng.randf() < 0.3 + 0.4 * kin.tv(d, "piety"):
			g["anger"] = maxf(0.0, float(g["anger"]) - 0.35)
			if float(g["anger"]) < 0.6:
				g["state"] = "lingering"
			kin.feed("%s chants the rite for wandering spirits in the %s. The cold eases, for now." % [kin.link(d), sim.map.room_name(g["room"])], true)
			return


# ---------------------------------------------------------------- settling (daytime, free time)

func try_settle_all() -> void:
	for g in active():
		_attempt(g)


func _attempt(g: Dictionary) -> void:
	var t = sim.by_id.get(g["target"])
	# If the person they haunt is gone for good, the ghost follows them down the mountain.
	if g["business"] in ["haunt", "watch_over", "expose"] and g["target"] >= 0 and (t == null or not kin.alive(t) or kin.gone.has(g["target"])):
		_move_on(g, null, "follows %s down the mountain and is not seen again" % (t.short_name() if t != null else "them"))
		return
	var h = sim.by_id.get(g["helper"])
	if g["business"] == "watch_over" and t != null and kin.present(t) and g["believers"].has(t.id):
		h = t
	if g["business"] in ["haunt", "expose"] and t != null and kin.present(t) and float(kin.st(t)["fear"]) > 0.5:
		# Fear does what conscience didn't.
		var honest: float = kin.tv(t, "honesty") * 0.4 + float(kin.st(t)["fear"]) * 0.4
		if rng.randf() < honest * 0.5:
			_confess(g, t, h)
			return
	if h == null or not kin.able(h):
		return
	match g["business"]:
		"guide":
			h.think_timer = 0.0   # the helper still has to walk and search
		"deliver":
			_deliver(g, h)
		"finish":
			kin.feed("%s finishes what the ghost of %s never could: %s." % [kin.link(h), g["name"], "the sutra copy" if "Sutra" in g["why"] else "the hundred-day stance, by moonlight" if "stance" in g["why"] else "their last task"], true)
			_move_on(g, h, "bows to %s and fades" % h.short_name())
		"watch_over":
			if h == t:
				kin.feed("%s lights incense for %s and says the goodbye they never got to say." % [kin.link(h), g["name"]], true)
				_move_on(g, h, "smiles at %s one last time" % h.short_name())
			elif t != null and kin.present(t):
				kin.feed("%s tells %s that %s is still watching over them." % [kin.link(h), kin.link(t), g["name"]], true)
				g["believers"][t.id] = true
		"haunt":
			if t != null and kin.present(t):
				var p: float = 0.2 + 0.3 * kin.tv(t, "kindness") + 0.2 * kin.tv(t, "piety") + 0.3 * float(kin.st(t)["fear"])
				if rng.randf() < p:
					kin.feed("Urged by %s, %s kneels at the altar and asks the ghost of %s for forgiveness." % [kin.link(h), kin.link(t), g["name"]], true)
					kin.st(t)["fear"] = 0.0
					kin.mood(t, 0.2)
					_move_on(g, h, "lets the grudge go")
				else:
					kin.feed("%s tells %s to make peace with the ghost of %s. %s refuses." % [kin.link(h), kin.link(t), g["name"], t.given_name], true)
		"expose":
			_expose(g, h, t)
		"reveal":
			var what: String = g["why"]
			var forger = kin.letters.forged_by_ghost(g)
			if forger != "":
				what = forger
			kin.feed("[b]%s tells the Prior what the ghost of %s showed them:[/b] %s. It is written down." % [kin.link(h), g["name"], what], true)
			kin.chronicle("Day %d: the name of %s was cleared, on a ghost's word and an old record." % [sim.day(), g["name"]])
			_move_on(g, h, "is at peace now the truth is known")


func guide_for(h) -> Dictionary:
	if h.carrying != null or not kin.able(h) or h.asleep or h.dead or h.gone:
		return {}
	if not h.get("controlled") and (sim.minute_of_day() < 800 or sim.minute_of_day() >= 1000):
		return {}
	for g in list:
		if g.business == "guide" and g.helper == h.id and g.state != "settled" and g.has("site") and not g.has("recovered"):
			if sim.crime.keepsake_at(g.item,g.site.container):
				return g
	return {}


func guide_plan(h) -> Array:
	var g := guide_for(h)
	if g.is_empty():
		return []
	return [{"walk":g.site.tile,"text":"Following the directions of %s" % g.name},
		{"act":"search","mins":3.0,"text":"Searching %s" % g.site.name,"done":recover.bind(h,g.id)}]


func recover(h, ghost_id: int) -> void:
	var g := guide_for(h)
	if g.is_empty() or g.id != ghost_id or h.tile != g.site.tile:
		return
	var it: Dictionary = g.item
	var world = sim.item_world
	if g.past:
		if it.owner != -1 or not world.move_from(it.item_id,g.site.container,world.pouch_of(h.id),h.id,"recover"):
			return
		world.set_owner(it.item_id,h.id,"discovery")
		it.owner = h.id
		it.location = "carried by " + h.short_name()
		it.stash = ""
		h.items.append(it)
		h.carrying = it
		kin.feed("%s finds %s %s." % [kin.link(h),it.name,g.site.name],true)
		_move_on(g,h,"points the way to treasure and is gone")
		return
	if it.owner != g.target or not sim.crime.collect_keepsake(h,it,g.site.container):
		return
	g.recovered = true
	sim.crime.ground_returns[h.id] = it.id
	kin.feed("%s recovers the %s at %s. It still needs to be returned." % [kin.link(h),it.name,g.site.name],true)


func on_return(it: Dictionary, finder) -> void:
	for g in active():
		if g.business == "guide" and not g.past and g.item == it and g.target == it.owner and sim.crime.keepsake_at(it,sim.item_world.chest_of(it.owner)):
			_move_on(g,finder,"sees the %s restored and fades" % it.name)


func _deliver(g: Dictionary, h) -> void:
	var t = sim.by_id.get(g["target"])
	if t != null and kin.present(t) and t != h:
		kin.feed("%s gives %s the letter %s never sent. %s reads it twice and goes very quiet." % [kin.link(h), kin.link(t), g["name"], t.given_name], true)
		kin.memo(t, "Got a letter from %s, from beyond the grave." % g["name"], 1.0)
		kin.mood(t, 0.15)
		t.add_affection(h, 0.25, "delivered what the dead left for me")
	else:
		kin.feed("%s finds the unsent letter of %s and gives it to the porter for their family." % [kin.link(h), g["name"]], true)
	_move_on(g, h, "watches the letter go down the mountain")


func _expose(g: Dictionary, h, t) -> void:
	if t == null or not kin.present(t):
		return
	var evidence := false
	for w in g["witnesses"]:
		if w != null and kin.present(w) and w != t:
			evidence = true
	if not evidence:
		if not g["refused_by_prior"]:
			g["refused_by_prior"] = true
			kin.feed("%s tells the Prior that the ghost of %s points at %s. \"The ghost told me\" is not proof, says the Prior. But the Prior is watching %s now." % [kin.link(h), g["name"], kin.link(t), t.given_name], true)
			kin.notify("ghost_accusation", {"ghost": g["name"], "accuses": t.id, "by": h.id})
		return
	kin.feed("[b]A witness and a ghost agree:[/b] %s is named before the Prior for the death of %s." % [kin.link(t), g["name"]], true)
	_exposed(g, t, h)


func _confess(g: Dictionary, t, h) -> void:
	kin.feed("[b]%s breaks down and confesses[/b] what they did to %s. The nights were too cold." % [kin.link(t), g["name"]], true)
	_exposed(g, t, h)


func _exposed(g: Dictionary, t, h) -> void:
	t.face -= 0.5
	kin.mood(t, -0.3)
	for d in sim.cast:
		if d != t:
			var r: Dictionary = d.rel_to(t.id)
			Why.shift(d, t, "respect", float(r["respect"]) - 0.3, "a ghost showed what they had done")
	kin.notify("ghost_exposed", {"ghost": g["name"], "culprit": t.id, "helper": h.id if h != null else -1})
	kin.chronicle("Day %d: %s was exposed for the death of %s, with a ghost's help." % [sim.day(), t.short_name(), g["name"]])
	if g["business"] == "haunt" or g["business"] == "expose":
		kin.st(t)["fear"] = 0.0
	_move_on(g, h, "is avenged")


## The ghost moves on. Whoever helped gets a blessing.
func _move_on(g: Dictionary, h, how: String) -> void:
	g["state"] = "settled"
	kin.feed("[b]The ghost of %s moves on.[/b] It %s." % [g["name"], how], true)
	if h == null:
		return
	var ks: Dictionary = kin.st(h)
	match g["business"]:
		"finish":
			h.fighting = minf(1.0, h.fighting + 0.08)
			kin.memo(h, "Dreamed %s taught me a technique. Woke knowing it." % g["name"], 1.0)
			kin.feed("That night %s dreams %s is teaching them a sword form. They wake knowing it." % [kin.link(h), g["name"]], true)
		"guide":
			ks["blessing"] = 0.08
			ks["blessing_days"] = 2
		_:
			ks["blessing"] = 0.12
			ks["blessing_days"] = 3
			kin.memo(h, "The ghost of %s blessed me as it left." % g["name"], 0.9)
			kin.feed("%s feels lighter, as if someone has put a hand on their shoulder. (Blessing: Fortune for 3 days.)" % kin.link(h), false)
	kin.mood(h, 0.25)


# ---------------------------------------------------------------- inspect

func describe(d) -> String:
	var s := ""
	for g in list:
		if g["believers"].has(d.id):
			s += "  Has seen the ghost of %s%s.\n" % [g["name"], " (helping it)" if g["helper"] == d.id else ""]
		if g.business == "guide" and g.helper == d.id and g.state != "settled" and g.has("site"):
			s += "  %s pointed to a hiding place %s, tile %s.\n" % [g.name,g.site.name,g.site.tile]
		if sim.all_seeing and g["target"] == d.id and g["state"] != "settled":
			s += "  [color=#9fe8dd]Haunted by the ghost of %s (%s, anger %.2f).[/color]\n" % [g["name"], g["business"], g["anger"]]
	if s == "":
		return ""
	return "\n[b]Ghosts[/b]\n" + s
