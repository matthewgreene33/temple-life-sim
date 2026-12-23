extends RefCounted
## Every item and every place an item can be, for one Season (systems-map.md §14, §18).
##
## Containers are where things physically are: a disciple's lockable chest, their sleeve and
## waist pouch, a hiding spot (under a mattress, buried in the garden, a hollow pillar),
## an altar, the treasury, the floor of a room. Items carry an owner separately, so
## "it's in Pang's pillow but it's marked with your plum blossom" is a fact the world knows.
##
## Typical use:
##   var world = ItemWorld.new(season)
##   world.add_person(3)                       # chest, sleeve, pouch for disciple 3
##   world.spawn(item, ItemWorld.chest_of(3))
##   world.move(item.id, ItemWorld.sleeve_of(7), 7, "steal", day)
##   world.add_resonance(item.id, "prayer", day)

signal moved(item, from_id: String, to_id: String, actor: int, reason: String)
signal owner_changed(item, old_owner: int, new_owner: int, reason: String)
signal stage_changed(item, stage: int, text: String)

const Item = preload("res://scripts/items/item.gd")
const Resonance = preload("res://scripts/items/resonance.gd")

## Container kinds: capacity is total weight; "on_person" kinds go wherever their owner goes.
const CONTAINER_KINDS := {
	"chest": {"capacity": 40.0, "lockable": true, "on_person": false},
	"sleeve": {"capacity": 2.0, "lockable": false, "on_person": true},
	"worn": {"capacity": 16.0, "lockable": false, "on_person": true},
	"pouch": {"capacity": 4.0, "lockable": false, "on_person": true},
	"back": {"capacity": 8.0, "lockable": false, "on_person": true},     # a sword on the back
	"hidden": {"capacity": 10.0, "lockable": false, "on_person": false},
	"altar": {"capacity": 30.0, "lockable": false, "on_person": false},
	"treasury": {"capacity": 500.0, "lockable": true, "on_person": false},
	"ground": {"capacity": 1000.0, "lockable": false, "on_person": false},
	"stone": {"capacity": 8.0, "lockable": false, "on_person": false},   # sword in the stone
	"merchant": {"capacity": 1000.0, "lockable": false, "on_person": false},
}
## Which reasons for a move count as the actor taking it against the owner's will.
const ILLICIT := ["steal", "pickpocket", "swap", "loot"]
## Awakened names: main resonance source -> adjectives / titles.
const AWAKE_ADJ := {
	"prayer": ["Holy", "Lotus", "Thousand-Prayer", "Listening"],
	"daily_use": ["Patient", "Faithful", "Humble", "Ten-Thousand-Day"],
	"cultivation": ["Breakthrough", "Cloud-Stepping", "Golden Core"],
	"battle": ["Unbroken", "Ten-Duel", "Iron-Hearted"],
	"kill_beast": ["Beast-Ending", "Calamity-Breaking"],
	"chronicle": ["Witnessing", "Remembering", "Chronicle"],
	"retelling": ["Storied", "Famous", "Much-Discussed"],
	"emotion": ["Weeping", "Longing", "Unforgiving", "Heartbroken"],
	"return": ["Returning", "Wandering", "Undying"],
}
const KIND_NOUN := {
	"bowl": "Bowl", "cup": "Cup", "broom": "Broom", "brush": "Brush", "beads": "Beads", "scripture": "Sutra",
	"robe": "Robe", "letter": "Letter", "keepsake": "Keepsake", "staff": "Staff", "weapon": "Weapon",
	"blade": "Blade", "bell": "Bell", "statue": "Statue", "lamp": "Lamp", "tool": "Tool", "trinket": "Charm",
}
const LEGEND_LINE := {
	"prayer": "So many prayers were said to it in the Season %s that it began to listen.",
	"daily_use": "It was used every single day of the Season %s by someone who never complained.",
	"cultivation": "It was there when someone broke through in the Season %s.",
	"battle": "It went through fight after fight in the Season %s and never broke.",
	"kill_beast": "It ended a beast in the Season %s.",
	"chronicle": "It was there on the worst day of the Season %s, and it remembers.",
	"retelling": "In the Season %s, everybody told stories about it. Some of them were even true.",
	"emotion": "It was soaked in feeling in the Season %s, and the feeling stayed.",
	"return": "It came back in the Season %s, as things like it do.",
}

