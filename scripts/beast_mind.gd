extends RefCounted
## A Great Beast's mind (great-beasts.md §2e): it comes into the temple FOR something.
##
## On arrival the beast picks one goal from what it wants (its temperament), what it remembers
## from earlier visits (who hurt it, who carries its horn, where it found food last time) and
## what it is like (curious beasts poke about). It walks straight to that goal, does it, and
## leaves once it has what it came for. Hit it and a territorial or vengeful beast turns on you
## for a while; a hungry or cunning one swats you aside and keeps going.
##
## Memory lives in the encounter's lore for this beast (lore[seed]["mind"]), so a beast that
## escapes comes back knowing who hurt it, what it was given and what frightened it.

const D = preload("res://scripts/beast_data.gd")

## Goals that go to a place. rooms: tried in order (generated temples); spot: the map's fixed
## spot to fall back on. need: minutes of doing it before it is satisfied.
const PLACE_GOALS := {
	"feed": {"rooms": ["granary", "kitchen", "refectory"], "spot": "COOK_SPOT", "need": 8.0,
		"intent": "it has come for the temple's food", "short": "eat the stores"},
	"hoard": {"rooms": ["treasury", "buddha_hall"], "spot": "INCENSE_SPOT", "need": 5.0,
		"intent": "it wants the shiny things on the altar", "short": "take the offerings"},
	"incense": {"rooms": ["buddha_hall"], "spot": "INCENSE_SPOT", "need": 10.0,
		"intent": "it is following the smell of incense", "short": "breathe the incense"},
	"claim": {"rooms": ["bell_tower", "drum_tower", "buddha_hall"], "spot": "PRIOR_SPOT", "need": 12.0,
		"intent": "it means to claim the temple as its territory", "short": "claim the temple"},
	"drink_qi": {"rooms": ["meditation_cells", "buddha_hall"], "spot": "PRIOR_SPOT", "need": 8.0,
		"intent": "it is hungry for the meditators' qi", "short": "drink qi"},
	"search_young": {"rooms": ["woodshed"], "spot": "HIDE_SPOT", "need": 8.0,
		"intent": "it is searching for its lost young", "short": "find its young"},
}
const PERSON_GOALS := {
	"revenge": {"intent": "it is looking for %s, who hurt it", "short": "get even with %s"},
	"reclaim": {"intent": "it smells its own %s on %s", "short": "take back its %s"},
	"prey": {"intent": "it is hunting", "short": "catch %s"},
	"challenge": {"intent": "it wants to fight the strongest one here, %s", "short": "fight %s"},
}
## Which goal each want leads to.
const WANT_GOAL := {"food": "feed", "gold": "hoard", "incense": "incense", "territory": "claim", "qi": "drink_qi",
	"young": "search_young", "revenge": "revenge"}
## How likely a hit makes it turn on whoever hit it, by temperament.
const PROVOKE := {"territorial": 0.9, "vengeful": 1.0, "hungry": 0.3, "cunning": 0.2, "curious": 0.25, "sorrowful": 0.4}

var b                       # the beast node
var mem: Dictionary         # lore[seed]["mind"]: persists between visits
var goal := ""
var target_id := -1         # for person goals
var trophy_kind := ""       # for "reclaim"
var trophy_id := -1        # actual object, not just the assigned owner
var goal_tile := Vector2i(-1, -1)
var goal_room := ""
var progress := 0.0
var explore_rooms: Array = []
var angry_at := -1          # someone who provoked it, chased for a few minutes
var angry_left := 0.0
var _started := false
var leaving_calmly := false  # it got what it came for (or gave up) and is walking out
var _calm_until := 0.0     # no new flare of temper before this (minutes_here)
var _last_wounds := {}      # id -> wound total at the last minute, to spot who just hit it


func _init(beast, memory: Dictionary) -> void:
	b = beast
	mem = memory
	for k in ["grudges", "fears", "got", "fond"]:
		if not mem.has(k):
			mem[k] = {}
	if not mem.has("hunger"):
		mem["hunger"] = 0.6


static func blank() -> Dictionary:
	return {"grudges": {}, "fears": {}, "got": {}, "fond": {}, "hunger": 0.6}


# ================================================================ choosing what it came for

