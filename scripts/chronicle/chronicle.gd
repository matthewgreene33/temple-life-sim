extends Node
## The Chronicle (systems-map.md §1): remembers the Season's key moments while it is lived,
## then turns them into the painted ink scroll at the end.
##
## main.gd owns one of these as `sim.chronicle`. Any system can call:
##   sim.chronicle.record("theft", 0.9, [thief, victim], {"item": "carved bowl"})
## kind picks the caption table (data/voice/chronicle.json "moment") and the ink painting
## (ink_painter.gd). weight 0..1+ decides which moments make it onto the scroll.
## actors may be disciple nodes, ids, or {id, name} dictionaries.
##
## At the Season's end, whoever ends it calls:
##   sim.chronicle.show(season_data)   # season_data is optional, every key optional
## season_data keys: ending ("descent"|"ruin"), cause, blame, title, day,
##   lives [{id, name, fate, rank}], hearts [{type, title, who_name, goals:[{text, done}], exposed, fate}],
##   moments [{day, time, text, weight, who:[ids], kind}]
## show() compiles everything, saves it to the archive and unrolls the scroll.

const Voice = preload("res://scripts/voice/voice.gd")
const Archive = preload("res://scripts/chronicle/chronicle_archive.gd")
const ScrollScreen = preload("res://scripts/chronicle/chronicle_scroll.gd")

const MAX_PANELS := 8

var sim
var rng := RandomNumberGenerator.new()    # text only: never touches the simulation's rolls
var season_seed := 0
var season_name := ""
var focus_name := ""
var people := {}          # id -> snapshot
var moments: Array = []   # recorded during play
var tags := {}            # id -> {tag: count}, used for verdicts
var counts := {}          # kind -> count
var archived_path := ""
var last_data: Dictionary = {}
var screen = null


## Called once by main.gd after the cast exists.
func begin(p_sim) -> void:
	sim = p_sim
	season_seed = int(sim.get("season_seed")) if sim.get("season_seed") != null else 0
	rng.seed = season_seed * 7919 + 17
	season_name = Voice.make_name(rng, "season")
	var f = sim.get("focus")
	focus_name = str(f.get("name", "the Great Buddha")) if typeof(f) == TYPE_DICTIONARY else "the Great Buddha"
	var cast = sim.get("cast")
	if cast != null:
		for d in cast:
			snapshot(d)
	record("season_start", 0.5, cast if cast != null else [], {"focus": focus_name})


# ---------------------------------------------------------------- recording

## Remember someone as they look now (name, robe tone) so the scroll can paint them later,
## even if they die or are banished before the end.
func snapshot(d) -> Dictionary:
	if d == null:
		return {}
	if typeof(d) == TYPE_DICTIONARY:
		var did := int(d.get("id", -1))
		if not people.has(did):
			people[did] = {"id": did, "name": str(d.get("name", "Somebody")), "title": str(d.get("name", "Somebody")),
				"role": "", "rank": str(d.get("rank", "")), "robe": "777777", "skin": "d8b89a", "tone": 0.5}
		return people[did]
	if typeof(d) == TYPE_INT:
		if people.has(d):
			return people[d]
		if sim != null and sim.get("by_id") != null and sim.by_id.has(d):
			return snapshot(sim.by_id[d])
		return {}
	if not is_instance_valid(d) or d.get("id") == null:
		return {}
	var robe: Color = d.robe if d.get("robe") != null else Color.GRAY
	var snap := {
		"id": d.id,
		"name": d.short_name() if d.has_method("short_name") else str(d.get("given_name")),
		"given": str(d.get("given_name")),
		"title": d.full_title() if d.has_method("full_title") else str(d.get("given_name")),
		"role": str(d.get("role")),
		"rank": str(d.get("rank")),
		"robe": robe.to_html(false),
		"skin": (d.skin as Color).to_html(false) if d.get("skin") != null else "d8b89a",
		"tone": robe.get_luminance(),
		"blade": str(d.blade.get("name", "")) if typeof(d.get("blade")) == TYPE_DICTIONARY else "",
	}
	people[d.id] = snap
	return snap


func _id_of(a) -> int:
	if typeof(a) == TYPE_INT:
		return a
	if typeof(a) == TYPE_DICTIONARY:
		return int(a.get("id", -1))
	if a != null and is_instance_valid(a) and a.get("id") != null:
		return int(a.id)
	return -1


func record(kind: String, weight: float, actors: Array = [], subs: Dictionary = {}, place: String = "") -> Dictionary:
	var ids: Array = []
	for a in actors:
		var snap := snapshot(a)
		if not snap.is_empty():
			ids.append(int(snap["id"]))
	var s := subs.duplicate()
	if ids.size() > 0 and not s.has("a"):
		s["a"] = people[ids[0]]["name"]
	if ids.size() > 1 and not s.has("b"):
		s["b"] = people[ids[1]]["name"]
	s["focus"] = s.get("focus", focus_name)
	var day := 1
	var minute := 0.0
	if sim != null and sim.has_method("day"):
		day = sim.day()
		minute = sim.minute_of_day()
	var m := {
		"kind": kind, "weight": weight, "day": day, "minute": minute,
		"time": _time_text(minute), "actors": ids, "subs": s, "place": place,
		"seed": rng.randi(),
	}
	moments.append(m)
	counts[kind] = int(counts.get(kind, 0)) + 1
	if sim != null and sim.get("conversations") != null:
		sim.conversations.news.from_chronicle(m, str_to_var("Vector2i" + str(subs.tile)) if subs.has("tile") else null)
	return m


