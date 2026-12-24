extends RefCounted
## Things that really happened in the temple, so people can talk about them: the fire last night,
## the duel, the soup in somebody's lap. An event is a subject like any other: {"event": 4}.
##
## Everybody starts with what they saw. The rest is learned by being told, or a day later when the
## whole temple has heard. Where somebody was is a fact, so saying otherwise is a lie. Whose fault it
## was is an opinion, and it can be argued about.
##
## What happened, who did it and who saw it are facts too ("tell", "who" and "witness" thoughts). People
## know them from having been there or from being told, so a wrong name can travel through the temple.

const Data = preload("res://scripts/talk/talk_data.gd")
const FRESH := 3 * 1440.0     # after three days people have moved on
const SIGHT := 14
const FACTS := ["tell", "who", "witness"]
## Big moments of the Season that people talk about, by the name each has in small_talk.json.
const SEASON := {"sacrilege": "sacrilege", "poison": "poison", "duel": "gate_won", "shame": "shame", "betrayal": "betrayal",
	"schism": "schism", "restless_dead": "restless_dead", "danger": "danger", "exposure": "exposure", "yaoguai": "yaoguai",
	"debate": "debate", "friendship": "stayed", "bell": "bell", "justice": "justice", "kindness": "kindness"}

var sim
var events: Array = []        # [{kind, who, what, room, at, saw, slept, told: {id: from}, looked, tile, text, credit: {id: [ids]}}]


func _init(world) -> void:
	sim = world


static func row(kind: String) -> Dictionary:
	return Data.row("events", kind, "small_talk")


## Called where things happen. tile is where it could be seen from.
func happened(kind: String, who: Array, tile: Vector2i, what := "", room := "", text := "") -> void:
	if row(kind).is_empty():
		return
	if room == "":
		room = sim.map.room_at(tile)
	# One fire is one event, however many times it flares up.
	for i in range(events.size() - 1, -1, -1):
		var old: Dictionary = events[i]
		if sim.total_minutes - old.at > 240.0:
			break
		if old.kind == kind and old.room == room and old.who == who and old.what == what:
			return
	var e := {"kind": kind, "who": who.duplicate(), "what": what, "room": room, "at": sim.total_minutes, "saw": who.duplicate(), "slept": [], "told": {}, "looked": [], "tile": tile, "text": text, "credit": {}}
	for d in sim.cast:
		if d.dead or d.gone or d.id in e.saw:
			continue
		if d.asleep:
			e.slept.append(d.id)
		elif absi(d.tile.x - tile.x) + absi(d.tile.y - tile.y) <= SIGHT and sim.map.in_view(d.tile, tile):
			e.saw.append(d.id)
	events.append(e)


## The Chronicle's own list of moments, where one of them is worth talking about.
func from_chronicle(m: Dictionary, tile) -> void:
	var at: Vector2i = Vector2i(-99, -99)
	if tile is Vector2i:
		at = tile
	elif not m.actors.is_empty() and sim.by_id.has(m.actors[0]):
		at = sim.by_id[m.actors[0]].tile
	happened(m.kind, m.actors, at, str(m.subs.get("beast", "")))


## A moment of the Season (season.gd). text is what happened, in one plain sentence.
func from_season(kind: String, who: Array, text: String) -> void:
	var id: String = SEASON.get(kind, "")
	if id == "gate_won" and who.is_empty():
		id = "bouts"
	if id == "" or (who.is_empty() and "{a}" in str(row(id).name)):
		return
	var at: Vector2i = sim.season.GATE
	if not who.is_empty() and sim.by_id.has(int(who[0])):
		at = sim.by_id[int(who[0])].tile
	elif id == "sacrilege" and sim.map.rooms.has("buddha_hall"):
		at = sim.map.rooms["buddha_hall"].rect.get_center()
	happened(id, who.map(func(x): return int(x)), at, "", "", text)


func event(s) -> Dictionary:
	if not (s is Dictionary and s.has("event")):
		return {}
	var n := int(s.event)
	return events[n] if n >= 0 and n < events.size() else {}


func knows(p, s) -> bool:
	var e := event(s)
	return not e.is_empty() and (p.id in e.saw or e.told.has(p.id) or sim.total_minutes - e.at > 1440.0)


func saw(p, s) -> bool:
	return p.id in event(s).get("saw", [])


## Being told is how news travels. True when it was news.
func learn(p, s, from) -> bool:
	if event(s).is_empty() or knows(p, s):
		return false
	event(s).told[p.id] = from.id
	return true


## What this person could still bring up, newest first.
func fresh(p) -> Array:
	var out := []
	for n in range(events.size() - 1, -1, -1):
		if sim.total_minutes - events[n].at > FRESH:
			break
		if knows(p, {"event": n}):
			out.append({"event": n})
	return out


## Can this be true of where they were? v is a piece of the "there" list.
func was(p, s, v: String) -> bool:
	var e := event(s)
	match str(Data.row("there", v, "small_talk").get("if", "")):
		"in": return p.id in e.who
		"slept": return p.id in e.slept
		"looked": return p.id in e.looked or (e.room != "" and sim.map.room_at(p.tile) == e.room)
		"missed": return not p.id in e.saw
	return p.id in e.saw