func choose_goal() -> void:
	var sim = b.sim
	var options := {}   # goal -> weight
	var base_goal: String = WANT_GOAL.get(b.want, "feed")
	options[base_goal] = 3.0
	# Habit: it goes back to where it got what it wanted last time (§2e: "returns to the same place").
	for g in mem["got"].keys():
		if PLACE_GOALS.has(g):
			options[g] = float(options.get(g, 0.0)) + 1.5 * float(mem["got"][g])
	# A hungry beast that remembers food goes for food.
	if float(mem["hunger"]) > 0.7:
		options["feed"] = float(options.get("feed", 0.0)) + 2.0
	if b.temperament == "curious":
		options["explore"] = 2.5
	# Grudges against people still in the temple.
	var worst := -1
	var worst_g := 0.0
	for id in mem["grudges"].keys():
		var d = sim.by_id.get(int(id))
		if d == null or d.dead or d.gone or not sim.cast.has(d):
			continue
		if float(mem["grudges"][id]) > worst_g:
			worst_g = float(mem["grudges"][id])
			worst = int(id)
	if worst >= 0 and worst_g > 0.04:
		options["revenge"] = (1.0 + worst_g * 12.0) * (3.0 if b.temperament == "vengeful" else 1.0)
	# Someone carries a piece of it.
	var holder := _trophy_holder()
	if not holder.is_empty():
		options["reclaim"] = 4.0 + (2.0 if b.intelligence != "dumb" else 0.0)
	# The kitchen is empty: a hungry beast hunts people instead.
	if options.has("feed") and _food_left() < 2.0:
		options["prey"] = float(options["feed"])
		options.erase("feed")
	var total := 0.0
	for k in options.keys():
		total += float(options[k])
	var roll: float = b.rng.randf() * total
	var pick := base_goal
	var keys := options.keys()
	keys.sort()   # a fixed order so the same seed picks the same goal
	for k in keys:
		roll -= float(options[k])
		if roll <= 0.0:
			pick = k
			break
	set_goal(pick, worst, holder)


func set_goal(g: String, grudge_id := -1, holder := {}) -> void:
	goal = g
	progress = 0.0
	target_id = -1
	goal_room = ""
	goal_tile = Vector2i(-1, -1)
	var map = b.map
	if PLACE_GOALS.has(g):
		var info: Dictionary = PLACE_GOALS[g]
		var fallback: Vector2i = map.get(info["spot"])
		goal_tile = map.spot_in(info["rooms"], fallback)
		goal_room = map.room_at(goal_tile)
	elif g == "explore":
		explore_rooms = []
		var ids: Array = map.rooms.keys()
		ids.sort()
		for i in 3:
			if ids.is_empty():
				break
			explore_rooms.append(ids.pop_at(b.rng.randi_range(0, ids.size() - 1)))
		_next_explore()
	elif g == "revenge" and grudge_id < 0:
		# Vengeful, but nobody here has hurt it yet: it picks a fight with the best fighter.
		set_goal("challenge")
		return
	elif g == "revenge":
		target_id = grudge_id
	elif g == "challenge":
		var best = null
		for d in b.sim.cast:
			if d.is_down() or d.asleep:
				continue
			if best == null or float(d.fighting) > float(best.fighting):
				best = d
		target_id = best.id if best != null else -1
	elif g == "reclaim":
		trophy_id = int(holder.get("id",-1))
		trophy_kind = str(holder.get("kind", "horn"))
		var site := _trophy_site(holder)
		target_id = int(site.get("carrier",-1))
		goal_tile = site.get("tile",Vector2i(-1,-1))
	elif g == "prey":
		var p = b._choose_prey()
		target_id = p.id if p != null else -1
	b.path.clear()
	b._repath = 0.0


func _next_explore() -> bool:
	if explore_rooms.is_empty():
		return false
	var r: String = explore_rooms.pop_front()
	goal_room = r
	goal_tile = b.map.spot_in([r], b.map.random_courtyard_tile(b.rng))
	progress = 0.0
	return true


func _trophy_holder() -> Dictionary:
	for it in b.sim.items:
		if it.get("trophy", false) and int(it.get("beast_seed", -1)) == int(b.seed_value) and not _trophy_site(it).is_empty():
			return it
	return {}