## Tag a person for their verdict line ("hero", "thief", "victim", "duel_win", ...).
func tag(d, t: String, extra: Dictionary = {}) -> void:
	var id := _id_of(d)
	if id < 0:
		return
	snapshot(d)
	if not tags.has(id):
		tags[id] = {}
	tags[id][t] = int(tags[id].get(t, 0)) + 1
	for k in extra.keys():
		tags[id]["_" + k] = extra[k]


func _time_text(minute: float) -> String:
	var periods := ["Rat", "Ox", "Tiger", "Rabbit", "Dragon", "Snake", "Horse", "Goat", "Monkey", "Rooster", "Dog", "Pig"]
	var idx := int(fposmod(minute + 60.0, 1440.0) / 120.0) % 12
	return "Hour of the " + periods[idx]


# ---------------------------------------------------------------- compiling

## Build the scroll's data: a plain Dictionary (JSON-safe) so it can be archived and re-read.
func compile(extra: Dictionary = {}) -> Dictionary:
	var trng := RandomNumberGenerator.new()
	trng.seed = season_seed * 31 + moments.size()
	var ending: String = str(extra.get("ending", "unfinished"))
	var day: int = int(extra.get("day", sim.day() if sim != null and sim.has_method("day") else 1))
	if sim != null and sim.get("cast") != null:
		for d in sim.cast:
			snapshot(d)

	# Moments: ours plus the ending system's.
	var all: Array = moments.duplicate(true)
	for em in extra.get("moments", []):
		var who: Array = []
		for w in em.get("who", []):
			var snap := snapshot(w)
			if not snap.is_empty():
				who.append(int(snap["id"]))
		var k: String = str(em.get("kind", "generic"))
		var subs := {"text": str(em.get("text", ""))}
		if who.size() > 0:
			subs["a"] = people[who[0]]["name"]
		if who.size() > 1:
			subs["b"] = people[who[1]]["name"]
		all.append({"kind": k, "weight": float(em.get("weight", 1.0)), "day": int(em.get("day", day)),
			"minute": 0.0, "time": str(em.get("time", "")), "actors": who, "subs": subs, "place": "",
			"seed": trng.randi(), "external": true})

	var chosen := _choose_moments(all)
	var panels: Array = []
	for m in chosen:
		var p: Dictionary = m.duplicate(true)
		var table := "chronicle.moment." + str(m["kind"])
		if not Voice.has(table):
			table = "chronicle.moment.generic"
		p["caption"] = Voice.say(trng, table, m["subs"])
		p["label"] = Voice.say(trng, "chronicle.panel_label", {"day": m["day"], "time": m["time"] if m["time"] != "" else "a day"})
		panels.append(p)

	var ending_kind := ending if ending in ["descent", "ruin"] else "unfinished"
	var ending_line := Voice.say(trng, "chronicle.ending." + ending_kind,
		{"day": day, "cause": str(extra.get("cause", "nobody know")), "blame": str(extra.get("blame", "nobody (suspicious)"))})

	var lives := _lives(trng, extra, ending)
	var hearts: Array = []
	for h in extra.get("hearts", []):
		var goals: Array = h.get("goals", [])
		var ok := not goals.is_empty() and goals.all(func(g): return bool(g.get("done", false)))
		var key := "exposed" if bool(h.get("exposed", false)) else ("success" if ok else "fail")
		hearts.append({"who": str(h.get("who_name", "Somebody")), "title": str(h.get("title", h.get("type", "a secret"))),
			"result": key, "line": Voice.say(trng, "chronicle.heart." + key, {"who": h.get("who_name", "Somebody"), "title": h.get("title", h.get("type", "a secret"))})})

	var title: String = str(extra.get("title", ""))
	if title == "":
		title = Voice.say(trng, "chronicle.title", {"season": season_name})
	var epi_kind := ending if ending in ["descent", "ruin"] else "watch"
	var data := {
		"version": 1,
		"title": title,
		"season": season_name,
		"seed": season_seed,
		"focus": focus_name,
		"ending": ending,
		"ending_line": ending_line,
		"days": day,
		"epigraph": Voice.say(trng, "chronicle.epigraph." + epi_kind),
		"panels": panels,
		"lives": lives,
		"hearts": hearts,
		"people": people.duplicate(true),
		"tally": Voice.say(trng, "chronicle.tally", {"thefts": counts.get("theft", 0), "duels": counts.get("duel", 0) + counts.get("duel_draw", 0), "beasts": counts.get("beast_arrives", 0)}),
		"closing": Voice.say(trng, "chronicle.closing"),
		"seal": Voice.say(trng, "chronicle.seal"),
		"written_at": Time.get_datetime_string_from_system(false, true),
	}
	last_data = data
	return data


