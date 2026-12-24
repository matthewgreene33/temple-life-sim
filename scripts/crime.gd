extends RefCounted
## The crime loop (systems-map.md §13-14): grudges escalate, thieves case a routine,
## steal, stash and frame; victims read the clues and choose how to answer.
##
## The law side (precepts, the Ledger of Faults, trials, punishments) lives in discipline.gd.
## This file owns what actually happened (the truth) and what each person believes.
##
## Grudge ladder, chosen by personality (§13):
##   cold shoulder -> malicious rumour -> sabotaged chores -> theft -> framing / false accusation.
##   Hotheads skip the ladder and challenge to a duel (combat.gd).
## A theft:
##   casing (watch the victim's routine) -> strike (empty dorm, at night, or pickpocket at a meal)
##   -> stash (a hiding place generated per temple, or someone else's chest when framing).
## Clues the victim can read: footprints in dust, a scent left on the chest, a torn robe
##   thread (its colour gives the rank), scratches on a lock, witnesses and gossip, someone
##   seen lurking, flour from a trap.
## Answers: confront, report to the Hall of Discipline, search for it, steal it back,
##   set a flour trap, or let it go.

const Why = preload("res://scripts/why/why.gd")
const Provenance = preload("res://scripts/talk/provenance.gd")
const TempleMap = preload("res://scripts/temple_map.gd")

const WORN_ITEMS := ["jade pendant", "silver hairpin", "lucky copper coin"]

## Hiding places this temple might have. Each Season picks some of them (§22).
const STASH_POOL := [
	{"id": "log", "name": "a hollow log in the Woodshed", "tile": Vector2i(39, 27), "far": 0.9},
	{"id": "woodpile", "name": "the gap behind the woodpile", "tile": Vector2i(40, 23), "far": 0.8},
	{"id": "rice_jar", "name": "a cracked rice jar in the Refectory", "tile": Vector2i(2, 27), "far": 0.6},
	{"id": "plum_tree", "name": "the roots of the courtyard plum tree", "tile": Vector2i(18, 27), "far": 0.7},
	{"id": "altar", "name": "a loose tile behind the altar", "tile": Vector2i(19, 3), "far": 0.5},
	{"id": "well", "name": "a bucket hung inside the well", "tile": Vector2i(29, 17), "far": 0.6},
]

## Smells a person picks up from what they have been doing (systems-map.md §4: scent is a tag).
const ACTIVITY_SCENT := {
	"cook": "kitchen smoke and sesame oil", "pray": "sandalwood incense", "lead_prayer": "sandalwood incense",
	"incense": "sandalwood incense", "train": "old sweat", "fight": "old sweat", "nap": "pine resin from the woodshed",
	"hide": "pine resin from the woodshed", "dust": "dust and old straw", "sit": "wet moss from the well",
	"eat": "pickled radish", "copy": "ink", "kneel": "courtyard dust",
}
## A smell people carry from home, faint but always there.
const HOME_SCENT := {
	"the river delta": "river mud", "the northern steppe": "horse", "a salt-merchant town": "salt",
	"the southern hills": "camphor", "the capital": "osmanthus hair oil", "a fishing village": "fish",
	"a mountain hamlet": "woodsmoke", "a tea plantation": "green tea",
}

const BARKS := {
	"case": ["(pretending to count roof tiles)", "Nice weather. For watching.", "(very interested in this pillar)"],
	"lurk_seen": ["Why {who} always standing near me today?", "{who} is look at me like I owe money."],
	"rumour": ["You did not hear from me, but {who} drink wine in the woodshed.", "{who}? Ha. Ask about the missing dumplings."],
	"sabotage": ["Oops. Dust is fall. Very sad.", "(kicking dust very quietly)"],
	"pickpocket": ["Excuse, excuse, so crowded!", "Ah, sorry brother, I trip."],
	"caught": ["It is not what it look like!", "I was... checking it is safe!"],
	"confront": ["{who}. You and me, we talk. Now.", "Give back my {item}, {who}. I know."],
	"confess": ["...Fine. Is under the log. I am sorry.", "Heaven is see everything. Here, take it."],
	"deny": ["Me? I never! Ask anybody!", "You accuse me? With what proof, chicken brain?"],
	"innocent": ["I did not take anything! Your face is the thief of my good mood.", "Shame on you. I will remember."],
	"search": ["Where you are hiding, little {item}...", "Hm. Smell like guilt here."],
	"found_own": ["My {item}! I found you!", "Ha! {item}, you are come home."],
	"found_other": ["Eh? Somebody's {item} is sleeping here.", "This is not mine. Mark is {mark}..."],
	"trap": ["Flour on the floor. Let thief walk in it.", "Tonight the floor is my witness."],
	"let_go": ["Is only a {item}. Heart is lighter without it.", "Heaven will settle it. I go eat."],
	"plant": ["(humming innocently)", "This chest look lonely. I help."],
	"tipoff": ["I should not say... but I saw {who} at your chest.", "Brother, be careful of {who}. I saw something."],
	"stash_gone": ["WHERE IS IT. Who touch my log?!", "Somebody steal from thief? Is no honour anymore!"],
	"wake_thief": ["Who is there?! Thief! THIEF!", "Eh?! Get away from my chest!"],
}

var sim
var rng: RandomNumberGenerator
var stashes: Array = []          # this temple's hiding places
var ground_returns := {}         # finder id -> item id they intend to return
var thefts: Array = []           # the truth: {id, item, thief, victim, t, method, clues, discovered, resolved, framed}
var scents := {}                 # disciple id -> Array of {tag, t}
var traps := {}                  # owner id -> true (flour around their chest)
var pursuits := {}               # victim id -> {item, suspect, conf, action, tries, clues}
var lurks := {}                  # "victim:thief" -> times the victim noticed them hanging around
var stats := {"cased": 0, "thefts": 0, "stashed": 0, "framed": 0, "rumours": 0, "sabotage": 0,
	"confronts": 0, "reports": 0, "returned": 0, "found": 0, "stolen_back": 0, "traps": 0, "caught": 0}
var _theft_id := 0
var _rumour_id := 0


## Nearest walkable tile to a hand-made-map coordinate, so fixed spots survive generated layouts.
func _near(t: Vector2i) -> Vector2i:
	var m = sim.map
	if m.walkable(t):
		return t
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) + absi(dy) == r and m.walkable(t + Vector2i(dx, dy)):
					return t + Vector2i(dx, dy)
	return m.BOARD_FRONT


## Where a hiding place is in this temple: in the building its name gives, so the "hollow log in
## the Woodshed" is in the Woodshed on a generated temple too.
func _stash_tile(st: Dictionary) -> Vector2i:
	var m = sim.map
	var old: Vector2i = st["tile"]
	match st["id"]:
		"log":
			# HIDE_SPOT can be reassigned to a scenic secret place during
			# generation. The hollow log is the actual Woodshed prop.
			for tile in m.objects:
				if m.objects[tile] == "log":
					st["prop_tile"] = tile
					return m.walkable_near(tile)
			return Vector2i(-1, -1)
		"woodpile":
			return m.spot_in(["woodshed"], old, 1)
		"rice_jar":
			return m.spot_in(["refectory"], old)
		"altar":
			return m.INCENSE_SPOT + Vector2i(-1, 0)
		"well":
			return m.WELL_SIDE
		"plum_tree":
			if m.layout.is_empty():
				return old
			var best := Vector2i(-1, -1)
			for t in m.objects.keys():
				if m.objects[t] == "tree" and m.room_at(t) == "courtyard":
					var w: Vector2i = m.walkable_near(t + Vector2i(0, 1))
					if best.x < 0 or m.idx(w) < m.idx(best):
						best = w
			return best if best.x >= 0 else m.BOARD_FRONT
	return old


func setup(s) -> void:
	sim = s
	rng = s.rng
	var pool := STASH_POOL.duplicate(true)
	for st in pool:
		var tile := _stash_tile(st)
		st["tile"] = _near(tile) if tile.x >= 0 else tile
	Seeded.shuffle(pool, rng)
	for st in pool:
		if stashes.size() >= 4:
			break
		var t: Vector2i = st["tile"]
		if not sim.map.walkable(t):
			continue
		stashes.append(st)
	# The map's interactive log must also be a registered hiding place.
	if not stashes.any(func(st): return st.id == "log"):
		for st in pool:
			if st.id == "log" and st.has("prop_tile") and sim.map.walkable(st.tile):
				if stashes.size() >= 4:
					stashes.pop_back()
				stashes.append(st)
				break
	# Some precious things are worn, not kept in the chest: they can be picked from a sleeve.
	for d in sim.cast:
		for it in d.items:
			it["stash"] = ""
			if WORN_ITEMS.has(it["name"]) and rng.randf() < 0.5:
				it["location"] = "worn"
		scents[d.id] = []


## For people who join after setup (the player character).
func register(d) -> void:
	if not scents.has(d.id):
		scents[d.id] = []
	for it in d.items:
		if not it.has("stash"):
			it["stash"] = ""


func pick(kind: String, subs: Dictionary = {}) -> String:
	var options: Array = BARKS.get(kind, ["..."])
	var line: String = options[rng.randi_range(0, options.size() - 1)]
	for k in subs.keys():
		line = line.replace("{" + str(k) + "}", str(subs[k]))
	return line


func say(d, kind: String, subs: Dictionary = {}) -> void:
	d.say(pick(kind, subs))


static func dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func active(d) -> bool:
	return not d.get("gone") and not d.is_down()


# ---------------------------------------------------------------- per-minute upkeep

func step(_m: float) -> void:
	_minute()   # main.gd steps the sim in whole game minutes


