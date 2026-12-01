extends RefCounted
## What the player's character knows (systems-map.md §24c, §24d; npc-minds.md §10).
##
## Only used in play mode. Watch mode shows everything public, and All-seeing shows the rest.
##   - Feed: public events you witnessed (same room, or close by in the courtyard) show at once.
##     Events elsewhere reach you later as hearsay, marked "(heard)". Secret events never do.
##   - People: the longer you spend near someone, the more of their traits and habits you notice.
##     Their spikiest traits show first, because those are the ones you can't miss.
##   - Places: rooms you have never set foot in stay shrouded on the map.

const CastGenerator = preload("res://scripts/cast_generator.gd")

const SIGHT_COURTYARD := 11      # tiles you can see across the open courtyard
const MEET_DIST := 4             # close enough to learn a name
const MINUTES_PER_TRAIT := 45.0
const HEARSAY_MIN := 45.0        # game minutes before news from elsewhere reaches you
const HEARSAY_MAX := 180.0

const TRAIT_WORDS := {
	"courage": ["timid", "brave"], "diligence": ["lazy", "hard-working"], "pride": ["humble", "proud"],
	"greed": ["generous", "greedy"], "piety": ["irreverent", "devout"], "sociability": ["a loner", "chatty"],
	"honesty": ["sly", "honest"], "temper": ["even-tempered", "hot-tempered"], "curiosity": ["incurious", "nosy"],
	"kindness": ["unkind", "kind"],
}

var sim
var people := {}          # id -> {seen: minutes, chats, met, last_room, last_time}
var visited := {"courtyard": true}
var hearsay: Array = []   # {entry, due}


func player():
	return sim.mode.player


func record(id: int) -> Dictionary:
	if not people.has(id):
		people[id] = {"seen": 0.0, "chats": 0, "met": false, "last_room": "", "last_time": -1.0}
	return people[id]


## Can the player see this tile right now?
func can_see(t: Vector2i) -> bool:
	var p = player()
	if p == null:
		return true
	var here: String = sim.map.room_at(p.tile)
	var there: String = sim.map.room_at(t)
	if here != there:
		# Standing in a doorway you can see a little way in either direction.
		return absi(t.x - p.tile.x) + absi(t.y - p.tile.y) <= 2
	if here == "courtyard":
		return absi(t.x - p.tile.x) + absi(t.y - p.tile.y) <= SIGHT_COURTYARD
	return true


func can_see_person(d) -> bool:
	return d == player() or can_see(d.tile)


func knows_name(d) -> bool:
	return d == player() or bool(record(d.id)["met"]) or d.role == "prior"


# ---------------------------------------------------------------- ticking

func update(game_minutes: float) -> void:
	var p = player()
	if p == null or game_minutes <= 0.0:
		return
	visited[sim.map.room_at(p.tile)] = true
	for d in sim.cast:
		if d == p:
			continue
		if not can_see(d.tile):
			continue
		var r := record(d.id)
		r["seen"] = float(r["seen"]) + game_minutes
		r["last_room"] = sim.map.room_at(d.tile)
		r["last_time"] = sim.total_minutes
		if absi(d.tile.x - p.tile.x) + absi(d.tile.y - p.tile.y) <= MEET_DIST:
			r["met"] = true
	var now: float = sim.total_minutes
	var still: Array = []
	for h in hearsay:
		if now >= float(h["due"]):
			var e: Dictionary = h["entry"]
			e["known"] = true
			e["heard"] = true
			if sim.ui != null:
				sim.ui.append_feed(e)
		else:
			still.append(h)
	hearsay = still


func on_chat(d) -> void:
	var r := record(d.id)
	r["chats"] = int(r["chats"]) + 1
	r["met"] = true
	r["seen"] = float(r["seen"]) + 20.0


# ---------------------------------------------------------------- feed

## Decide whether the player knows about a new feed entry. Unwitnessed public news is queued
## as hearsay; secrets stay secret.
func judge(entry: Dictionary) -> void:
	var p = player()
	if p == null:
		entry["known"] = true
		return
	if not entry["public"]:
		entry["known"] = false
		return
	if entry.get("where", Vector2i(-1, -1)) == Vector2i(-1, -1):
		entry["known"] = true    # temple-wide: bells, drums, gongs, the day changing
		return
	if p.id in entry.get("ids", []):
		entry["known"] = true
		return
	if can_see(entry["where"]):
		entry["known"] = true
		return
	entry["known"] = false
	var delay: float = randf_range(HEARSAY_MIN, HEARSAY_MAX)
	hearsay.append({"entry": entry, "due": sim.total_minutes + delay})


# ---------------------------------------------------------------- what you know about a person

func revealed_traits(d) -> Array:
	var r := record(d.id)
	var n := int(float(r["seen"]) / MINUTES_PER_TRAIT) + int(r["chats"]) * 2
	var order: Array = []
	for t in CastGenerator.TRAITS:
		order.append([absf(d.tv(t) - 0.5), t])
	order.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array = []
	for i in mini(n, order.size()):
		out.append(order[i][1])
	return out


static func trait_word(t: String, v: float) -> String:
	var words: Array = TRAIT_WORDS.get(t, ["low " + t, "high " + t])
	if v >= 0.8:
		return "very " + words[1] if not words[1].begins_with("a ") else words[1]
	if v >= 0.6:
		return words[1]
	if v <= 0.2:
		return "very " + words[0] if not words[0].begins_with("a ") else words[0]
	if v <= 0.4:
		return words[0]
	return "ordinary (%s)" % t


func seen_quirks(d) -> Array:
	var seen: float = record(d.id)["seen"]
	var out: Array = []
	if seen >= 30.0 and d.quirks.size() > 0:
		out.append(d.quirks[0])
	if seen >= 120.0 and d.quirks.size() > 1:
		out.append(d.quirks[1])
	return out


static func feeling_word(r: Dictionary) -> String:
	var a: float = r["affection"]
	var g: float = r["grudge"]
	if g > 0.5:
		return "hostile"
	if g > 0.25:
		return "cold"
	if a >= 0.3:
		return "friendly"
	if a > 0.08:
		return "warm"
	return "polite, nothing more"