## Pick the biggest moments, avoiding five panels of the same thing, then put them in order.
func _choose_moments(all: Array) -> Array:
	var start = null
	var pool: Array = []
	for m in all:
		if m["kind"] == "season_start" and start == null:
			start = m
		else:
			pool.append(m)
	var picked: Array = []
	var seen := {}
	while picked.size() < MAX_PANELS - 1 and not pool.is_empty():
		var best = null
		var best_s := -1.0
		for m in pool:
			var s: float = float(m["weight"]) * pow(0.55, int(seen.get(m["kind"], 0)))
			if s > best_s:
				best_s = s
				best = m
		if best_s < 0.2 and picked.size() >= 3:
			break
		pool.erase(best)
		picked.append(best)
		seen[best["kind"]] = int(seen.get(best["kind"], 0)) + 1
	picked.sort_custom(func(x, y): return float(x["day"]) * 1440.0 + float(x["minute"]) < float(y["day"]) * 1440.0 + float(y["minute"]))
	if start != null:
		picked.push_front(start)
	return picked


func _lives(trng: RandomNumberGenerator, extra: Dictionary, ending: String) -> Array:
	var fates := {}
	for l in extra.get("lives", []):
		fates[int(l.get("id", -1))] = l
	var out: Array = []
	var ids: Array = people.keys()
	ids.sort()
	for id in ids:
		var p: Dictionary = people[id]
		if p.get("role", "") == "beast":
			continue
		var given = fates.get(id, {})
		var fate: String = str(given.get("fate", "descended" if ending == "descent" else ("fled" if ending == "ruin" else "stayed")))
		var d = sim.by_id.get(id) if sim != null and sim.get("by_id") != null else null
		if not fates.has(id) and d != null and is_instance_valid(d) and d.has_method("is_down") and d.is_down() and ending != "unfinished":
			fate = "down"
		if not fates.has(id) and d != null and is_instance_valid(d) and d.get("dead"):
			fate = "dead"
		var fate_line := Voice.say(trng, "chronicle.fate." + fate, {}) if Voice.has("chronicle.fate." + fate) else fate
		var vkey := _verdict_key(id, d)
		var t: Dictionary = tags.get(id, {})
		var verdict := Voice.say(trng, "chronicle.verdict." + vkey, {"item": t.get("_item", "something"), "target": t.get("_target", "somebody")})
		var epithet := ""
		if vkey != "quiet" or trng.randf() < 0.4:
			epithet = Voice.make_name(trng, "epithet")
		out.append({"id": id, "name": p["name"], "title": p.get("title", p["name"]), "rank": str(given.get("rank", p.get("rank", ""))),
			"fate": fate, "line": "%s %s." % [p.get("title", p["name"]), fate_line], "verdict": verdict, "epithet": epithet})
	return out


func _verdict_key(id: int, d) -> String:
	var t: Dictionary = tags.get(id, {})
	for k in ["hero", "thief", "duel_win", "victim", "duel_loss", "praised", "coward"]:
		if t.has(k):
			return k
	if int(t.get("spiller", 0)) >= 2:
		return "spiller"
	if d != null and is_instance_valid(d) and d.get("rel") != null:
		var aff := 0.0
		var worst := 0.0
		for k in d.rel.keys():
			aff += float(d.rel[k].get("affection", 0.0))
			if float(d.rel[k].get("grudge", 0.0)) > worst:
				worst = float(d.rel[k].get("grudge", 0.0))
				if sim.by_id.has(k):
					tags[id] = t
					t["_target"] = sim.by_id[k].short_name()
		if worst > 0.5:
			return "grudge"
		if aff > 1.5:
			return "beloved"
	if t.has("spiller"):
		return "spiller"
	return "quiet"


# ---------------------------------------------------------------- showing and archiving

## The Season is over (or the player asked to peek): compile, archive, unroll.
func show(extra: Dictionary = {}) -> void:
	var data := compile(extra)
	archived_path = Archive.save(data)
	open_scroll(data)


## Save without showing (e.g. when a new Season starts before this one ended).
func archive_now(extra: Dictionary = {}) -> String:
	if moments.size() <= 1 and extra.is_empty():
		return ""
	archived_path = Archive.save(compile(extra))
	return archived_path


func open_scroll(data: Dictionary) -> void:
	if screen != null and is_instance_valid(screen):
		screen.queue_free()
	screen = ScrollScreen.new()
	screen.chronicle = self
	add_child(screen)
	screen.show_data(data)


func open_archive() -> void:
	if screen == null or not is_instance_valid(screen):
		screen = ScrollScreen.new()
		screen.chronicle = self
		add_child(screen)
		if not last_data.is_empty():
			screen.show_data(last_data)
	screen.show_archive()


func is_open() -> bool:
	return screen != null and is_instance_valid(screen) and screen.visible


func close() -> void:
	if screen != null and is_instance_valid(screen):
		screen.queue_free()
	screen = null