func _minute() -> void:
	var now: float = sim.total_minutes
	if int(now) % 10 != 0:
		return
	for d in sim.cast:
		if not active(d):
			continue
		# Scent: what you've been doing clings to you for a while.
		var tag: String = ACTIVITY_SCENT.get(d.activity, "")
		if tag != "":
			var arr: Array = scents[d.id]
			if arr.is_empty() or arr[arr.size() - 1]["tag"] != tag:
				arr.append({"tag": tag, "t": now})
			if arr.size() > 12:
				arr.remove_at(0)
		_maybe_stumble_on_stash(d)
		notice_ground_valuable(d, d.tile)


## The smells someone carries right now: their home smell plus anything from the last half day.
func scents_of(d, within: float = 720.0) -> Array:
	var out: Array = [HOME_SCENT.get(d.home, "nothing much")]
	for s in scents.get(d.id, []):
		if sim.total_minutes - float(s["t"]) <= within and not out.has(s["tag"]):
			out.append(s["tag"])
	return out


func robe_thread(d) -> String:
	match d.role:
		"prior":
			return "a brown thread from an Elder's robe"
		"outer":
			return "a grey thread from an outer disciple's robe"
	return "a blue thread from an inner disciple's robe"


func new_day() -> void:
	# Old lurk sightings fade; pursuits that went nowhere for days are dropped.
	for k in lurks.keys():
		lurks[k] = maxi(0, int(lurks[k]) - 1)
	for vid in pursuits.keys():
		var p: Dictionary = pursuits[vid]
		p["tries"] = int(p["tries"]) + 1
		if int(p["tries"]) > 6:
			pursuits.erase(vid)


# ---------------------------------------------------------------- the grudge ladder (§13)

## Called whenever a grudge grows. Picks the next rung for this personality.
func consider_grudge(d, other) -> void:
	if not active(d) or not active(other) or other.get("gone"):
		return
	var g: float = d.rel_to(other.id)["grudge"]
	var hot_headed: bool = d.tv("pride") > 0.55 and (d.tv("temper") > 0.6 or d.tv("courage") > 0.7)
	if hot_headed and g >= 0.4 and not d.challenged.has(other.id) and other.role != "prior":
		sim.combat.issue_challenge(d, other)
		return
	if not d.scheme.is_empty() or g < 0.3:
		return
	var petty: float = d.tv("pride") * 0.4 + d.tv("greed") * 0.3 + (1.0 - d.tv("honesty")) * 0.3
	var ruthless: float = (1.0 - d.tv("kindness")) * 0.5 + (1.0 - d.tv("honesty")) * 0.5
	if bool(d.get("ordained")):
		# Vows hold most monks back from revenge. Not all.
		petty *= 0.6
		ruthless *= 0.6
	var cowardly: float = 1.0 - d.tv("courage")
	if g >= 0.7 and ruthless > 0.6:
		if cowardly > 0.5 or rng.randf() < 0.5:
			_start_frame(d, other)
		else:
			sim.law.false_accusation(d, other)
		return
	if g >= 0.5 and petty >= 0.55:
		_start_scheme(d, other, "steal", other)
		return
	if g >= 0.4 and petty >= 0.45 and d.role == "outer" and _once_per(d, "sabotage:%d" % other.id):
		d.scheme = {"type": "sabotage", "target": other.id, "stage": "waiting"}
		sim.log_event("%s decides %s's chores could use some... help." % [sim.link(d), sim.link(other)], false)
		return
	if g >= 0.3 and (d.tv("sociability") > 0.5 or d.coping == "gossip") and d.tv("honesty") < 0.6 and _once_per(d, "rumour:%d" % other.id):
		d.scheme = {"type": "rumour", "target": other.id, "stage": "waiting"}
		sim.log_event("%s starts thinking of a nasty story about %s." % [sim.link(d), sim.link(other)], false)
		return
	if g >= 0.3 and _once_per(d, "cold:%d" % other.id):
		sim.log_event("%s is giving %s the cold shoulder." % [sim.link(d), sim.link(other)], true)


func _once_per(d, key: String) -> bool:
	var k := "%d:%d:%s" % [sim.day(), d.id, key]
	if sim.fired.has(k):
		return false
	sim.fired[k] = true
	return true


func _chest_loot(owner) -> Array:
	return owner.items.filter(func(it): return keepsake_at(it,sim.item_world.chest_of(owner.id)))


func _worn_loot(owner) -> Array:
	return owner.items.filter(func(it): return keepsake_at(it,sim.item_world.worn_by(owner.id)))


func _start_scheme(d, target, type: String, owner) -> void:
	if _chest_loot(owner).is_empty() and _worn_loot(owner).is_empty():
		return
	d.scheme = {"type": type, "target": target.id, "owner": owner.id, "stage": "casing", "seen": 0, "safe": [], "method": ""}
	d.add_memory("Decided %s must lose something precious." % target.short_name(), 0.9)
	sim.log_event("%s decides %s must lose something precious. First, learn their routine." % [sim.link(d), sim.link(target)], false)
	d.say("(thinking dark thoughts about %s)" % target.given_name)


## Framing: steal from a third person and plant it in the hated one's chest, then tip off the victim.
func _start_frame(d, target) -> void:
	var owner = null
	var best := -INF
	for o in sim.cast:
		if o == d or o == target or not active(o) or o.role == "prior":
			continue
		if _chest_loot(o).is_empty():
			continue
		var s: float = -float(d.rel_to(o.id)["affection"]) + rng.randf() * 0.5
		if s > best:
			best = s
			owner = o
	if owner == null:
		return
	_start_scheme(d, target, "frame", owner)
	if d.scheme.is_empty():
		return
	d.scheme["stage"] = "waiting"
	d.scheme["method"] = "empty_room"
	sim.log_event("%s plots to steal from %s and make it look like %s did it." % [sim.link(d), sim.link(owner), sim.link(target)], false)


# ---------------------------------------------------------------- goals for the utility mind

## Extra goals this file offers a disciple's mind (see disciple.gd candidates()).
func candidates(d, night: bool) -> Array:
	var c: Array = []
	if d.get("gone"):
		return c
	if not night and sim.kin != null and not sim.kin.ghosts.guide_for(d).is_empty():
		c.append({"key":"crime_guided_search", "score":0.91})
	if not night and d.carrying != null and d.carrying.get("trophy",false) and d.carrying.owner == d.id:
		if sim.wardrobe.used(d) < sim.wardrobe.CAPACITY:
			c.append({"key":"crime_store_trophy","score":1.16})
	elif not night and d.carrying == null and _own_trophy(d).size()>0:
		c.append({"key":"crime_collect_trophy","score":0.91})
	if ground_returns.has(d.id):
		if d.carrying == null or d.carrying["id"] != ground_returns[d.id]:
			ground_returns.erase(d.id)
		else:
			c.append({"key": "crime_return_valuable", "score": 1.18})
	var m: float = sim.minute_of_day()
	if not d.scheme.is_empty():
		var sc: Dictionary = d.scheme
		var target = sim.by_id.get(sc["target"])
		if target == null or target.get("gone"):
			d.scheme = {}
			return c
		var owner = sim.by_id.get(sc.get("owner", sc["target"]))
		match sc["stage"]:
			"casing":
				if not night and not target.asleep and sim.total_minutes >= float(sc.get("next", 0.0)):
					c.append({"key": "crime_case", "score": 0.86})
			"waiting":
				match sc["type"]:
					"rumour":
						if not night:
							c.append({"key": "crime_rumour", "score": 0.8})
					"sabotage":
						var chores: Dictionary = sim.event_by_id("chores")
						if not chores.is_empty() and m >= float(chores["start"]) and m < float(chores["end"]) - 30.0 and target.duty_room != "":
							c.append({"key": "crime_sabotage", "score": 0.92})
					_:
						if _strike_window(d, owner, sc.get("method", "empty_room")):
							c.append({"key": "crime_steal", "score": 1.2})
			"carrying":
				if sc["type"] == "frame":
					if sim.theft_window(d, target):
						c.append({"key": "crime_plant", "score": 1.2})
				else:
					c.append({"key": "crime_stash", "score": 1.2})
			"tipoff":
				if not night and owner != null and not owner.asleep and active(owner):
					c.append({"key": "crime_tipoff", "score": 0.9})
	if pursuits.has(d.id) and not night:
		var p: Dictionary = pursuits[d.id]
		var s = sim.by_id.get(p["suspect"], null)
		var ok := true
		if p["action"] == "confront" and (s == null or s.asleep or not active(s) or str(s.goal_key).begins_with("attend:") or s.fight != null):
			ok = false
		if p["action"] == "steal_back" and s != null and not sim.theft_window(d, s) and _known_stash(d, p) == null:
			ok = false
		if ok:
			c.append({"key": "crime_pursue", "score": 0.9})
	return c