## "the fire in the Kitchen", "my duel with Tang Wen".
func name(s, sp, li) -> String:
	var e := event(s)
	if e.is_empty():
		return "something"
	var w = sim.conversations.words
	var text := str(row(e.kind).name).replace("{what}", e.what).replace("{room}", w.place(e.room) if sim.map.rooms.has(e.room) else "the yard")
	for i in 2:
		var part: String = ["{a}", "{b}"][i]
		var n: String = w.name(int(e.who[i]), sp, li) if i < e.who.size() and sim.by_id.has(int(e.who[i])) else "somebody"
		text = text.replace(part + "’s", {"me": "my", "you": "your"}.get(n, n + "’s")).replace(part, n)
	return text


## Who did it, as far as this person knows. [] when they never heard.
func credit(p, s) -> Array:
	var e := event(s)
	var k: Dictionary = row(e.get("kind", "")).get("key", {})
	if k.is_empty() or e.who.is_empty():
		return []
	var truth: Array = e.who.slice(0, 1) if k.get("first", false) else e.who
	if p.id in e.saw:
		return truth
	return e.credit.get(p.id, truth if sim.total_minutes - e.at > 1440.0 else [])


## Is this so, as far as this person knows? 1 yes, -1 no, 0 when they cannot tell.
func fact(p, s, th: Dictionary) -> int:
	var e := event(s)
	var no: bool = th.get("not", false)
	var v := 0
	match str(th.k):
		"tell": v = 0 if not knows(p, s) or (th.v == "scene" and not no and not p.id in e.saw) else 1
		"who":
			var by := credit(p, s)
			if not by.is_empty():
				v = 1 if _named(th, by) else -1
		"witness":
			if p.id in e.saw:
				v = 1 if _named(th, e.saw) else -1
			elif _named(th, [p.id]):
				v = -1
			elif e.told.has(p.id) and _named(th, [e.told[p.id]]) and int(e.told[p.id]) in e.saw:
				v = 1
	return -v if no else v


static func _named(th: Dictionary, ids: Array) -> bool:
	return th.thing is Dictionary and th.thing.has("who") and ids.any(func(id): return int(id) == int(th.thing.who))


## People this person could name for a fact.
func names_for(p, s, kind: String) -> Array:
	var ids: Array = credit(p, s) if kind == "who" else event(s).saw.filter(func(id): return id != p.id and fact(p, s, {"k": kind, "thing": {"who": id}}) > 0)
	return ids.filter(func(id): return sim.by_id.has(int(id))).map(func(id): return {"who": int(id)})


## What a listener makes of a fact they could not check: they believe it until somebody who was there says otherwise.
func believe(p, s, th: Dictionary, from) -> bool:
	if th.k != "who" or th.get("not", false) or not th.thing is Dictionary or not th.thing.has("who") or p.id in event(s).saw:
		return false
	if fact(p, s, th) == 0 or (fact(p, s, th) < 0 and from.id in event(s).saw):
		event(s).credit[p.id] = [int(th.thing.who)]
		return true
	return false


## One of the event's own sentences, from the speaker's mouth: "I and Tang Wen fought, and ...".
func telling(s, part: String, sp, li) -> String:
	var e := event(s)
	var w = sim.conversations.words
	var text := str(row(e.kind).say[part])
	if "{text}" in text:
		var plain: String = str(e.text).trim_suffix(".")
		for id in e.who:
			if sim.by_id.has(int(id)):
				var short: String = sim.by_id[int(id)].short_name()
				var n: String = w.name(int(id), sp, li)
				if n in ["me", "you"]:
					plain = plain.replace(short + "'s", "my" if n == "me" else "your")
					plain = plain.replace(short + " was ", "I was " if n == "me" else "you were ")
					if plain.begins_with(short):
						plain = ("I" if n == "me" else "you") + plain.substr(short.length())
					plain = plain.replace(short, n)
		if plain.begins_with("The "):
			plain = "the " + plain.substr(4)
		text = text.replace("{text}", plain)
	text = text.replace("{what}", e.what).replace("{room}", w.place(e.room) if sim.map.rooms.has(e.room) else "the yard")
	for i in 2:
		var part_name: String = ["{a", "{b"][i]
		var n: String = w.name(int(e.who[i]), sp, li) if i < e.who.size() and sim.by_id.has(int(e.who[i])) else "somebody"
		text = text.replace(part_name + ".o}", n).replace(part_name + "}", "I" if n == "me" else n)
	return text


## "yesterday", for a list where two of them could look the same.
func when(s) -> String:
	var days: int = sim.day() - int(float(event(s).at) / 1440.0) - 1
	return "today" if days <= 0 else ("yesterday" if days == 1 else "%d days ago" % days)


## Who gets blamed: the ones who were in it, and whoever this person cannot stand.
func suspects(p, s) -> Array:
	var e := event(s)
	var out: Array = e.who.filter(func(id): return int(id) != p.id and sim.by_id.has(int(id)) and row(e.kind).get("bad", false))
	var worst = null
	for d in sim.cast:
		if d != p and not d.dead and not d.gone and (worst == null or float(p.rel_to(d.id).grudge) > float(p.rel_to(worst.id).grudge)):
			worst = d
	if worst != null and float(p.rel_to(worst.id).grudge) > 0.15 and not worst.id in out:
		out.append(worst.id)
	return out.map(func(id): return {"who": int(id)}) + row(e.kind).get("blame", [])