## Title is not possession. Locate the exact piece on a tile, carried by a
## person, or inside the actual bed chest. Hidden stashes are not sensed yet.
func _trophy_site(it: Dictionary) -> Dictionary:
	if it.is_empty():
		return {}
	var sim = b.sim
	var physical = sim.item_world.get_item(it.get("item_id",""))
	if physical==null or physical.destroyed:
		return {}
	for d in sim.cast:
		if not d.gone and d.carrying==it and physical.holder==sim.item_world.pouch_of(d.id):
			return {"tile":d.tile,"carrier":d.id}
	if it.location=="on the ground":
		for tile in sim.gear.ground:
			if physical.holder=="ground:"+str(tile) and sim.gear.ground[tile].any(func(e):return e.get("valuable",{})==it):
				return {"tile":tile,"carrier":-1}
	elif physical.holder.begins_with("chest:"):
		var owner=sim.by_id.get(int(physical.holder.get_slice(":",1)))
		if owner!=null and sim.mode.chest_contents(owner).has(it):
			return {"tile":owner.bed_tile,"carrier":-1}
	return {}


func _food_left() -> float:
	var k = b.sim.get("kitchen")
	if k == null:
		return 0.0
	var q := 0.0
	for bag in k.stores:
		q += float(bag["qty"])
	return q


## True while it is walking to a place (not chasing a person, not doing its goal yet).
func wants_place() -> bool:
	if goal=="reclaim" and target_id<0:
		return angry_at<0 and goal_tile.x>=0 and abs(b.tile.x-goal_tile.x)+abs(b.tile.y-goal_tile.y)>1
	return angry_at < 0 and goal not in ["revenge", "reclaim", "prey", "challenge"] and not _at_goal()


func target():
	if target_id < 0:
		return null
	var d = b.sim.by_id.get(target_id)
	if d == null or d.dead or d.gone or not b.sim.cast.has(d):
		return null
	return d


# ================================================================ words for the player

func intent_text() -> String:
	var t = target()
	var who: String = t.short_name() if t != null else "someone"
	match goal:
		"revenge":
			return PERSON_GOALS["revenge"]["intent"] % who
		"reclaim":
			return PERSON_GOALS["reclaim"]["intent"] % [trophy_kind, who] if t!=null else "it is looking for its %s where it was left" % trophy_kind
		"prey":
			return "the kitchen is empty, so it is hunting people"
		"challenge":
			return PERSON_GOALS["challenge"]["intent"] % who
		"explore":
			return "it is curious, and wants to look around"
	return str(PLACE_GOALS.get(goal, {}).get("intent", "it wants something"))


## A few words for the plate under its name.
func short_text() -> String:
	var t = target()
	var who: String = t.short_name() if t != null else "someone"
	if angry_at >= 0 and b.sim.by_id.has(angry_at):
		return "turning on " + b.sim.by_id[angry_at].short_name()
	if b.state == "fleeing":
		return "leaving"
	match goal:
		"revenge":
			return PERSON_GOALS["revenge"]["short"] % who
		"reclaim":
			return PERSON_GOALS["reclaim"]["short"] % trophy_kind
		"prey":
			return PERSON_GOALS["prey"]["short"] % who
		"challenge":
			return PERSON_GOALS["challenge"]["short"] % who
		"explore":
			return "nosing around the " + b.map.room_name(goal_room)
	var s: String = PLACE_GOALS.get(goal, {}).get("short", "")
	if goal_room != "" and goal_room != "courtyard" and _at_goal():
		return s
	return "%s (%s)" % [s, b.map.room_name(goal_room)] if goal_room != "" else s


## Lines for the examine panel.
func describe() -> String:
	var lines: Array = []
	lines.append("Temperament: %s, %s" % [b.temperament, {"dumb": "an animal", "clever": "clever", "speaking": "it can speak"}.get(b.intelligence, b.intelligence)])
	if goal != "":
		lines.append("Came for: " + intent_text())
		lines.append("Right now: " + short_text())
	var grudges: Array = []
	for id in mem["grudges"].keys():
		var d = b.sim.by_id.get(int(id))
		if d != null and float(mem["grudges"][id]) > 0.04:
			grudges.append(d.short_name())
	if not grudges.is_empty():
		lines.append("Holds a grudge against: " + ", ".join(PackedStringArray(grudges)))
	var fears: Array = []
	for w in mem["fears"].keys():
		fears.append(str(D.WEAKNESSES[w]["name"]))
	if not fears.is_empty():
		lines.append("Has learned to fear: " + ", ".join(PackedStringArray(fears)))
	var fond: Array = []
	for id in mem["fond"].keys():
		var d = b.sim.by_id.get(int(id))
		if d != null:
			fond.append(d.short_name())
	if not fond.is_empty():
		lines.append("Remembers kindly: " + ", ".join(PackedStringArray(fond)))
	return "\n".join(PackedStringArray(lines))