func make_plan(d, key: String) -> Array:
	var sc: Dictionary = d.scheme
	match key:
		"crime_guided_search":
			return sim.kin.ghosts.guide_plan(d)
		"crime_return_valuable":
			return _plan_ground_return(d)
		"crime_collect_trophy":
			var found := _own_trophy(d)
			if not found.is_empty():
				return [{"walk":found.tile,"text":"Going to recover the awarded trophy"},{"act":"look","mins":1.0,"text":"Recovering the trophy","done":_collect_trophy.bind(d,found.tile,found.uid)}]
		"crime_store_trophy":
			if d.carrying != null:
				return [{"walk":d.bed_tile,"text":"Taking the trophy to my chest"},{"act":"look","mins":2.0,"text":"Storing the trophy","done":_store_trophy.bind(d,int(d.carrying.id))}]
		"crime_case":
			var target = sim.by_id[sc["target"]]
			var spot := _near_tile(target.tile, 3)
			return [{"walk": spot, "text": "Keeping an eye on %s" % target.short_name()},
				{"act": "case", "mins": 8.0, "text": "Watching %s's routine" % target.short_name(), "cover": "Idling, admiring the roof tiles",
					"done": _observe.bind(d, target)}]
		"crime_steal":
			var owner = sim.by_id[sc.get("owner", sc["target"])]
			if sc.get("method", "") == "pickpocket":
				return [{"walk": _near_tile(owner.tile, 1), "text": "Squeezing past %s" % owner.short_name()},
					{"act": "steal", "mins": 1.0, "text": "Lifting from %s's sleeve" % owner.short_name(), "cover": "Squeezing past to the rice pot",
						"done": _pickpocket.bind(d, owner)}]
			var night_txt := " in the dark" if sc.get("method", "") == "night" else ""
			return [{"walk": owner.bed_tile, "text": "Sneaking to %s's chest%s" % [owner.short_name(), night_txt]},
				{"act": "steal", "mins": 3.0, "text": "Opening %s's chest" % owner.short_name(), "cover": "Rummaging near a bed",
					"done": do_theft.bind(d, owner)}]
		"crime_stash":
			var st: Dictionary = _choose_stash(d)
			sc["stash"] = st
			return [{"walk": st["tile"], "text": "Carrying something hidden in a pouch"},
				{"act": "hide", "mins": 2.0, "text": "Hiding the loot in %s" % st["name"], "cover": "Poking around",
					"done": hide_loot.bind(d)}]
		"crime_plant":
			var target = sim.by_id[sc["target"]]
			return [{"walk": target.bed_tile, "text": "Sneaking to %s's chest" % target.short_name()},
				{"act": "hide", "mins": 2.0, "text": "Planting the loot in %s's chest" % target.short_name(), "cover": "Rummaging near a bed",
					"done": _plant.bind(d, target)}]
		"crime_tipoff":
			var owner = sim.by_id[sc["owner"]]
			return [{"walk": _near_tile(owner.tile, 1), "text": "Finding %s for a quiet word" % owner.short_name()},
				{"act": "chat", "mins": 5.0, "text": "Whispering lies to %s" % owner.short_name(), "cover": "Chatting with %s" % owner.short_name(),
					"done": _tipoff.bind(d, owner)}]
		"crime_rumour":
			var listener = sim.pick_chat_partner(d)
			if listener == null or listener.id == sc["target"]:
				return []
			return [{"walk": _near_tile(listener.tile, 1), "text": "Looking for %s" % listener.short_name()},
				{"act": "chat", "mins": 8.0, "text": "Spreading a story about %s" % sim.by_id[sc["target"]].short_name(),
					"cover": "Chatting with %s" % listener.short_name(), "done": _rumour.bind(d, listener)}]
		"crime_sabotage":
			var target = sim.by_id[sc["target"]]
			var room: String = target.duty_room
			var t: Vector2i = sim.map.dustiest_tile(room, d.id + 7)
			if t.x < 0:
				return []
			return [{"walk": t, "text": "Slipping into the %s" % sim.map.room_name(room)},
				{"act": "sabotage", "mins": 4.0, "text": "Kicking dust over %s's clean floor" % target.short_name(), "cover": "Passing through",
					"done": _sabotage.bind(d, target, room)}]
		"crime_pursue":
			return _plan_pursuit(d)
	return []


func _near_tile(t: Vector2i, r: int) -> Vector2i:
	for k in range(1, r + 1):
		for off in [Vector2i(k, 0), Vector2i(-k, 0), Vector2i(0, k), Vector2i(0, -k)]:
			if sim.map.walkable(t + off):
				return t + off
	return t


# ---------------------------------------------------------------- casing a routine

func _observe(d, target) -> void:
	var sc: Dictionary = d.scheme
	if sc.is_empty():
		return
	sc["seen"] = int(sc["seen"]) + 1
	sc["next"] = sim.total_minutes + 120.0   # watch at different times of day
	stats["cased"] += 1
	var what: String = target.goal_text
	if str(target.goal_key).begins_with("attend:"):
		var ev: Dictionary = sim.event_by_id(target.goal_key.substr(7))
		if not ev.is_empty() and not sc["safe"].has(ev["name"]):
			sc["safe"].append(ev["name"])
	if rng.randf() < 0.3:
		say(d, "case")
	sim.log_event("%s watches %s (%s) and takes careful note." % [sim.link(d), sim.link(target), what], false)
	# Being watched can be noticed: by the target, or by anyone nearby.
	for o in sim.cast:
		if o == d or not active(o) or o.asleep or dist(o.tile, d.tile) > 6:
			continue
		var chance: float = 0.15 + 0.3 * o.tv("curiosity") - d.fortune
		if o == target:
			chance += 0.15
		if rng.randf() < chance:
			var key := "%d:%d" % [target.id, d.id]
			lurks[key] = int(lurks.get(key, 0)) + 1
			if o == target:
				say(o, "lurk_seen", {"who": d.given_name})
				o.add_memory("%s keeps hanging around me." % d.short_name(), 0.4)
				sim.log_event("%s notices %s hanging around again." % [sim.link(o), sim.link(d)], true)
			else:
				o.beliefs["lurk:%d:%d" % [d.id, target.id]] = {"kind": "lurk", "who": d.id, "near": target.id, "source": "saw it"}
	if int(sc["seen"]) >= 2:
		var owner = sim.by_id[sc.get("owner", sc["target"])]
		var bold: float = d.tv("courage") * 0.5 + d.tv("greed") * 0.3 + (1.0 - d.tv("honesty")) * 0.2
		var method := "empty_room"
		if not _worn_loot(owner).is_empty() and (_chest_loot(owner).is_empty() or bold > 0.55):
			method = "pickpocket"
		elif bold > 0.6 and not _chest_loot(owner).is_empty():
			method = "night"
		if _chest_loot(owner).is_empty() and method != "pickpocket":
			d.scheme = {}
			return
		sc["method"] = method
		sc["stage"] = "waiting"
		var when := "when the dormitory is empty"
		if not sc["safe"].is_empty():
			when = "during %s" % ", ".join(PackedStringArray(sc["safe"])).to_lower()
		match method:
			"night":
				when = "in the dead of night, while they sleep"
			"pickpocket":
				when = "at a meal, from their person"
		sim.log_event("%s knows %s's routine now. They will strike %s." % [sim.link(d), sim.link(owner), when], false)


func _strike_window(d, owner, method: String) -> bool:
	if owner == null or not active(owner):
		return false
	var m: float = sim.minute_of_day()
	match method:
		"night":
			if not (m >= 30.0 and m < 230.0) or not owner.asleep:
				return false
			return not _chest_loot(owner).is_empty()
		"pickpocket":
			return owner.activity == "eat" and not _worn_loot(owner).is_empty() and owner.activity_left > 4.0
	return sim.theft_window(d, owner)


# ---------------------------------------------------------------- the theft itself

## True if the dorm is empty enough to open the owner's chest (the existing empty-room rule).
func theft_window(thief, victim) -> bool:
	var m: float = sim.minute_of_day()
	if m >= 1260.0 or m < 300.0:
		return false
	if _chest_loot(victim).is_empty():
		return false
	if sim.map.room_at(victim.tile) == victim.dorm and not victim.get("gone"):
		return false
	if dist(victim.tile, victim.bed_tile) < 12 and not victim.get("gone"):
		return false
	for d in sim.cast:
		if d != thief and not d.asleep and active(d) and sim.map.room_at(d.tile) == victim.dorm:
			return false
	return true


func _new_record(thief, owner, it: Dictionary, method: String) -> Dictionary:
	_theft_id += 1
	var rec := {"id": _theft_id, "item": it, "thief": thief.id, "victim": owner.id, "t": sim.total_minutes,
		"method": method, "clues": [], "discovered": false, "resolved": false,
		"framed": thief.scheme.get("type", "") == "frame", "scapegoat": thief.scheme.get("target", -1)}
	thefts.append(rec)
	stats["thefts"] += 1
	return rec


func record_for(it: Dictionary) -> Dictionary:
	for i in range(thefts.size() - 1, -1, -1):
		if thefts[i]["item"] == it and not thefts[i]["resolved"]:
			return thefts[i]
	return {}


func latest_record(it: Dictionary) -> Dictionary:
	for i in range(thefts.size() - 1, -1, -1):
		if thefts[i].item == it:
			return thefts[i]
	return {}