var season := 0
var season_name := ""
var items := {}               # id -> Item
var containers := {}          # id -> {id, kind, owner, name, locked, lock_quality, place, items: [ids]}
var names := {}               # person id -> display name (for inspect text and provenance)
var day := 0
var max_eternal_per_season := 3
var _next := 0


func _init(p_season: int = 0, p_season_name: String = "") -> void:
	season = p_season
	season_name = p_season_name if p_season_name != "" else str(p_season)


static func chest_of(who: int) -> String:
	return "chest:%d" % who


static func sleeve_of(who: int) -> String:
	return "sleeve:%d" % who


static func worn_by(who: int) -> String:
	return "worn:%d" % who


static func pouch_of(who: int) -> String:
	return "pouch:%d" % who


static func back_of(who: int) -> String:
	return "back:%d" % who


func new_item_id() -> String:
	_next += 1
	while items.has("s%d-%d" % [season, _next]):
		_next += 1
	return "s%d-%d" % [season, _next]


# ---------------------------------------------------------------- containers

func add_container(id: String, kind: String, owner: int = Item.NO_OWNER, opts: Dictionary = {}) -> Dictionary:
	if containers.has(id):
		return containers[id]
	var c := {"id": id, "kind": kind, "owner": owner, "name": str(opts.get("name", kind)),
		"locked": bool(opts.get("locked", false)), "lock_quality": float(opts.get("lock_quality", 0.3)),
		"place": str(opts.get("place", "")), "items": []}
	containers[id] = c
	return c


## A disciple's personal containers: a lockable chest by their bed, a sleeve, a waist pouch, a back strap.
func add_person(who: int, display_name: String = "", chest_place: String = "") -> void:
	if display_name != "":
		names[who] = display_name
	add_container(chest_of(who), "chest", who, {"name": "%s's chest" % _nm(who), "place": chest_place})
	add_container(sleeve_of(who), "sleeve", who, {"name": "%s's sleeve" % _nm(who)})
	add_container(worn_by(who),"worn",who,{"name":"%s’s worn keepsakes" % _nm(who)})
	add_container(pouch_of(who), "pouch", who, {"name": "%s's waist pouch" % _nm(who)})
	add_container(back_of(who), "back", who, {"name": "%s's back" % _nm(who)})


func _nm(who: int) -> String:
	if who == Item.TEMPLE:
		return "the temple"
	return str(names.get(who, "someone"))


func load_of(container_id: String) -> float:
	if not containers.has(container_id):
		return INF
	var w := 0.0
	for iid in containers[container_id]["items"]:
		if not contains(iid, container_id):
			return INF
		w += float(items[iid].weight)
	return w


func fits(item, container_id: String) -> bool:
	if item == null or item.destroyed or not containers.has(container_id):
		return false
	var c: Dictionary = containers[container_id]
	var cap: float = float(CONTAINER_KINDS.get(c["kind"], {"capacity": 10.0})["capacity"])
	return load_of(container_id) + float(item.weight) <= cap


# ---------------------------------------------------------------- items

## Puts a new item into the world. If it has no id, one is given.
func spawn(item, container_id: String = "") -> bool:
	if item == null or item.destroyed or (container_id != "" and not containers.has(container_id)):
		return false
	if item.id == "":
		item.id = new_item_id()
	if items.has(item.id) or _membership_count(item.id) != 0 or (container_id != "" and not fits(item,container_id)):
		return false
	items[item.id] = item
	item.holder = ""
	if container_id != "":
		containers[container_id]["items"].append(item.id)
		item.holder = container_id
	item.hidden = container_id != "" and containers[container_id]["kind"] == "hidden"
	return true


