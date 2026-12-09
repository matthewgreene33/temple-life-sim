extends RefCounted
## Fortune sticks (systems-map.md §30a): a numbered stick, a rated poem in the house voice,
## and a hint that secretly points at something the simulation knows is coming today.
##
## draw() is pure text: give it the hints and an rng and it returns the result.
## hints_for_today() reads the simulation (defensively, so other systems can change shape).
## morning_draw() is the small daily ritual main.gd calls: somebody draws, the feed and the
## notice board hear about it, the Chronicle remembers it, and the drawer's mood moves a little.

const Voice = preload("res://scripts/voice/voice.gd")

const STICKS := 100


## Returns {number, rating_id, rating, mood, delta, hint, lines: [4 strings], poem, reading}.
## hints: Array of hint kinds ("theft", "beast", "duel"...), most important first.
static func draw(rng: RandomNumberGenerator, hints: Array = [], subs: Dictionary = {}) -> Dictionary:
	Voice.ensure_loaded()
	var ratings: Array = Voice.table("divination.ratings")
	var rating: Dictionary = _weighted(rng, ratings)
	var mood: String = rating.get("mood", "mid")
	var hint := "quiet"
	# The first hint is the "real" one most of the time; sometimes the stick rambles.
	for h in hints:
		if Voice.has("divination.hint." + str(h)):
			hint = str(h)
			break
	if hint != "quiet" and rng.randf() < 0.15:
		hint = "quiet"
	var lines := [
		Voice.say(rng, "divination.opening." + mood, subs),
		Voice.say(rng, "divination.hint." + hint, subs),
		Voice.say(rng, "divination.advice." + str(rating.get("id", "middle_fortune")), subs),
		Voice.say(rng, "divination.closing", subs),
	]
	return {
		"number": rng.randi_range(1, STICKS),
		"rating_id": str(rating.get("id", "")),
		"rating": str(rating.get("name", "Middle Fortune")),
		"mood": mood,
		"delta": float(rating.get("delta", 0.0)),
		"hint": hint,
		"lines": lines,
		"poem": "\n".join(PackedStringArray(lines)),
		"reading": Voice.say(rng, "divination.reading." + hint, subs),
	}


static func _weighted(rng: RandomNumberGenerator, arr: Array) -> Dictionary:
	if arr == null or arr.is_empty():
		return {}
	var total := 0.0
	for r in arr:
		total += float(r.get("w", 1.0))
	var x := rng.randf() * total
	for r in arr:
		x -= float(r.get("w", 1.0))
		if x <= 0.0:
			return r
	return arr[arr.size() - 1]


## What the stick could hint at today, most pressing first. Reads only fields that exist.
static func hints_for_today(sim) -> Array:
	var out: Array = []
	if sim == null:
		return out
	var today: int = sim.day() if sim.has_method("day") else 1
	# A beast is due today.
	var beast_at = sim.get("beast_at")
	if beast_at != null and float(beast_at) >= 0.0 and int(float(beast_at) / 1440.0) + 1 == today:
		out.append("beast")
	# A theft is being plotted.
	for d in sim.get("cast") if sim.get("cast") != null else []:
		var sc = d.get("scheme")
		if typeof(sc) == TYPE_DICTIONARY and not sc.is_empty():
			out.append("theft")
			break
	# A duel is on the calendar.
	var evs = sim.get("events_today")
	if evs != null:
		for ev in evs:
			if typeof(ev) == TYPE_DICTIONARY:
				match str(ev.get("kind", "")):
					"duel":
						if not out.has("duel"):
							out.append("duel")
					"visitor", "pilgrim":
						out.append("visitor")
					"festival", "ghost":
						out.append(str(ev["kind"]) if ev["kind"] == "ghost" else "visitor")
	# Simmering grudges.
	for d in sim.get("cast") if sim.get("cast") != null else []:
		var rels = d.get("rel")
		if typeof(rels) == TYPE_DICTIONARY:
			for k in rels.keys():
				var r = rels[k]
				if typeof(r) == TYPE_DICTIONARY and float(r.get("grudge", 0.0)) > 0.5:
					if not out.has("grudge"):
						out.append("grudge")
					break
	out.append_array(["praise", "spill", "rain"])
	return out


## The daily ritual. rng should be the Chronicle's text rng so drawing sticks never
## changes what the simulation itself rolls.
static func morning_draw(sim, rng: RandomNumberGenerator) -> Dictionary:
	if sim == null or sim.get("cast") == null or sim.cast.is_empty():
		return {}
	var drawer = null
	for d in sim.cast:
		if d.get("role") == "incense":
			drawer = d
	var pool: Array = sim.cast.filter(func(d): return not d.is_down())
	if pool.is_empty():
		return {}
	# Some days a random disciple draws instead of the incense keeper.
	if drawer == null or rng.randf() < 0.6:
		drawer = pool[rng.randi_range(0, pool.size() - 1)]
	var hints := hints_for_today(sim)
	var focus_name: String = str(sim.focus.get("short", "Buddha")) if typeof(sim.get("focus")) == TYPE_DICTIONARY else "Buddha"
	var res := draw(rng, hints, {"animal": Voice.say(rng, "animal"), "time": "Hour of the Monkey", "focus": focus_name})
	res["drawer_id"] = drawer.id
	var who: String = sim.link(drawer) if sim.has_method("link") else drawer.short_name()
	if sim.has_method("log_event"):
		sim.log_event("%s shakes the fortune cup. Stick %d: [b]%s[/b]. [i]%s[/i]" % [who, res["number"], res["rating"], res["lines"][1]], true)
	# Mood: the stick works on nerves more than on Heaven.
	if "mood" in drawer:
		drawer.mood = clampf(drawer.mood + float(res["delta"]) * 3.0, -1.0, 1.0)
	if drawer.has_method("say"):
		drawer.say(Voice.say(rng, "divination.reaction." + str(res["mood"]), {"number": res["number"]}))
	if sim.get("notices") != null:
		sim.notices = sim.notices.filter(func(n): return n.get("kind", "") != "divination")
		var n := Voice.notice(rng, "divination", {
			"drawer": drawer.full_title() if drawer.has_method("full_title") else drawer.short_name(),
			"number": res["number"], "rating": res["rating"], "poem": res["poem"], "reading": res["reading"]})
		sim.notices.append(n)
		sim.notices_version += 1
	var chron = sim.get("chronicle")
	if chron != null and chron.has_method("record"):
		var w := 0.6 if res["mood"] != "mid" else 0.35
		if res["hint"] != "quiet":
			w += 0.2
		chron.record("divination", w, [drawer], {"number": res["number"], "rating": res["rating"], "line": res["lines"][1]})
	return res