func do_theft(thief, victim, selected_id := -1) -> void:
	if thief == null or victim == null or thief == victim or thief.tile != victim.bed_tile or not active(thief) or thief.asleep or thief.fight != null or thief.carrying != null:
		return
	var best = null
	var best_score := -1.0
	for it in _chest_loot(victim):
		if selected_id >= 0 and int(it["id"]) != selected_id:
			continue
		var s: float = float(it["value"]) * (0.5 + thief.tv("greed")) + rng.randf()
		if s > best_score:
			best_score = s
			best = it
	if best == null:
		thief.scheme = {}
		return
	var method: String = thief.scheme.get("method", "empty_room")
	if method == "" or method == "pickpocket":
		method = "empty_room"
	if not sim.item_world.move_from(best.item_id, sim.item_world.chest_of(victim.id), sim.item_world.pouch_of(thief.id), thief.id, "steal"):
		return
	var rec := _new_record(thief, victim, best, method)
	best["location"] = "carried by " + thief.short_name()
	thief.carrying = best
	thief.scheme["stage"] = "carrying"
	thief.scheme["item_id"] = best["id"]
	thief.add_memory("Took %s's %s from their chest." % [victim.short_name(), best["name"]], 0.9)
	sim.log_event("%s takes %s's %s (marked with %s) from the chest in the %s." % [sim.link(thief), sim.link(victim), best["name"], best["mark"], sim.map.room_name(victim.dorm)], false)
	# Clues left at the chest. Good Fortune makes for a tidier thief.
	rec["clues"].append({"kind": "scent", "tag": scents_of(thief, 240.0)[-1], "t": sim.total_minutes})
	if not sim.roll(thief, 0.7):
		rec["clues"].append({"kind": "thread", "text": robe_thread(thief), "role": thief.role})
	if victim.tv("diligence") > 0.6 and not sim.roll(thief, 0.4 + 0.5 * thief.fighting):
		rec["clues"].append({"kind": "scratches", "text": "fresh scratches round the chest's little lock"})
	if traps.has(victim.id):
		traps.erase(victim.id)
		rec["clues"].append({"kind": "flour", "who": thief.id})
		sim.log_event("%s steps right in %s's flour. White footprints lead away from the chest." % [sim.link(thief), sim.link(victim)], false)
	# Witnesses.
	for d in sim.cast:
		if d == thief or not active(d):
			continue
		var near: int = dist(d.tile, thief.tile)
		if method == "night":
			# Sleepers might wake: the owner most of all.
			if d.asleep and sim.map.room_at(d.tile) == victim.dorm:
				var wake: float = (0.25 if d == victim else 0.08) + 0.15 * d.tv("curiosity")
				if not sim.roll(thief, 1.0 - wake):
					_caught_in_act(thief, d, victim, best, rec)
					return
			continue
		if d.asleep or near > 6 or not sim.map.in_view(d.tile, thief.tile):
			continue
		var notice: float = 0.4 + 0.4 * d.tv("curiosity")
		if sim.map.room_at(d.tile) != victim.dorm:
			notice = 0.15 + 0.2 * d.tv("curiosity")
		if not sim.roll(thief, 1.0 - notice) and not sim.conversations.ventures.covers(thief, d):
			_add_witness(d, thief, victim, best,rec.id)


func _add_witness(d, thief, victim, it: Dictionary, theft_id := -1) -> void:
	var key: String = "theft:%d" % it["id"]
	d.beliefs[key] = {"kind": "theft", "thief": thief.id, "victim": victim.id, "item": it["name"], "item_id": it["id"], "source": "saw it"}
	d.bark("witness", {"thief": thief.given_name, "victim": victim.given_name})
	d.add_memory("Saw %s at %s's things." % [thief.short_name(), victim.short_name()], 0.8)
	sim.log_event("%s sees %s at %s's things!" % [sim.link(d), sim.link(thief), sim.link(victim)], false)
	if sim.get("word") != null:
		sim.word.witness(d, thief, "theft", "taking %s's %s" % [victim.short_name(), it["name"]], victim, {"item_id": it["id"],"theft_id":theft_id})
		if theft_id >= 0:
			sim.conversations.encounters.register(d,thief,it)


func _pickpocket(thief, victim) -> void:
	var worn := _worn_loot(victim)
	if thief.carrying != null or worn.is_empty() or not active(thief) or thief.asleep or thief.fight != null or not active(victim) or dist(thief.tile, victim.tile) > 2 or not sim.map.in_view(thief.tile,victim.tile):
		return
	var it: Dictionary = worn[rng.randi_range(0, worn.size() - 1)]
	if not sim.item_world.fits(sim.item_world.get_item(it.item_id),sim.item_world.pouch_of(thief.id)):
		return
	say(thief, "pickpocket")
	# The victim may feel the tug.
	var feel: float = 0.15 + 0.25 * victim.tv("curiosity") - 0.3 * thief.tv("greed") * 0.5
	if not sim.roll(thief, 1.0 - feel):
		var attempt := _new_record(thief,victim,it,"pickpocket")
		_caught_in_act(thief, victim, victim, it, attempt)
		return
	if not sim.item_world.move_from(it.item_id,sim.item_world.worn_by(victim.id),sim.item_world.pouch_of(thief.id),thief.id,"pickpocket"):
		return
	var rec := _new_record(thief,victim,it,"pickpocket")
	it["location"] = "carried by " + thief.short_name()
	thief.carrying = it
	thief.scheme["stage"] = "carrying"
	thief.scheme["item_id"] = it["id"]
	thief.add_memory("Lifted %s's %s right off them." % [victim.short_name(), it["name"]], 0.9)
	sim.log_event("%s lifts the %s from %s in the crowd." % [sim.link(thief), it["name"], sim.link(victim)], false)
	rec["clues"].append({"kind": "scent", "tag": scents_of(thief, 240.0)[-1], "t": sim.total_minutes})
	for d in sim.cast:
		if d != thief and d != victim and active(d) and not d.asleep and dist(d.tile, thief.tile) <= 3 and sim.map.in_view(d.tile, thief.tile):
			if not sim.roll(thief, 0.75 - 0.2 * d.tv("curiosity")):
				_add_witness(d, thief, victim, it)


## Caught red-handed (§14 point 4): the item goes straight back and the Hall skips the trial.
func _caught_in_act(thief, catcher, victim, it: Dictionary, rec: Dictionary) -> void:
	var destination: String = sim.item_world.worn_by(victim.id) if rec.method == "pickpocket" else sim.item_world.chest_of(victim.id)
	if not keepsake_at(it, destination) and not sim.item_world.move(it.item_id, destination, victim.id, "recover"):
		return
	stats["caught"] += 1
	it["location"] = "worn" if rec["method"] == "pickpocket" else "chest"
	rec["resolved"] = true
	rec["discovered"] = true
	thief.scheme = {}
	thief.carrying = null
	catcher.asleep = false
	if catcher.activity == "sleep":
		catcher.activity_left = 0.0
	say(catcher, "wake_thief")
	say(thief, "caught")
	thief.face -= 0.3
	catcher.add_memory("Caught %s red-handed with %s's %s." % [thief.short_name(), victim.short_name(), it["name"]], 1.0)
	victim.add_grudge(thief, 0.4, "caught with their hand in my things")
	sim.log_event("[b]Thief![/b] %s catches %s red-handed with %s's %s!" % [sim.link(catcher), sim.link(thief), sim.link(victim), it["name"]], true)
	if sim.get("word") != null:   # the catcher still has to reach an Elder (word.gd)
		sim.word.witness(catcher, thief, "theft", "stealing %s's %s" % [victim.short_name(), it["name"]], victim, {"item_id": it["id"]})
	else:
		sim.law.caught_red_handed(thief, catcher, victim, it)


func _choose_stash(d) -> Dictionary:
	# Bold thieves keep it close (under the mattress); careful ones go far.
	var caution: float = (1.0 - d.tv("courage")) * 0.7 + d.tv("diligence") * 0.3
	var best: Dictionary = {"id": "mattress:%d" % d.id, "name": "under %s's own mattress" % d.short_name(), "tile": d.bed_tile, "far": 0.1}
	var best_s: float = 0.6 - caution
	for st in stashes:
		var s: float = float(st["far"]) * caution + rng.randf() * 0.25
		if s > best_s:
			best_s = s
			best = st
	return best


func hide_loot(thief) -> void:
	var it = thief.carrying
	if it == null:
		return
	var sc: Dictionary = thief.scheme
	var st: Dictionary = sc.get("stash", {})
	if st.is_empty() or thief.tile != st.tile or not keepsake_at(it, sim.item_world.pouch_of(thief.id)):
		return
	var container: String = "stash:" + str(st.id)
	if not sim.item_world.containers.has(container):
		sim.item_world.add_container(container, "hidden")
	if not sim.item_world.move(it.item_id, container, thief.id, "hide"):
		return
	it["location"] = "hidden in " + st["name"] if not str(st["id"]).begins_with("mattress") else "hidden " + st["name"]
	it["stash"] = st["id"]
	var record := record_for(it)
	if record.get("thief",-1) == thief.id:
		record.hidden_at = {"tile":st.tile, "name":st.name, "container":container}
	thief.carrying = null
	sc["stage"] = "done"
	stats["stashed"] += 1
	var victim = sim.by_id[sc["target"]]
	var r: Dictionary = thief.rel_to(victim.id)
	Why.shift(thief, victim, "grudge", maxf(0.0, float(r["grudge"]) - 0.3), "I took their thing, so we are nearly even")
	thief.mood = minf(1.0, thief.mood + 0.2)
	thief.bark("hide")
	thief.add_memory("Hid the %s in %s. Feels even now." % [it["name"], st["name"]], 0.7)
	sim.log_event("%s hides the %s in %s. Grudge eases." % [sim.link(thief), it["name"], st["name"]], false)
	# Someone may have seen them poking around there.
	for o in sim.cast:
		if o != thief and active(o) and not o.asleep and dist(o.tile, thief.tile) <= 2 and sim.map.in_view(o.tile, thief.tile) and rng.randf() < 0.25 + 0.3 * o.tv("curiosity") - thief.fortune:
			o.beliefs["stash:%d" % it["id"]] = {"kind": "stash", "who": thief.id, "stash": st["id"], "where": st["name"], "source": "saw it"}
			sim.log_event("%s sees %s hide the %s at %s." % [sim.link(o), sim.link(thief), it.name, st.name], false)
	thief.scheme = {}


func _plant(thief, target) -> void:
	var it = thief.carrying
	if it == null:
		thief.scheme = {}
		return
	if thief.tile != target.bed_tile or not keepsake_at(it, sim.item_world.pouch_of(thief.id)):
		return
	if sim.wardrobe.used(target) >= sim.wardrobe.CAPACITY:
		thief.scheme = {"type":"steal","stage":"carrying","target":it.owner,"owner":it.owner}
		return
	if not sim.item_world.move(it.item_id, sim.item_world.chest_of(target.id), thief.id, "plant"):
		return
	it["location"] = "planted in %s's chest" % target.short_name()
	it["stash"] = "chest:%d" % target.id
	thief.carrying = null
	thief.scheme["stage"] = "tipoff"
	stats["framed"] += 1
	say(thief, "plant")
	thief.add_memory("Put the %s in %s's chest. Now we see." % [it["name"], target.short_name()], 0.9)
	sim.log_event("%s plants the stolen %s in %s's chest." % [sim.link(thief), it["name"], sim.link(target)], false)