## Makes a plain item. kind is an Item.KINDS key.
func make(kind: String, item_name: String, owner: int, container_id: String, value: float = 1.0, mark: String = ""):
	var it = Item.new()
	it.id = new_item_id()
	it.kind = kind
	it.name = item_name
	it.owner_id = owner
	it.value = value
	it.mark = mark
	it.born_season = season
	return it if spawn(it, container_id) else null


func get_item(id: String):
	return items.get(id, null)


## A location is real only when both sides agree and the item appears once.
func contains(id: String, container_id: String) -> bool:
	var it = items.get(id)
	return it != null and not it.destroyed and it.holder == container_id and containers.has(container_id) and containers[container_id].items.count(id) == 1


func _membership_count(id: String) -> int:
	var count := 0
	for c in containers.values():
		count += c.items.count(id)
	return count


## A checked transfer never changes an item that left the caller's expected source.
func move_from(id: String, from_container: String, to_container: String, actor: int, reason: String = "carry") -> bool:
	if not contains(id, from_container):
		return false
	return move(id,to_container,actor,reason)


## This is the sole custody mutation. Reject corruption or insufficient capacity
## before changing either container, the holder, history or emitted events.
func move(id: String, to_container: String, actor: int, reason: String = "carry") -> bool:
	var it = items.get(id, null)
	if it == null or it.destroyed or not containers.has(to_container):
		return false
	var from: String = it.holder
	if from != "":
		if not contains(id,from) or _membership_count(id) != 1:
			return false
	elif _membership_count(id) != 0:
		return false
	if from == to_container:
		return true  # idempotent, no duplicate or new event
	if not fits(it, to_container):
		return false
	if from != "":
		containers[from]["items"].erase(id)
	containers[to_container]["items"].append(id)
	it.holder = to_container
	it.hidden = containers[to_container]["kind"] == "hidden"
	if reason in ILLICIT:
		it.add_history(season, day, "Taken by %s from %s." % [_nm(actor), _container_name(from)])
	moved.emit(it, from, to_container, actor, reason)
	return true


## Read-only, safe even for a corrupted imported save. Unplaced items are
## supported (relics before discovery), but may not occur in any container.
func integrity_errors() -> Array:
	var errors: Array = []
	var counts := {}
	for cid in containers:
		for id in containers[cid].items:
			counts[id] = counts.get(id,0) + 1
			if not contains(id,cid):
				errors.append("container %s disagrees with item %s" % [cid,id])
	for id in items:
		var it = items[id]
		var count: int = counts.get(id,0)
		if it.id != id:
			errors.append("item key disagrees with identity %s" % id)
		if it.destroyed:
			if it.holder != "" or count != 0:
				errors.append("destroyed item %s still present" % id)
		elif it.holder == "":
			if count != 0:
				errors.append("unplaced item %s has membership" % id)
		elif count != 1 or not contains(id,it.holder):
			errors.append("item %s missing or duplicated in %s" % [id,it.holder])
	return errors


## Ownership changes: a gift, a sale, a duel prize, a blade choosing someone, the temple confiscating.
## Theft is NOT an ownership change: the thief only holds it.
func set_owner(id: String, new_owner: int, reason: String) -> void:
	var it = items.get(id, null)
	if it == null:
		return
	var old: int = it.owner_id
	if old == new_owner:
		return
	if old >= 0:
		it.owners_past.append({"name": _nm(old), "season": season, "season_name": season_name})
	it.owner_id = new_owner
	it.add_history(season, day, "Passed from %s to %s (%s)." % [_nm(old), _nm(new_owner), reason])
	owner_changed.emit(it, old, new_owner, reason)


## A thief swaps a fake for the real thing (§14). Returns the fake.
func swap_fake(id: String, thief: int, thief_container: String):
	var real = items.get(id, null)
	if real == null:
		return null
	var where: String = real.holder
	var fake = Item.from_dict(real.to_dict())
	fake.id = new_item_id()
	fake.fake_of = real.id
	fake.resonance = Resonance.new()
	fake.value = maxf(0.5, real.value * 0.1)
	fake.blade = null if real.blade == null else real.blade
	if not move(id, thief_container, thief, "swap"):
		return null
	spawn(fake, where)
	return fake