# ================================================================ each minute in the temple

## Called by beast.tick_minute() while it is hunting. Sets the path; does the goal when there.
func think() -> void:
	var sim = b.sim
	if not _started:
		_started = true
		if goal == "":
			choose_goal()
			sim.log_event("The %s %s: %s." % [b.beast_name, _looks_like(), intent_text()], true)
	_notice_hits()
	if angry_at >= 0:
		angry_left -= 1.0
		var foe = sim.by_id.get(angry_at)
		if angry_left <= 0.0 or foe == null or foe.is_down():
			angry_at = -1
			b.path.clear()
			b._repath = 0.0
		else:
			_chase(foe)
			return
	match goal:
		"revenge", "reclaim", "prey", "challenge":
			_person_goal()
		_:
			_place_goal()


func _looks_like() -> String:
	if b.intelligence == "speaking":
		return "says what it wants plainly"
	return "goes straight past the gate; it knows what it wants"


func _notice_hits() -> void:
	var newest := -1
	var biggest := 0.0
	for id in b.wounders.keys():
		var now := float(b.wounders[id])
		var was := float(_last_wounds.get(id, 0.0))
		if now - was > biggest:
			biggest = now - was
			newest = int(id)
		_last_wounds[id] = now
	if newest < 0 or biggest <= 0.0:
		return
	mem["grudges"][newest] = float(mem["grudges"].get(newest, 0.0)) + biggest
	if angry_at == newest or goal in ["revenge", "prey", "challenge"] and target_id == newest:
		return
	if _calm_until > b.minutes_here:
		return
	var after_person: bool = goal in ["revenge", "reclaim", "prey", "challenge"]
	if b.rng.randf() < float(PROVOKE.get(b.temperament, 0.4)) * (0.15 if after_person else 0.5):
		angry_at = newest
		angry_left = b.rng.randf_range(4.0, 8.0)
		_calm_until = b.minutes_here + angry_left + 12.0   # one flare of temper, then back to its plan
		var foe = b.sim.by_id.get(newest)
		if foe != null:
			if after_person:
				b.sim.log_event("The %s snaps round at %s, who is in its way." % [b.beast_name, b.sim.link(foe)], true)
			else:
				b.sim.log_event("The %s forgets what it came for and turns on %s!" % [b.beast_name, b.sim.link(foe)], true)
		b.path.clear()


func _chase(d) -> void:
	b._repath -= 1.0
	if b._repath <= 0.0 or b.path.is_empty():
		b._repath = 2.0
		b.path = b.map.find_path(b.tile, d.tile)
		if not b.path.is_empty():
			b.path.pop_back()


func _person_goal() -> void:
	if goal=="reclaim":
		_reclaim_goal()
		return
	var t = target()
	if goal == "prey" and (t == null or t.is_down()):
		var p = b._choose_prey()
		target_id = p.id if p != null else -1
		t = p
	if t == null:
		_satisfied("there is nobody left here it wants")
		return
	if goal != "prey" and t.is_down():
		if goal == "challenge":
			_satisfied("having beaten the temple's best, %s" % b.sim.link(t))
			return
		_satisfied("%s lies still" % b.sim.link(t))
		mem["grudges"].erase(t.id)
		return
	_chase(t)


func _at_goal() -> bool:
	if goal_tile.x < 0:
		return false
	return absi(b.tile.x - goal_tile.x) + absi(b.tile.y - goal_tile.y) <= 2 \
		or (goal_room != "" and goal_room != "courtyard" and b.map.room_at(b.tile) == goal_room)


func _place_goal() -> void:
	if goal_tile.x < 0:
		set_goal("prey")
		return
	if not _at_goal():
		b._repath -= 1.0
		if b.path.is_empty() and b._repath <= 0.0:
			b._repath = 3.0
			b.path = b.map.find_path(b.tile, goal_tile)
			if b.path.is_empty():
				# It can't get there: it takes it out on whoever is nearby.
				b.sim.log_event("The %s can't find a way in. It snarls and looks for someone to blame." % b.beast_name, true)
				set_goal("prey")
		return
	b.path.clear()
	progress += 1.0
	_do_goal()