func _tipoff(thief, owner) -> void:
	var sc: Dictionary = thief.scheme
	if sc.is_empty():
		return
	var target = sim.by_id[sc["target"]]
	var it = _item_by_id(sc.get("item_id", -1))
	thief.scheme = {}
	if it == null or dist(thief.tile, owner.tile) > 3:
		return
	say(thief, "tipoff", {"who": target.given_name})
	owner.beliefs["theft:%d" % it["id"]] = {"kind": "theft", "thief": target.id, "victim": owner.id, "item": it["name"], "item_id": it["id"],
		"source": "heard from " + thief.short_name(), "false": true}
	owner.add_memory("%s says they saw %s at my chest." % [thief.short_name(), target.short_name()], 0.8)
	sim.log_event("%s whispers to %s that %s was at their chest. (It is a lie.)" % [sim.link(thief), sim.link(owner), sim.link(target)], false)
	if not it["missed"]:
		it["missed"] = true
		owner.add_memory("My %s is gone from my chest." % it["name"], 0.9)
		sim.log_event("%s rushes to check their chest: the %s is gone!" % [sim.link(owner), it["name"]], true)
		owner.mood = maxf(-1.0, owner.mood - 0.4)
		var rec := record_for(it)
		if not rec.is_empty():
			rec["discovered"] = true
	_investigate(owner, it)


func _rumour(d, listener) -> void:
	var sc: Dictionary = d.scheme
	d.scheme = {}
	if sc.is_empty() or dist(d.tile, listener.tile) > 3:
		return
	var target = sim.by_id[sc["target"]]
	_rumour_id += 1
	stats["rumours"] += 1
	var charge: String = ["wine", "meat", "slack"][rng.randi_range(0, 2)]
	var text: String = {"wine": "drinks wine in the woodshed", "meat": "eats meat behind the Refectory", "slack": "sleeps through chores every day"}[charge]
	say(d, "rumour", {"who": target.given_name})
	listener.beliefs["rumour:%d" % _rumour_id] = {"kind": "rumour", "about": target.id, "charge": charge, "text": text,
		"source": "heard from " + d.short_name(), "false": true, "liar": d.id}
	_hear_rumour(listener, target, text)
	var r: Dictionary = d.rel_to(target.id)
	Why.shift(d, target, "grudge", maxf(0.0, float(r["grudge"]) - 0.1), "spreading a story about them eased it")
	sim.log_event("%s tells %s that %s %s. (Not true.)" % [sim.link(d), sim.link(listener), sim.link(target), text], false)


func _hear_rumour(listener, target, text: String) -> void:
	var r: Dictionary = listener.rel_to(target.id)
	Why.shift(listener, target, "respect", float(r["respect"]) - 0.1, "I heard a nasty story about them")
	Why.shift(listener, target, "affection", float(r["affection"]) - 0.05, "I heard a nasty story about them")
	listener.add_memory("Heard %s %s." % [target.short_name(), text], 0.4)


func _sabotage(d, target, room: String) -> void:
	d.scheme = {}
	stats["sabotage"] += 1
	say(d, "sabotage")
	var map = sim.map
	var c: Vector2i = d.tile
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var t := c + Vector2i(dx, dy)
			if map.is_indoor_floor(t):
				map.dust[map.idx(t)] = minf(1.0, map.dust[map.idx(t)] + 0.5)
	target.chores_done = false
	var r: Dictionary = d.rel_to(target.id)
	Why.shift(d, target, "grudge", maxf(0.0, float(r["grudge"]) - 0.15), "spoiling their chores eased it")
	sim.log_event("%s kicks dust all over the part of the %s that %s just cleaned." % [sim.link(d), map.room_name(room), sim.link(target)], false)


func _item_by_id(item_id: int) -> Variant:
	for it in sim.items:
		if it["id"] == item_id:
			return it
	return null


# ---------------------------------------------------------------- gossip (npc-minds.md §6)

func share_gossip(teller, listener) -> void:
	for key in teller.beliefs.keys():
		if listener.beliefs.has(key):
			continue
		var b: Dictionary = teller.beliefs[key]
		if b.has("incident") and sim.conversations.information.sealed(teller,"incident:%d" % b.incident):
			continue
		var kind: String = b.get("kind", "theft")
		var subject_id: int = int(b.get("thief", b.get("who", b.get("about", -1))))
		if subject_id == teller.id or (subject_id == listener.id and kind != "rumour"):
			continue
		if teller.tv("honesty") < 0.25 and rng.randf() < 0.5:
			continue
		var subject = sim.by_id.get(subject_id)
		if subject == null:
			continue
		var copy := b.duplicate()
		copy["source"] = "heard from " + teller.short_name()
		copy["how"] = Provenance.passed(sim, teller, b, 0.6)
		listener.beliefs[key] = copy
		match kind:
			"theft":
				if listener.id == b["victim"]:
					var it = _item_by_id(b["item_id"])
					listener.bark("heard_rumour", {"thief": subject.given_name})
					listener.add_grudge(subject, 0.35, "was seen at my chest")
					sim.log_event("%s hears from %s that %s was seen at their chest." % [sim.link(listener), sim.link(teller), sim.link(subject)], true)
					if it != null:
						_investigate(listener, it)
				else:
					sim.log_event("%s whispers to %s about %s and the %s." % [sim.link(teller), sim.link(listener), sim.link(subject), b["item"]], false)
			"rumour":
				if listener.id == subject_id:
					listener.add_grudge(teller, 0.2, "spreading lies about me")
				else:
					_hear_rumour(listener, subject, b["text"])
					sim.law.maybe_report_rumour(listener, subject, b)
			"stash", "lurk":
				pass


# ---------------------------------------------------------------- finding out (§14 "How you find out")

## Owners check their chest (and what they wear) at bedtime.
func check_chest(d) -> void:
	for it in d.items:
		# An incoming letter has not yet entered the recipient's possessions.
		if it.get("awaiting_delivery",false):
			continue
		# An awarded trophy still lying on the battlefield was never in this chest.
		if it.get("trophy",false) and not it.get("claimed",false) and it.location=="on the ground":
			continue
		if it["missed"] or it["location"] == "chest" or it["location"] == "worn" or d.carrying == it or it.get("set_down_by") == d.id:
			continue
		it["missed"] = true
		d.mood = maxf(-1.0, d.mood - 0.4)
		d.bark("loss", {"item": it["name"]})
		d.add_memory("My %s is gone." % it["name"], 0.9)
		var rec := record_for(it)
		if not rec.is_empty():
			rec["discovered"] = true
		var where := "from their chest" if rec.is_empty() or rec["method"] != "pickpocket" else "from their person"
		if it.get("trophy",false) and not it.get("stored_once",false):
			where="from the battlefield"
		if sim.get("conversations") != null:
			sim.conversations.news.happened("theft_found", [d.id], d.tile, str(it["name"]))
		sim.log_event("%s finds the %s is gone %s!" % [sim.link(d), it["name"], where], true)
		_investigate(d, it)
		if not pursuits.has(d.id) or pursuits[d.id]["item"] != it["id"]:
			d.pending_notice = it