func destroy(id: String, why: String) -> bool:
	var it = items.get(id, null)
	if it == null:
		return false
	if it.destroyed:
		return it.holder == "" and _membership_count(id) == 0
	if it.holder != "":
		if not contains(id,it.holder) or _membership_count(id) != 1:
			return false
		containers[it.holder]["items"].erase(id)
	elif _membership_count(id) != 0:
		return false
	it.holder = ""
	it.destroyed = true
	it.hidden = false
	it.add_history(season, day, "Destroyed: %s." % why)
	return true


# ---------------------------------------------------------------- queries

func items_in(container_id: String) -> Array:
	var out: Array = []
	if containers.has(container_id):
		for iid in containers[container_id]["items"]:
			if contains(iid,container_id):
				out.append(items[iid])
	return out


func owned_by(who: int) -> Array:
	return items.values().filter(func(it): return it.owner_id == who and not it.destroyed)


## Everything physically on someone (sleeve, pouch, back), whoever owns it.
func carried_by(who: int) -> Array:
	var out: Array = []
	for c in [sleeve_of(who), pouch_of(who), back_of(who), worn_by(who)]:
		if containers.has(c):
			out.append_array(items_in(c))
	return out


## Who physically holds it right now: a person id, or Item.NO_OWNER if it's in a place.
func holder_person(it) -> int:
	if it.holder == "" or not containers.has(it.holder):
		return Item.NO_OWNER
	var c: Dictionary = containers[it.holder]
	if CONTAINER_KINDS.get(c["kind"], {}).get("on_person", false):
		return int(c["owner"])
	return Item.NO_OWNER


## True when the item is somewhere its owner didn't put it: in someone else's things or hidden.
## This is the world-truth behind "Who took my bowl?". Callers decide who gets to *know* it.
func is_misplaced(it) -> bool:
	if it.owner_id < 0 or it.holder == "" or not containers.has(it.holder):
		return it.owner_id >= 0 and it.holder == ""
	var c: Dictionary = containers[it.holder]
	if c["kind"] == "hidden":
		return true
	return int(c["owner"]) >= 0 and int(c["owner"]) != it.owner_id


## Can `who` prove this is theirs? Their mark on it does it; an unmarked thing is one word against another.
func can_prove(it, who: int) -> bool:
	return it.owner_id == who and it.mark != "" and it.fake_of == ""


## Recognising your old things in later Seasons (§18): matches a past owner's name.
func once_belonged_to(it, person_name: String) -> bool:
	for o in it.owners_past:
		if str(o.get("name", "")) == person_name:
			return true
	return false


## Things in a chest that a thief would pick, best first (value, greed and Resonance all draw the eye).
func loot_ranking(container_id: String, greed: float) -> Array:
	var arr := items_in(container_id)
	arr.sort_custom(func(a, b): return _loot_score(a, greed) > _loot_score(b, greed))
	return arr


func _loot_score(it, greed: float) -> float:
	var s: float = float(it.value) * (0.5 + greed) + float(it.resonance.stage) * 3.0
	if it.is_blade():
		s += 50.0
	return s


func _container_name(id: String) -> String:
	if id == "" or not containers.has(id):
		return "nowhere"
	return str(containers[id]["name"])


# ---------------------------------------------------------------- Resonance (§18)

## Adds Resonance. Handles stage changes: Touched gets its small bonus, Awakened gets a
## true name and a short legend (and a blade may grow a will). Returns the stage text or "".
func add_resonance(id: String, source: String, scale: float = 1.0, rng: RandomNumberGenerator = null) -> String:
	var it = items.get(id, null)
	if it == null or it.destroyed:
		return ""
	if it.is_blade():
		var Blade = load("res://scripts/items/blade.gd")
		scale *= float(Blade.MATERIALS[it.blade.material]["resonance"])
	var new_stage: int = it.resonance.add(source, day, scale)
	if new_stage == -1:
		return ""
	var text := ""
	match new_stage:
		Resonance.TOUCHED:
			var b: Dictionary = it.bonus()
			text = "%s has a faint glow now. (%s)" % [it.display_name().capitalize(), b.get("text", "")]
		Resonance.AWAKENED:
			awaken(it, rng)
			text = "%s has awakened. They call it %s." % [it.name.capitalize(), it.true_name]
	stage_changed.emit(it, new_stage, text)
	return text