func _do_goal() -> void:
	var sim = b.sim
	var first := progress <= 1.0
	var need: float = float(PLACE_GOALS.get(goal, {}).get("need", 6.0))
	match goal:
		"feed":
			var k = sim.get("kitchen")
			var ate := 0.0
			if k != null:
				for bag in k.stores:
					var bite := minf(float(bag["qty"]), 1.5)
					if bite > 0.0:
						bag["qty"] = float(bag["qty"]) - bite
						ate += bite
						break
			if first:
				sim.log_event("[b]The %s tears into the temple's stores in the %s.[/b] Rice everywhere." % [b.beast_name, b.map.room_name(goal_room)], true)
			if ate <= 0.0:
				sim.log_event("The %s finds the stores empty. It turns, slowly, to look at the people instead." % b.beast_name, true)
				set_goal("prey")
				return
			mem["hunger"] = maxf(0.0, float(mem["hunger"]) - 0.12)
		"hoard":
			if first:
				sim.log_event("The %s sweeps the offerings off the altar with its snout and gathers them under its belly." % b.beast_name, true)
			if b.rng.randf() < 0.3:
				for d in sim.cast:
					if absi(d.tile.x - b.tile.x) + absi(d.tile.y - b.tile.y) <= 4 and int(d.coins) > 0:
						d.coins = int(d.coins) - 1
						sim.log_event("A coin flies out of %s's sleeve and into the %s's pile." % [sim.link(d), b.beast_name], true)
						break
		"incense":
			if sim.incense_lit:
				if first:
					sim.log_event("The %s lies down by the burner and breathes the smoke. Its eyes half close." % b.beast_name, true)
				progress += 0.5   # lit incense soothes it faster
			elif first:
				sim.log_event("The %s sniffs the cold burner and huffs. Someone could light the incense..." % b.beast_name, true)
			elif progress > need * 0.6:
				sim.log_event("No smoke. The %s's patience runs out." % b.beast_name, true)
				mem["hunger"] = float(mem["hunger"]) + 0.2
				set_goal("prey")
				return
		"claim":
			if first or b.rng.randf() < 0.15:
				var lines := ["The %s roars from the %s. The roof tiles rattle. This is its place now.",
					"The %s scrapes its marks into the pillars of the %s.", "The %s lies across the doorway of the %s and dares anyone to pass."]
				sim.log_event(lines[b.rng.randi_range(0, lines.size() - 1)] % [b.beast_name, b.map.room_name(goal_room)], true)
		"drink_qi":
			if first:
				sim.log_event("The %s settles in the %s and starts to breathe in. Everyone nearby feels it pulling." % [b.beast_name, b.map.room_name(goal_room)], true)
			for d in sim.cast:
				if absi(d.tile.x - b.tile.x) + absi(d.tile.y - b.tile.y) <= 5:
					d.energy = maxf(0.0, d.energy - 0.02)
		"search_young":
			if first:
				sim.log_event("The %s pulls the %s apart log by log, crying, looking for something." % [b.beast_name, b.map.room_name(goal_room)], true)
			elif b.rng.randf() < 0.15:
				sim.log_event("The %s calls out for its young. Nothing answers." % b.beast_name, true)
				for d in sim.cast:
					d.mood = maxf(-1.0, d.mood - 0.02)
		"explore":
			if first:
				var bits := ["sniffs every corner of the %s", "knocks over a shelf in the %s to see what falls out", "stares for a long time at the painted walls of the %s",
					"lies down in the %s, rolls over once, and gets up again"]
				sim.log_event("The %s %s." % [b.beast_name, bits[b.rng.randi_range(0, bits.size() - 1)] % b.map.room_name(goal_room)], true)
			if progress >= 4.0:
				if not _next_explore():
					_satisfied("it has seen what it wanted to see")
			return
	if progress >= need:
		_satisfied(_done_text())