## The victim reads the scene and decides who did it, then what to do about it.
func _investigate(victim, it: Dictionary) -> void:
	var rec := record_for(it)
	var points := {}
	var clues: Array = []
	var add := func(who_id: int, pts: float) -> void:
		if who_id == victim.id:
			return
		points[who_id] = float(points.get(who_id, 0.0)) + pts
	# Witnesses and gossip.
	var key: String = "theft:%d" % it["id"]
	if victim.beliefs.has(key):
		var b: Dictionary = victim.beliefs[key]
		add.call(int(b["thief"]), 2.0 if b["source"] == "saw it" else 1.5)
		clues.append({"kind": "witness" if b.source == "saw it" else "hearsay", "text": "%s (%s)" % [sim.by_id[b["thief"]].short_name(), b["source"]], "who": b["thief"], "witness": victim.id, "weight": 1.0 if b.source == "saw it" else 0.4})
	# Footprints in the dust that don't belong to anyone who sleeps in this room.
	var p0 := _foreign_prints(victim)
	if not p0.is_empty():
		var matches: Array = sim.cast.filter(func(o): return o.dorm != victim.dorm and o.sandal == p0["sandal"] and o.foot_size == p0["size"])
		for o in matches:
			add.call(o.id, 1.2 / float(matches.size()))
		clues.append({"kind": "prints", "text": "%s %s prints by the chest" % [p0["size"], p0["sandal"]], "sandal": p0["sandal"], "size": p0["size"], "weight": 0.7})
		victim.bark("suspect")
	if not rec.is_empty():
		for c in rec["clues"]:
			match c["kind"]:
				"scent":
					if sim.total_minutes - float(c["t"]) < 600.0:
						var smellers: Array = sim.cast.filter(func(o): return o != victim and scents_of(o).has(c["tag"]))
						for o in smellers:
							add.call(o.id, 0.8 / float(maxi(1, smellers.size())))
						clues.append({"kind": "scent", "text": "the chest smells of %s" % c["tag"], "tag": c["tag"], "weight": 0.4})
						sim.log_event("%s sniffs the chest. It smells of %s." % [sim.link(victim), c["tag"]], true)
				"thread":
					var same: Array = sim.cast.filter(func(o): return o != victim and o.role == c["role"])
					for o in same:
						add.call(o.id, 0.6 / float(maxi(1, same.size())))
					clues.append({"kind": "thread", "text": c["text"] + " caught on the chest", "weight": 0.5})
					sim.log_event("%s finds %s caught on the chest." % [sim.link(victim), c["text"]], true)
				"scratches":
					clues.append({"kind": "scratches", "text": c["text"], "weight": 0.1})
					sim.log_event("%s finds %s." % [sim.link(victim), c["text"]], true)
				"flour":
					add.call(int(c["who"]), 3.0)
					clues.append({"kind": "flour", "text": "floury footprints lead to %s's bed" % sim.by_id[c["who"]].short_name(), "who": c["who"], "weight": 2.5})
					sim.log_event("%s follows white floury footprints... straight to %s's bed!" % [sim.link(victim), sim.link(sim.by_id[c["who"]])], true)
	# People seen hanging around.
	for o in sim.cast:
		var n: int = int(lurks.get("%d:%d" % [victim.id, o.id], 0))
		if n > 0:
			add.call(o.id, 0.4 * float(n))
			clues.append({"kind": "lurk", "text": "%s kept hanging around" % o.short_name(), "who": o.id, "weight": 0.3})
	# Prejudice: people suspect their enemies.
	for oid in victim.rel.keys():
		var g: float = victim.rel[oid]["grudge"]
		if g > 0.15:
			add.call(oid, g * 0.6)
	var suspect := -1
	var conf := 0.0
	for oid in points.keys():
		if float(points[oid]) > conf:
			conf = points[oid]
			suspect = oid
	if suspect < 0 or conf < 0.7:
		sim.log_event("%s searches for clues but cannot say who did it." % sim.link(victim), false)
		if victim.tv("curiosity") > 0.55:
			pursuits[victim.id] = {"item": it["id"], "suspect": -1, "conf": 0.0, "action": "trap", "tries": 0, "clues": clues}
		return
	var s = sim.by_id[suspect]
	victim.suspects[it["id"]] = suspect
	var truth := "right" if not rec.is_empty() and rec["thief"] == suspect else "WRONG"
	sim.log_event("%s now suspects %s of taking the %s (confidence %.1f, %s)." % [sim.link(victim), sim.link(s), it["name"], conf, truth], false)
	if float(victim.rel_to(suspect)["grudge"]) < 0.3:
		victim.add_grudge(s, 0.25, "took my %s, I am sure" % it["name"])
	_choose_answer(victim, s, it, conf, clues)


func _foreign_prints(victim) -> Dictionary:
	var resident: Dictionary = sim._resident_feet(victim.dorm)
	var foreign: Array = []
	for p in sim.map.prints_near(victim.bed_tile):
		if not resident.has(p["sandal"] + "|" + p["size"]):
			foreign.append(p)
	if foreign.is_empty():
		for p in sim.map.prints_in_room(victim.dorm):
			if not resident.has(p["sandal"] + "|" + p["size"]):
				foreign.append(p)
	if not foreign.is_empty():
		return foreign[foreign.size() - 1]
	# The floor was dusted since: ask whoever swept it today (if they'll talk).
	for c in sim.print_clues:
		if c["dorm"] != victim.dorm or sim.total_minutes - float(c["t"]) > 1440.0:
			continue
		var sweeper = sim.by_id[c["by"]]
		if sweeper == victim or (sweeper.tv("honesty") > 0.3 and float(sweeper.rel_to(victim.id)["grudge"]) < 0.3):
			if sweeper != victim:
				sim.log_event("%s asks around. %s remembers sweeping away %s %s prints by the beds." % [sim.link(victim), sim.link(sweeper), c["size"], c["sandal"]], true)
			return c
	return {}


## §14 "What you do about it": confront, report, search, steal back, set a trap, or let go.
func _choose_answer(victim, suspect, it: Dictionary, conf: float, clues: Array) -> void:
	var knows_stash := false
	for b in victim.beliefs.values():
		if b.get("kind", "") == "stash" and int(b["who"]) == suspect.id:
			knows_stash = true
	var opts := {
		"report": victim.tv("honesty") * 0.4 + victim.tv("piety") * 0.3 + minf(conf, 3.0) * 0.15 + sim.law.report_bias(),
		"confront": victim.tv("courage") * 0.45 + victim.tv("temper") * 0.35 + minf(conf, 3.0) * 0.05,
		"search": victim.tv("curiosity") * 0.5 + (0.35 if knows_stash else 0.0),
		"steal_back": victim.tv("greed") * 0.35 + (1.0 - victim.tv("honesty")) * 0.35 + (0.3 if knows_stash else 0.0),
		"let_go": victim.tv("kindness") * 0.6 - conf * 0.1 + (0.1 if int(it["value"]) <= 1 else 0.0),
	}
	if suspect.role == "prior":
		opts["confront"] = 0.0
		opts["report"] *= 0.3
	var action := "let_go"
	var best := -INF
	for k in opts.keys():
		var v: float = float(opts[k]) + rng.randf() * 0.15
		if v > best:
			best = v
			action = k
	if action == "let_go":
		say(victim, "let_go", {"item": it["name"]})
		var r: Dictionary = victim.rel_to(suspect.id)
		Why.shift(victim, suspect, "grudge", maxf(0.0, float(r["grudge"]) - 0.2), "I decided to let it go")
		victim.add_memory("Let the %s go. Heaven will settle it." % it["name"], 0.5)
		sim.log_event("%s decides to let the %s go." % [sim.link(victim), it["name"]], true)
		return
	pursuits[victim.id] = {"item": it["id"], "suspect": suspect.id, "conf": conf, "action": action, "tries": 0, "clues": clues}
	sim.log_event("%s decides to %s." % [sim.link(victim), {"report": "report %s to the Hall of Discipline" % suspect.short_name(),
		"confront": "confront %s" % suspect.short_name(), "search": "search for the %s" % it["name"],
		"steal_back": "quietly steal the %s back" % it["name"]}[action]], false)


# ---------------------------------------------------------------- the victim's answer

func _known_stash(d, p: Dictionary) -> Variant:
	for b in d.beliefs.values():
		if b.get("kind", "") == "stash" and int(b["who"]) == int(p["suspect"]):
			for st in stashes:
				if st["id"] == b["stash"]:
					return st
	return null


func _plan_pursuit(d) -> Array:
	var p: Dictionary = pursuits[d.id]
	var it = _item_by_id(p["item"])
	if it == null:
		pursuits.erase(d.id)
		return []
	var s = sim.by_id.get(p["suspect"], null)
	match p["action"]:
		"report":
			return [{"walk": sim.law.complaint_spot(), "text": "Going to the Hall of Discipline's complaint box"},
				{"act": "report", "mins": 5.0, "text": "Writing a complaint against %s" % s.short_name(), "done": _do_report.bind(d)}]
		"confront":
			return [{"walk": _near_tile(s.tile, 1), "text": "Marching up to %s" % s.short_name()},
				{"call": _confront.bind(d, s)}]
		"trap":
			return [{"walk": d.bed_tile, "text": "Fetching flour from the kitchen"},
				{"act": "trap", "mins": 4.0, "text": "Sprinkling flour around their chest", "done": _set_trap.bind(d)}]
		"search", "steal_back":
			var st = _known_stash(d, p)
			var places: Array = []
			if st != null:
				places.append(st)
			if s != null and sim.theft_window(d, s):
				places.append({"id": "mattress:%d" % s.id, "name": "under %s's mattress" % s.short_name(), "tile": s.bed_tile})
				places.append({"id": "chest:%d" % s.id, "name": "%s's chest" % s.short_name(), "tile": s.bed_tile})
			if places.is_empty() and not stashes.is_empty():
				places.append(stashes[(int(p["tries"]) + d.id) % stashes.size()])
			var plan: Array = []
			for pl in places.slice(0, 2):
				plan.append({"walk": pl["tile"], "text": "Looking for the %s" % it["name"]})
				plan.append({"act": "search", "mins": 5.0, "text": "Searching %s" % pl["name"], "cover": "Poking around",
					"done": _search_spot.bind(d, pl["id"], pl["name"])})
			return plan
	return []


func _do_report(d) -> void:
	var p: Dictionary = pursuits.get(d.id, {})
	pursuits.erase(d.id)
	if p.is_empty():
		return
	var it = _item_by_id(p["item"])
	var s = sim.by_id.get(p["suspect"], null)
	if it == null or s == null:
		return
	stats["reports"] += 1
	sim.law.file_case(d, s, "theft", it, p["clues"], false)