## Remembers what a thing was steeped in (§18: a love letter never sent, a murdered disciple's robe).
func steep(id: String, feeling: String, scale: float = 1.0) -> String:
	var it = items.get(id, null)
	if it == null:
		return ""
	it.resonance.emotion = feeling
	if not it.tags.has("haunted") and scale >= 2.0:
		it.tags.append("haunted")
	return add_resonance(id, "emotion", scale)


func awaken(it, rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = hash(it.id)
	var src: String = it.resonance.main_source()
	if src == "":
		src = "daily_use"
	if it.true_name == "" or it.true_name == it.name:
		var adjs: Array = AWAKE_ADJ.get(src, AWAKE_ADJ["daily_use"])
		var adj: String = adjs[rng.randi_range(0, adjs.size() - 1)]
		var noun: String = KIND_NOUN.get(it.kind, "Charm")
		if it.owner_id >= 0 and names.has(it.owner_id) and rng.randf() < 0.5:
			it.true_name = "%s %s of %s" % [adj, noun, names[it.owner_id]]
		else:
			it.true_name = "The %s %s" % [adj, noun]
	if it.resonance.legend == "":
		it.resonance.legend = LEGEND_LINE.get(src, LEGEND_LINE["daily_use"]) % season_name
	it.add_history(season, day, "Awakened as %s." % it.true_name)
	# Blades used in breakthroughs and great duels may develop a will (§26b).
	if it.is_blade() and not it.blade.has_will() and (src == "battle" or src == "kill_beast" or src == "cultivation"):
		var Forge = load("res://scripts/items/blade_forge.gd")
		Forge._give_will(rng, it.blade)


## Items that have earned eternity this Season, strongest first, limited to the per-Season cap.
## The relic pool (relic_pool.gd) decides which of them it actually keeps.
func eternal_candidates() -> Array:
	var arr: Array = items.values().filter(func(it): return it.resonance.ready_for_eternity() and it.fake_of == "")
	arr.sort_custom(func(a, b): return a.resonance.points > b.resonance.points)
	return arr.slice(0, max_eternal_per_season)


# ---------------------------------------------------------------- the slice's cast

## Wraps the cast's existing belongings and blades (cast_generator.gd) so this system tracks
## them. The old dictionaries keep working; each gets an "item_id" pointing at its Item.
func adopt_cast(cast: Array) -> void:
	for d in cast:
		add_person(d.id, d.short_name() if d.has_method("short_name") else str(d.id))
		for legacy in d.items:
			var it = Item.from_legacy(legacy, season)
			spawn(it, worn_by(d.id) if legacy.get("location")=="worn" else chest_of(d.id))
			legacy["item_id"] = it.id
		if d.blade != null:
			var bit = d.blade.get("item", null)
			if bit != null:
				bit.owner_id = d.id
				spawn(bit, back_of(d.id))
				bit.blade.take_wielder(d.id, 0.2)


# ---------------------------------------------------------------- save / load (mid-Season saves)

func to_dict() -> Dictionary:
	var its := {}
	for k in items:
		its[k] = items[k].to_dict()
	return {"season": season, "season_name": season_name, "day": day, "next": _next,
		"names": names.duplicate(), "containers": containers.duplicate(true), "items": its}


static func from_dict(d: Dictionary):
	var w = load("res://scripts/items/item_world.gd").new(int(d.get("season", 0)), str(d.get("season_name", "")))
	w.day = int(d.get("day", 0))
	w._next = int(d.get("next", 0))
	for k in Dictionary(d.get("names", {})):
		w.names[int(k)] = d["names"][k]
	w.containers = Dictionary(d.get("containers", {})).duplicate(true)
	for c in w.containers.values():
		c["owner"] = int(c["owner"])
	var its: Dictionary = d.get("items", {})
	for k in its:
		w.items[k] = Item.from_dict(its[k])
	return w