func _done_text() -> String:
	match goal:
		"feed": return "its belly full of the temple's rice"
		"hoard": return "its belly-pile of offerings clinking"
		"incense": return "calm and smelling of sandalwood"
		"claim": return "satisfied that everyone knows whose mountain this is"
		"drink_qi": return "fat with stolen qi"
		"search_young": return "still grieving; its young are not here"
	return "content"


func _reclaim_goal() -> void:
	var it = b.sim.crime._item_by_id(trophy_id)
	var site := _trophy_site(it if it!=null else {})
	if site.is_empty():
		# No false success: if the piece is gone/hidden, look elsewhere.
		set_goal("explore")
		return
	target_id = int(site.carrier)
	goal_tile = site.tile
	var t = target()
	var close: bool = abs(b.tile.x-goal_tile.x)+abs(b.tile.y-goal_tile.y)<=1
	if close and (t==null or t.is_down()):
		_take_back_trophy(t)
		return
	if t!=null:
		_chase(t)
		return
	# Find an adjacent walkable spot if the chest occupies a solid tile.
	b._repath -= 1.0
	if b._repath<=0.0 or b.path.is_empty():
		b._repath=2.0
		var best: Array=[]
		for offset in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var path: Array=b.map.find_path(b.tile,goal_tile+offset)
			if not path.is_empty() and (best.is_empty() or path.size()<best.size()):
				best=path
		b.path=best


func _take_back_trophy(holder) -> void:
	var sim = b.sim
	var it = sim.crime._item_by_id(trophy_id)
	var site := _trophy_site(it if it!=null else {})
	if site.is_empty() or abs(b.tile.x-site.tile.x)+abs(b.tile.y-site.tile.y)>1:
		return
	if site.carrier>=0 and (holder==null or holder.id!=site.carrier or not holder.is_down()):
		return
	var location: String = "from the ground" if it.location=="on the ground" else "from the chest"
	if it.location=="on the ground":
		sim.gear.remove_ground_valuable(it)
	if holder!=null and holder.carrying==it:
		holder.carrying=null
	var owner=sim.by_id.get(it.owner)
	if owner!=null:
		owner.items.erase(it)
	sim.items.erase(it)
	# Keepsake has left the temple inventory with the beast; keep its history.
	sim.item_world.destroy(it.item_id,"reclaimed and carried away by the "+b.beast_name)
	var place: String = location if holder==null else "from "+sim.link(holder)
	sim.log_event("[b]The %s takes back its %s[/b] %s." % [b.beast_name,trophy_kind,place],true)
	if holder!=null:
		holder.add_memory("The %s came back for its %s." % [b.beast_name,trophy_kind],0.8)
	_satisfied("it has its %s back" % trophy_kind)


func _satisfied(why: String) -> void:
	mem["got"][goal] = int(mem["got"].get(goal, 0)) + 1
	if goal == "feed":
		mem["hunger"] = 0.0
	b.state = "fleeing"
	leaving_calmly = true
	b.path.clear()
	b.sim.log_event("The %s turns for the way out, %s." % [b.beast_name, why], true)


# ================================================================ between visits

## The visit is over: remember who hurt it, who was kind, what frightened it.
func remember_visit() -> void:
	for id in b.wounders.keys():
		mem["grudges"][id] = maxf(float(mem["grudges"].get(id, 0.0)), float(b.wounders[id]))


func note_fear(w: String) -> void:
	mem["fears"][w] = int(mem["fears"].get(w, 0)) + 1


func note_kindness(d) -> void:
	mem["fond"][d.id] = float(mem["fond"].get(d.id, 0.0)) + 0.1


## Clever beasts flee sooner from something that has hurt them before.
func scared_of(w: String) -> bool:
	return b.intelligence != "dumb" and int(mem["fears"].get(w, 0)) >= 2


## Each morning: hunger grows, grudges fade a little.
static func new_day(memory: Dictionary) -> void:
	memory["hunger"] = minf(1.0, float(memory.get("hunger", 0.6)) + 0.25)
	var g: Dictionary = memory.get("grudges", {})
	for id in g.keys():
		g[id] = float(g[id]) * 0.9


## How much reason it has to come back (used when the temple picks the next beast).
static func drive(memory: Dictionary) -> float:
	var top := 0.0
	for v in memory.get("grudges", {}).values():
		top = maxf(top, float(v))
	return float(memory.get("hunger", 0.6)) * 0.3 + minf(0.5, top * 3.0)