func _confront(d, s) -> Array:
	var p: Dictionary = pursuits.get(d.id, {})
	pursuits.erase(d.id)
	if p.is_empty() or dist(d.tile, s.tile) > 6 or s.asleep:
		return []
	var it = _item_by_id(p["item"])
	if it == null:
		return []
	stats["confronts"] += 1
	say(d, "confront", {"who": s.given_name, "item": it["name"]})
	var rec := record_for(it)
	var guilty: bool = not rec.is_empty() and int(rec["thief"]) == s.id
	var audience: Array = sim.cast.filter(func(o): return o != d and o != s and active(o) and not o.asleep and dist(o.tile, d.tile) <= 6 and sim.map.in_view(o.tile, d.tile))
	sim.log_event("%s confronts %s about the missing %s!" % [sim.link(d), sim.link(s), it["name"]], true)
	if guilty:
		var cave: float = (1.0 - s.tv("courage")) * 0.4 + s.tv("honesty") * 0.4 + minf(float(p["conf"]), 3.0) * 0.1
		if rng.randf() < cave:
			say(s, "confess")
			if s.carrying == it and keepsake_at(it, sim.item_world.pouch_of(s.id)):
				s.scheme = {}
				ground_returns[s.id] = it.id
				sim.log_event("%s agrees to take the %s back to its chest." % [sim.link(s), it.name], true)
			s.face -= 0.2
			var r: Dictionary = d.rel_to(s.id)
			Why.shift(d, s, "grudge", maxf(0.0, float(r["grudge"]) - 0.3), "I had it out with them")
			if d.tv("kindness") < 0.5 and rng.randf() < 0.5:
				sim.law.file_case(d, s, "theft", it, p["clues"] + [{"kind": "confession", "text": "confessed to me", "weight": 3.0}], false)
			return []
		say(s, "deny")
	else:
		say(s, "innocent")
		s.add_grudge(d, 0.3, "accused me of stealing in front of people")
		if not audience.is_empty():
			d.face -= 0.1
	# Words turn to fists?
	var heat: float = (d.tv("temper") + s.tv("temper")) * 0.5
	if rng.randf() < heat * 0.6:
		brawl(d, s, audience)
	elif guilty and float(p["conf"]) >= 1.2:
		pursuits[d.id] = {"item": it["id"], "suspect": s.id, "conf": p["conf"], "action": "report", "tries": 0, "clues": p["clues"]}
	return []


## A scuffle in the courtyard: a few quick exchanges, then the Hall hears about it.
func brawl(a, b, audience: Array) -> void:
	sim.log_event("[b]%s and %s come to blows![/b]" % [sim.link(a), sim.link(b)], true)
	for i in 3:
		sim.combat.exchange(a, b, "spar")
		sim.combat.exchange(b, a, "spar")
	a.add_grudge(b, 0.1, "hit me")
	b.add_grudge(a, 0.1, "hit me")
	sim.law.brawl(a, b, audience)


## Verify both the ledger holder and its container membership.
func keepsake_at(it: Dictionary, container: String) -> bool:
	return sim.item_world.contains(it.get("item_id",""),container)


## Call only after a physical search/inspection at the source.
func collect_keepsake(d, it: Dictionary, container: String) -> bool:
	if not active(d) or d.asleep or d.fight != null or d.carrying != null or not keepsake_at(it, container):
		return false
	var source_tile := Vector2i(-1, -1)
	if container.begins_with("chest:") or container.begins_with("stash:mattress:"):
		var who = sim.by_id.get(int(container.get_slice(":", container.get_slice_count(":") - 1)))
		if who != null:
			source_tile = who.bed_tile
	elif container.begins_with("stash:"):
		for st in stashes:
			if "stash:" + st.id == container:
				source_tile = st.tile
				break
	if source_tile != d.tile:
		return false
	if not sim.item_world.move(it.item_id, sim.item_world.pouch_of(d.id), d.id, "recover"):
		return false
	d.carrying = it
	it.location = "carried by " + d.short_name()
	it.stash = ""
	it.erase("set_down_by")
	return true


## Deposit a carried object into its owner's anchored chest, never a remote
## chest. Capacity and actual source custody are checked before any mutation.
func deposit_return(d, owner, it: Dictionary, line: String) -> bool:
	if not active(d) or d.asleep or d.fight != null or dist(d.tile, owner.bed_tile) > 1 or not sim.map.in_view(d.tile, owner.bed_tile):
		return false
	if d.carrying != it or it.owner != owner.id or not keepsake_at(it, sim.item_world.pouch_of(d.id)):
		return false
	if sim.wardrobe.used(owner) >= sim.wardrobe.CAPACITY:
		return false
	if not sim.item_world.move(it.item_id, sim.item_world.chest_of(owner.id), d.id, "return"):
		return false
	d.carrying = null
	it.location = "chest"
	it.stash = ""
	it.missed = false
	it.erase("set_down_by")
	_finish_return(it, owner, line)
	if sim.kin != null:
		sim.kin.ghosts.on_return(it, d)
	return true


func _finish_return(it: Dictionary,owner,line: String) -> void:
	owner.suspects.erase(it["id"])
	owner.mood = minf(1.0, owner.mood + 0.4)
	stats["returned"] += 1
	sim.log_event(line, true)
	var rec := record_for(it)
	if not rec.is_empty():
		rec["resolved"] = true
	sim.notices = sim.notices.filter(func(n): return not (n["kind"] == "lost" and n["text"].contains(it["mark"]) and n["text"].contains(it["name"])))
	sim.notices_version += 1


func record_method(it: Dictionary) -> String:
	for i in range(thefts.size() - 1, -1, -1):
		if thefts[i]["item"] == it:
			return thefts[i]["method"]
	return ""


func _set_trap(d) -> void:
	pursuits.erase(d.id)
	traps[d.id] = true
	stats["traps"] += 1
	say(d, "trap")
	sim.log_event("%s sprinkles flour around their chest and says nothing to anyone." % sim.link(d), false)


func _search_spot(d, spot_id: String, spot_name: String) -> void:
	var p: Dictionary = pursuits.get(d.id, {})
	var tile := Vector2i(-1,-1)
	var container_id := "stash:" + spot_id
	if spot_id.begins_with("mattress:") or spot_id.begins_with("chest:"):
		var suspect=sim.by_id.get(int(spot_id.get_slice(":",1)))
		if suspect!=null:
			tile=suspect.bed_tile
			if spot_id.begins_with("chest:"):
				container_id=sim.item_world.chest_of(suspect.id)
	else:
		for st in stashes:
			if st.id==spot_id:
				tile=st.tile
				break
	# Search furniture at the real spot, not the absent suspect's pocket.
	if d.tile!=tile or not active(d) or d.asleep or d.fight!=null:
		return
	var found: Array=[]
	for it in sim.items:
		if str(it.get("stash",""))!=spot_id:
			continue
		var physical=sim.item_world.get_item(it.get("item_id",""))
		if physical!=null and not physical.destroyed and physical.holder==container_id:
			found.append(it)
	if found.is_empty():
		sim.log_event("%s searches %s and finds nothing." % [sim.link(d), spot_name], false)
		if not p.is_empty() and int(p["tries"]) >= 2:
			pursuits.erase(d.id)
			if float(p["conf"]) >= 1.0 and d.tv("honesty") > 0.4:
				pursuits[d.id] = {"item": p["item"], "suspect": p["suspect"], "conf": p["conf"], "action": "report", "tries": 0, "clues": p["clues"]}
		elif not p.is_empty():
			p["tries"] = int(p["tries"]) + 1
		return
	for it in found:
		var owner = sim.by_id[it["owner"]]
		if owner == d:
			if not collect_keepsake(d, it, container_id):
				continue
			ground_returns[d.id] = it.id
			stats["found"] += 1
			say(d, "found_own", {"item": it["name"]})
			var stealth: bool = not p.is_empty() and p["action"] == "steal_back"
			var rec := record_for(it)
			if stealth:
				stats["stolen_back"] += 1
				sim.log_event("%s quietly takes their %s back from %s." % [sim.link(d), it["name"], spot_name], false)
				sim.log_event("%s pockets their missing %s." % [sim.link(d), it.name], false)
				if not rec.is_empty():
					sim.by_id[rec["thief"]].set_meta("lost_loot", it["id"])
			else:
				sim.log_event("%s recovers their missing %s in %s!" % [sim.link(d), it.name, spot_name], true)
				# Found in someone's things: that is evidence.
				if spot_id.begins_with("chest:") or spot_id.begins_with("mattress:"):
					var sid := int(spot_id.split(":")[1])
					pursuits[d.id] = {"item": it["id"], "suspect": sid, "conf": 3.0, "action": "report", "tries": 0,
						"clues": [{"kind": "found", "text": "the %s was found in %s" % [it["name"], spot_name], "weight": 3.0, "who": sid}]}
					return
		else:
			say(d, "found_other", {"item": it["name"], "mark": it["mark"]})
			_found_other(d, it, spot_name)
	pursuits.erase(d.id)


## Ordinary foot traffic gives each disciple a chance to react to exposed valuables.
func notice_ground_valuable(d, tile: Vector2i) -> void:
	if sim.gear == null or not active(d) or d.asleep or d.fight != null or d.carrying != null:
		return
	if sim.mode != null and d == sim.mode.player and not sim.mode.watch:
		return
	for entry in sim.gear.ground_at(tile):
		if not entry.has("valuable"):
			continue
		var item: Dictionary = entry["valuable"]
		if item.get("set_down_by", -1) == d.id:
			continue
		var owner = sim.by_id[item["owner"]]
		if d == owner and item.get("trophy",false):
			_collect_trophy(d,tile,int(entry.uid))
			return
		if d == owner:
			if d.tile == tile and sim.gear.pick_up(d, tile, int(entry.uid)).ok:
				ground_returns[d.id] = item.id
			return
		var reaction := _ground_reaction(d, owner, item, tile)
		if reaction == "leave":
			if _once_per(d, "ground:%d" % entry["uid"]):
				d.say("Better leave that where it is.")
			continue
		if not sim.gear.pick_up(d, tile, int(entry["uid"]))["ok"]:
			return
		stats["found"] += 1
		if reaction == "return":
			ground_returns[d.id] = item["id"]
			d.say("I know whose this is.")
			d.add_memory("Found %s's %s on the ground. I should bring it back." % [owner.short_name(), item["name"]], 0.5)
			sim.log_event("%s finds %s's %s and sets out to return it." % [sim.link(d), sim.link(owner), item["name"]], false)
		else:
			var previous := record_for(item)
			if not previous.is_empty():
				previous["resolved"] = true
			_new_record(d, owner, item, "found")
			d.scheme = {"type": "steal", "target": owner.id, "stage": "carrying"}
			d.add_memory("I picked up a %s nobody was guarding." % item["name"], 0.5)
			sim.log_event("%s slips the %s into their pouch and means to keep it." % [sim.link(d), item["name"]], false)
		d.think_timer = 0.0
		return


func _own_trophy(d) -> Dictionary:
	for tile in sim.gear.ground:
		for entry in sim.gear.ground[tile]:
			var item: Dictionary = entry.get("valuable",{})
			if item.get("trophy",false) and item.get("owner",-1)==d.id and item.get("set_down_by",-1)!=d.id:
				if tile==d.tile or not sim.map.find_path(d.tile,tile).is_empty():
					return {"tile":tile,"uid":entry.uid}
	return {}


func _collect_trophy(d,tile: Vector2i,uid: int) -> void:
	if d.tile!=tile or not active(d) or d.asleep or d.is_down() or d.carrying!=null or d.fight!=null:
		return
	for entry in sim.gear.ground_at(tile):
		if entry.uid == uid and entry.get("valuable",{}).get("owner",-1)==d.id and entry.valuable.get("trophy",false):
			var it: Dictionary=entry.valuable
			var was_missing: bool=it.get("missed",false)
			if sim.gear.pick_up(d,tile,uid).ok and was_missing:
				it.missed=false
				_finish_return(it,d,"%s recovers their missing %s." % [sim.link(d),it.name])
			return


func _store_trophy(d,item_id: int) -> void:
	if d.tile!=d.bed_tile or not active(d) or d.asleep or d.fight!=null or sim.wardrobe.used(d)>=sim.wardrobe.CAPACITY:
		return
	var item = d.carrying
	if item==null or item.id!=item_id or not item.get("trophy",false) or item.owner!=d.id:
		return
	if not sim.item_world.move(item.item_id,sim.item_world.chest_of(d.id),d.id,"store"):
		return
	item.location="chest"
	item.stash=""
	item.missed=false
	item.stored_once=true
	d.carrying=null
	sim.log_event("%s stores the %s in their chest." % [sim.link(d),item.name],true)


func _ground_reaction(finder, owner, item: Dictionary, tile: Vector2i) -> String:
	var affection: float = finder.rel_to(owner.id)["affection"]
	var knows: bool = item["mark"] == "their name brushed underneath" or affection > 0.15
	if not knows and finder.notices_read >= sim.notices_version:
		knows = sim.notices.any(func(n):
			return n["kind"] == "lost" and n["text"].contains(item["mark"]) and n["text"].contains(item["name"]))
	var greed: float = finder.tv("greed")
	var honesty: float = finder.tv("honesty")
	var care: float = finder.tv("kindness")
	if knows and honesty * 0.7 + care * 0.3 + affection * 0.2 > greed + 0.1:
		return "return"
	var observed: bool = sim.cast.any(func(other):
		return other != finder and active(other) and not other.asleep and dist(other.tile, tile) <= 3 and sim.map.in_view(other.tile, tile))
	if finder.scheme.is_empty() and not owner.gone and greed > 0.6 and greed > honesty + 0.15:
		if not observed or finder.tv("courage") > 0.7:
			return "keep"
	return "leave"


func _plan_ground_return(finder) -> Array:
	var item = finder.carrying
	if item == null or item["id"] != ground_returns.get(finder.id, -1):
		return []
	var owner = sim.by_id[item["owner"]]
	var to_chest: bool = not item.get("trophy", false) or owner.gone or owner.dead
	var target: Vector2i = owner.bed_tile if to_chest else owner.tile
	var stop_range := 0 if to_chest else 1
	if dist(finder.tile, target) <= stop_range:
		if item.get("trophy",false) and not owner.gone and not owner.dead and (owner.asleep or owner.is_down() or owner.fight!=null or owner.carrying!=null):
			return []
		return [{"act": "return_valuable", "mins": 2.0, "text": "Returning the " + item["name"],
			"done": _deliver_ground_valuable.bind(finder, owner, int(item["id"]))}]
	var best: Array = []
	var stops: Array = [Vector2i.ZERO] if to_chest else [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for offset in stops:
		var path: Array = sim.map.find_path(finder.tile, target + offset)
		if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
			best = path
	if best.is_empty():
		return []
	return [{"walk": best.back(), "text": "Taking the %s back to %s" % [item["name"], owner.short_name()]}]


func _deliver_ground_valuable(finder, owner, item_id: int) -> void:
	var item = finder.carrying
	if item == null:
		return
	var to_chest: bool = not item.get("trophy", false) or owner.gone or owner.dead
	var target: Vector2i = owner.bed_tile if to_chest else owner.tile
	if item == null or int(item["id"]) != item_id or dist(finder.tile, target) > (0 if to_chest else 1):
		return
	if item.get("trophy",false):
		if finder.asleep or not active(finder) or finder.fight!=null:
			return
		# For a living owner this is a handoff, not a remote chest deposit.
		# A full pouch leaves the finder holding the reward until there is space.
		if owner.gone or owner.dead:
			if finder.tile!=owner.bed_tile or sim.wardrobe.used(owner)>=sim.wardrobe.CAPACITY:
				return
			if not sim.item_world.move(item.item_id,sim.item_world.chest_of(owner.id),finder.id,"return"):
				return
			item.location="chest"
			item.stored_once=true
		else:
			if owner.asleep or owner.is_down() or owner.fight!=null or owner.carrying!=null or not sim.map.in_view(finder.tile,owner.tile):
				return
			if not sim.item_world.move(item.item_id,sim.item_world.pouch_of(owner.id),finder.id,"return"):
				return
			owner.carrying=item
			item.location="carried by "+owner.short_name()
		finder.carrying=null
		item.stash=""
		item.missed=false
		item.erase("set_down_by")
		_finish_return(item,owner,"%s brings %s's %s back." % [sim.link(finder),sim.link(owner),item.name])
	else:
		if not deposit_return(finder, owner, item, "%s deposits %s's %s in their chest." % [sim.link(finder), sim.link(owner), item.name]):
			return
	ground_returns.erase(finder.id)
	owner.add_affection(finder, 0.15, "brought back something of mine")
	owner.add_memory("%s brought back my %s." % [finder.short_name(), item["name"]], 0.65)


## Stumbling on a stash (napping in the woodshed, fetching rice, drawing water).
func _maybe_stumble_on_stash(d) -> void:
	if d.asleep or d.activity in ["steal", "hide", "search", "fight"]:
		return
	for it in sim.items:
		var sid: String = str(it.get("stash", ""))
		if sid == "" or sid.begins_with("chest:"):
			continue
		var st: Dictionary = {}
		for s in stashes:
			if s["id"] == sid:
				st = s
		if st.is_empty() or d.tile != st["tile"] or d.carrying != null or not keepsake_at(it, "stash:" + sid):
			continue
		var rec := record_for(it)
		if not rec.is_empty() and int(rec["thief"]) == d.id:
			continue
		if rng.randf() < 0.04 + 0.08 * d.tv("curiosity"):
			if int(it["owner"]) == d.id:
				if collect_keepsake(d, it, "stash:" + sid):
					ground_returns[d.id] = it.id
					sim.log_event("%s recovers their missing %s in %s." % [sim.link(d), it.name, st.name], true)
			else:
				_found_other(d, it, st["name"])


func _found_other(d, it: Dictionary, where: String) -> void:
	var owner = sim.by_id[it["owner"]]
	stats["found"] += 1
	var knows: bool = it["mark"] == "their name brushed underneath" or float(d.rel_to(owner.id)["affection"]) > 0.15 or d.notices_read >= 0 or sim.conversations.ventures.seeks_for(d, owner)
	var rec := record_for(it)
	if rec.is_empty():
		return
	var sid: String = it.stash
	var container: String = sid if sid.begins_with("chest:") else "stash:" + sid
	if not collect_keepsake(d, it, container):
		return
	if knows and (d.tv("honesty") > 0.45 or d.tv("greed") < 0.4):
		ground_returns[d.id] = it.id
		sim.log_event("%s recovers %s's %s in %s and intends to return it." % [sim.link(d), sim.link(owner), it.name, where], true)
		return
	rec.resolved = true
	_new_record(d, owner, it, "found")
	d.scheme = {"type": "steal", "target": owner.id, "owner": owner.id, "stage": "carrying"}
	sim.log_event("%s picks up a %s in %s and intends to keep it." % [sim.link(d), it.name, where], true)


# ---------------------------------------------------------------- inspect text

func describe(d) -> String:
	var s := ""
	if not d.scheme.is_empty():
		var sc: Dictionary = d.scheme
		var target = sim.by_id.get(sc["target"])
		var what: String = {"steal": "steal from", "frame": "frame", "rumour": "spread lies about", "sabotage": "sabotage the chores of"}.get(sc["type"], sc["type"])
		s += "[color=#ff8080][b]Scheme:[/b] %s %s (%s%s)[/color]\n" % [what, target.short_name() if target != null else "?", sc["stage"],
			", " + str(sc.get("method", "")) if str(sc.get("method", "")) != "" else ""]
	if pursuits.has(d.id):
		var p: Dictionary = pursuits[d.id]
		var su = sim.by_id.get(p["suspect"], null)
		s += "[color=#ffb060][b]Pursuing:[/b] %s%s[/color]\n" % [p["action"], " against " + su.short_name() if su != null else ""]
	s += "[b]Smells of:[/b] %s\n" % ", ".join(PackedStringArray(scents_of(d)))
	return s


func describe_tile(t: Vector2i) -> String:
	var s := ""
	for st in stashes:
		if st["tile"] == t:
			s += "[b]Hiding place:[/b] %s\n" % st["name"]
			for it in sim.items:
				if it.get("stash", "") == st["id"]:
					s += "  %s's %s (marked with %s)\n" % [sim.by_id[it["owner"]].short_name(), it["name"], it["mark"]]
	return s
