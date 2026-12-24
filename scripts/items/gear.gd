extends Node2D
## What people carry, and where everything else sits: hands, scabbards, sleeves, containers, the ground.
##
## No bag inventory. Everyone has:
##   active hand and a second grip for one-handed equipment. The active item gates actions: a broom, a bucket, a drawn sword, a hoe.
##   a scabbard (鞘)   once picked up it is worn on the back and holds one sword. Drawing takes a moment.
##   sleeve pockets   SLEEVE_SLOTS small things (talismans, pills, letters). The pockets belong to the
##                    robe, not the person: if a robe ever comes off, what is in its sleeves goes with it.
##
## Everything else is a real object somewhere: in a container (broom cabinets and the tool chest in the
## woodshed, the talisman box by the altar...) or on the ground. Anything can go into any container with
## room. NPCs follow the same rules: no broom left in the cabinets means dusting by hand.
##
## Each Season builds its own Gear: nothing carries over.

## What things are. "small" things fit in a sleeve; "worn" things go on the body when picked up.
const KINDS := {
	"broom": {"name": "broom", "small": false},
	"bucket": {"name": "bucket", "small": false},
	"hoe": {"name": "hand hoe", "small": true},
	"trowel": {"name": "garden trowel", "small": true},
	"pruners": {"name": "pruning shears", "small": true},
	"rake": {"name": "bamboo rake", "small": false},
	"hatchet": {"name": "hatchet", "small": false},
	"sword": {"name": "iron practice sword", "small": false, "sword": true},
	"scabbard": {"name": "scabbard", "small": false, "worn": true},
	"talisman": {"name": "talisman", "small": true},
	"pill": {"name": "pill", "small": true},
	"snack": {"name": "packed pickle snack", "small": true},
	"knife": {"name": "thin black knife", "small": true},
	"rat_bane": {"name": "rat bane dose", "small": true},
	"wet_rag": {"name": "wet rag", "small": true},
	"letter": {"name": "letter", "small": true},
	"robe": {"name": "robe", "small": false},
	"instrument": {"name": "instrument", "small": false},   # scripts/music: the item says which, and if it fits a sleeve
}

## Containers: which map objects hold things, and how many. Capacity counts items; tune freely.
const CONTAINERS := {
	"broom_cabinet": {"name": "Broom cabinet", "capacity": 4},
	"tool_chest": {"name": "Tool chest", "capacity": 10},
	"weapon_rack": {"name": "Weapon rack", "capacity": 6},
	"talisman_box": {"name": "Talisman box", "capacity": 20},
	"sword_stand": {"name": "Sword stand", "capacity": 1},   # the Hall of Swords: one famous blade each
	"fire_buckets": {"name": "Fire buckets", "capacity": 6},   # beside the well, outside anything that burns
}
## What each container starts the Season with.
const STOCK := {
	"broom_cabinet": ["broom", "broom", "broom", "broom"],
	"tool_chest": ["bucket", "bucket", "hoe", "trowel", "pruners", "rake", "hatchet", "scabbard", "sword"],
	"weapon_rack": ["sword", "sword", "scabbard", "scabbard"],
}
const SwordSmith = preload("res://scripts/items/sword_smith.gd")
const MusicInstruments = preload("res://scripts/music/instruments.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
## Where a thing goes back to when an NPC tidies up (else any container with room).
const HOME := {"bucket": "fire_buckets", "broom": "broom_cabinet", "talisman": "talisman_box", "sword": "weapon_rack", "scabbard": "weapon_rack"}

const SLEEVE_SLOTS := 3
const DRAW_MINUTES := 1.0   # drawing a sword from the scabbard takes a moment

var sim
var map
var containers := {}   # tile -> {kind, name, tile, capacity, items: [item]}
var ground := {}       # tile -> [item]
var hands := {}        # person id -> item
var offhands := {}     # secondary grip, swap to use
var scabbards := {}    # person id -> {"item": scabbard item, "sword": item or null}
var robes := {}        # person id -> the robe they wear: {uid, kind: "robe", name, pockets: [item]}
var stolen: Array = []  # blades taken from the Hall of Swords: {item, thief, day} (sword_hall.gd)
var _next := 0


func setup(s) -> void:
	sim = s
	map = s.map
	for t in map.objects.keys():
		var what: String = map.objects[t]
		if CONTAINERS.has(what):
			var c := add_container(t, what)
			for k in STOCK.get(what, []):
				c["items"].append(make(k))
			if what == "tool_chest" and sim.drag_distress_enabled:
				c["items"].append(make("wet_rag"))
	if sim.fire_buckets_enabled:
		_stand_fire_buckets()
	for d in sim.cast:
		if d == sim.mode.player:
			continue   # Wardrobe provisions the player after starting equipment.
		robe_on(d)
		_equip_starting_blade(d)
	_rack_made_swords()
	# A sword assigned to the player in the Sword Maker takes priority over the rolled blade.
	if not scabbards.has(sim.mode.player.id):
		_equip_starting_blade(sim.mode.player)


## The only other buckets sit in tool chests, which stand in the woodshed: a woodshed fire
## would otherwise leave the whole temple with nothing to carry water in.
func _stand_fire_buckets() -> void:
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var t: Vector2i = map.WELL_SIDE + dv
		if map.walkable(t) and not map.objects.has(t) and not containers.has(t):
			var c := add_container(t, "fire_buckets")
			for i in 3:
				c["items"].append(make("bucket"))
			return


func _equip_starting_blade(d) -> void:
	if d.blade == null or not (d.blade.get("look", null) is Dictionary):
		return
	var sc := make("scabbard")
	var sw := display_item(d.blade["look"])
	sw["name"] = str(d.blade.get("name", sw["name"]))
	sw["legendary"] = true
	sw["combat_blade"] = d.blade
	scabbards[d.id] = {"item": sc, "sword": null}
	_seat_sword(scabbards[d.id], sw)


## Swords made in the sword maker (New Game screen) go where the New Game screen sent them
## ("place"): "rack" (the weapon rack), "hall" (a stand in the Hall of Swords), "char:<name>"
## (that hand-made character's back) or "" (fate: legendary ones to the best fighter, others to
## the rack). Then any empty stands in the Hall of Swords get blades with histories of their own.
func _rack_made_swords() -> void:
	var made: Array = GameSetup.swords if GameSetup.active else []
	var racks: Array = containers.values().filter(func(c): return c["kind"] == "weapon_rack")
	var spare: Array = containers.values().filter(func(c): return c["kind"] == "tool_chest")
	var storage := racks + spare
	var stands: Array = containers.values().filter(func(c): return c["kind"] == "sword_stand")
	for spec in made:
		var place: String = str(spec.get("place", ""))
		var legendary: bool = spec.get("legend", null) is Dictionary
		if place == "hall" and _to_stand(stands, display_item(spec)):
			continue
		var holder = null
		if place.begins_with("char:"):
			for d in sim.cast:
				var c = d.get("custom")
				if c is Dictionary and not c.is_empty() and ("%s %s" % [c.get("surname", ""), c.get("given_name", "")]).strip_edges() == place.substr(5):
					holder = d
		elif place == "" and legendary:
			for d in sim.cast:
				if d != sim.mode.player and d.blade == null and d.get("dead") != true and (holder == null or d.fighting > holder.fighting):
					holder = d
		if holder != null:
			arm(holder, spec)
			continue
		var it := display_item(spec)
		if storage.is_empty():
			_to_ground(map.GATE_INSIDE, it)
			continue
		var destination: Dictionary = storage[0]
		for c in storage:
			if room_in(c) > 0:
				destination = c
				break
		if room_in(destination) == 0:
			destination["capacity"] += 1   # make room for the sword selected in New Game
		destination["items"].append(it)
	# The Hall's own famous blades.
	if not stands.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([int(sim.season_seed), "sword_hall"])
		var Forge = load("res://scripts/items/blade_forge.gd")
		var want := mini(stands.size(), rng.randi_range(2, 4))
		var have := 0
		for c in stands:
			have += c["items"].size()
		for _i in maxi(0, want - have):
			var it = Forge.generate(rng, 0, {"tier": "great" if rng.randf() < 0.5 else "lesser"})
			var spec := SwordSmith.for_blade(it.blade, rng)
			spec["legend"] = it.blade.to_dict()
			_to_stand(stands, display_item(spec))


## A sword as a thing on a stand or a rack, carrying its look and (if any) its history.
func display_item(spec: Dictionary) -> Dictionary:
	var it := make("sword")
	it["spec"] = spec.duplicate(true)
	it["name"] = str(spec.get("name", it["name"]))
	if spec.get("legend", null) is Dictionary:
		it["legendary"] = true
	return it


func _to_stand(stands: Array, it: Dictionary) -> bool:
	for c in stands:
		if room_in(c) > 0:
			c["items"].append(it)
			return true
	return false


## Puts a made sword on someone's back in its scabbard. A legendary one becomes their blade,
## with its spirit and history (sword_spirit.gd works on them from the first morning).
func arm(holder, spec: Dictionary) -> void:
	var sw := display_item(spec)
	if spec.get("legend", null) is Dictionary:
		var b = load("res://scripts/items/blade.gd").from_dict(spec["legend"])
		var cd: Dictionary = b.to_combat_dict()
		cd["look"] = spec.duplicate(true)
		holder.blade = cd
		sw["combat_blade"] = cd
		holder.backstory.append("Carries %s, a legendary blade %s." % [b.blade_name, cd["desc"]])
		sw["name"] = b.blade_name
	if scabbards.has(holder.id):
		_to_ground(holder.tile, scabbards[holder.id]["item"])
		if scabbards[holder.id]["sword"] != null:
			_to_ground(holder.tile, scabbards[holder.id]["sword"])
	scabbards[holder.id] = {"item": make("scabbard"), "sword": null}
	_seat_sword(scabbards[holder.id], sw)


# ---------------------------------------------------------------- things

func make(kind: String) -> Dictionary:
	_next += 1
	var it := {"uid": _next, "kind": kind, "name": str(KINDS.get(kind, {"name": kind})["name"])}
	if kind == "robe":
		it["pockets"] = []
	return it


static func is_small(it: Dictionary) -> bool:
	return bool(it.get("small", KINDS.get(it["kind"], {}).get("small", false)))


static func a_name(it: Dictionary) -> String:
	var n: String = it["name"]
	return ("an " if n.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + n


# ---------------------------------------------------------------- containers and the ground

func add_container(t: Vector2i, kind: String) -> Dictionary:
	var spec: Dictionary = CONTAINERS[kind]
	var c := {"kind": kind, "name": spec["name"], "tile": t, "capacity": int(spec["capacity"]), "items": []}
	containers[t] = c
	return c


func container_at(t: Vector2i) -> Variant:
	return containers.get(t, null)


func room_in(c: Dictionary) -> int:
	return int(c["capacity"]) - c["items"].size()


func count_in(c, kind: String) -> int:
	if c == null:
		return 0
	var n := 0
	for it in c["items"]:
		if it["kind"] == kind:
			n += 1
	return n


## "4 brooms" / "2 buckets, a hoe and a scabbard" / "nothing".
func contents_text(c: Dictionary) -> String:
	var counts := {}
	var order: Array = []
	for it in c["items"]:
		if not counts.has(it["name"]):
			order.append(it["name"])
		counts[it["name"]] = int(counts.get(it["name"], 0)) + 1
	if order.is_empty():
		return "empty"
	var parts: Array = []
	for n in order:
		parts.append(("%d %ss" % [counts[n], n]) if counts[n] > 1 else ("a " + n))
	if parts.size() == 1:
		return parts[0]
	return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + parts[-1]


func ground_at(t: Vector2i) -> Array:
	return ground.get(t, [])


func _to_ground(t: Vector2i, it: Dictionary) -> void:
	if not ground.has(t):
		ground[t] = []
	ground[t].append(it)
	queue_redraw()


func drop_valuable(d, item_id: int) -> Dictionary:
	var item = d.carrying
	if item == null or int(item["id"]) != item_id:
		return {"ok": false, "text": "That item is no longer in your pouch."}
	var source: String = sim.item_world.pouch_of(d.id)
	var destination: String = "ground:" + str(d.tile)
	if not sim.crime.keepsake_at(item, source):
		return {"ok": false, "text": "That item is not in your pouch."}
	if not sim.item_world.containers.has(destination):
		sim.item_world.add_container(destination, "ground")
	if not sim.item_world.move(item.item_id, destination, d.id, "drop"):
		return {"ok": false, "text": "The item cannot be set down."}
	var dropped := make("keepsake")
	dropped["name"] = item["name"]
	dropped["valuable"] = item
	item["location"] = "on the ground"
	item["stash"] = ""
	item["set_down_by"] = d.id
	d.carrying = null
	d.scheme = {}
	_to_ground(d.tile, dropped)
	_changed()
	return {"ok": true, "text": "You set the %s down." % item["name"]}


func remove_ground_valuable(item: Dictionary) -> void:
	for t in ground.keys():
		ground[t] = ground[t].filter(func(entry): return entry.get("valuable") != item)
		if ground[t].is_empty():
			ground.erase(t)
	queue_redraw()


func _from(list: Array, kind: String, uid := -1) -> Variant:
	for i in list.size():
		var it: Dictionary = list[i]
		if (uid >= 0 and it["uid"] == uid) or (uid < 0 and it["kind"] == kind):
			list.remove_at(i)
			return it
	return null


# ---------------------------------------------------------------- what a person has

func robe_on(d) -> Dictionary:
	if d.get("clothing") == "undergarments":
		return {}
	if not robes.has(d.id):
		robes[d.id] = make("robe")
	return robes[d.id]


func hand_of(d) -> Variant:
	if d == null or not ("id" in d):   # outsiders and beasts carry no temple gear
		return null
	return hands.get(d.id, null)


func offhand_of(d):
	return offhands.get(d.id)


func swap_hands(d) -> Dictionary:
	var other = offhand_of(d)
	if other == null:
		return {"ok": false, "text": "Your other hand is empty."}
	var active = hand_of(d)
	if active != null:
		offhands[d.id] = active
	else:
		offhands.erase(d.id)
	hands[d.id] = other
	_changed()
	return {"ok": true, "text": "You ready the %s." % other.name}


func holding(d, kind: String) -> bool:
	var h = hand_of(d)
	return h != null and h["kind"] == kind


func sleeve_of(d) -> Array:
	return robe_on(d).get("pockets",[])


func sleeve_space(d) -> bool:
	return d.get("clothing") != "undergarments" and sleeve_of(d).size() < SLEEVE_SLOTS


func count_sleeve(d, kind: String) -> int:
	var n := 0
	for it in sleeve_of(d):
		if it["kind"] == kind:
			n += 1
	return n


func consume_carried(d, kind: String) -> bool:
	if holding(d, kind):
		hands.erase(d.id)
	elif _from(sleeve_of(d), kind) == null:
		return false
	_changed()
	return true


func scabbard_of(d) -> Variant:
	return scabbards.get(d.id, null)


func sword_sheathed(d) -> bool:
	var s = scabbard_of(d)
	return s != null and s["sword"] != null


## A plain scabbard takes the design of the first custom blade fitted to it.
## The design belongs to the scabbard from then on.
func _seat_sword(scabbard: Dictionary, sword: Dictionary) -> void:
	var item: Dictionary = scabbard["item"]
	var spec: Dictionary = sword.get("spec", {})
	if item.get("spec", {}).is_empty() and not spec.is_empty():
		item["spec"] = spec.duplicate()
	scabbard["sword"] = sword


func carried_legendary_swords(d) -> Array:
	var scabbard = scabbard_of(d)
	return [hand_of(d), offhand_of(d), scabbard["sword"] if scabbard != null else null].filter(
		func(item): return item != null and item.get("legendary", false) and item.get("spec") is Dictionary)


## Put a thing on a person where it naturally goes. Returns where ("" = no room, nothing changed).
func receive(d, it: Dictionary) -> String:
	var k: String = it["kind"]
	if k == "scabbard" and scabbard_of(d) == null:
		scabbards[d.id] = {"item": it, "sword": null}
		return "scabbard"
	if KINDS.get(k, {}).get("sword", false) and scabbard_of(d) != null and scabbard_of(d)["sword"] == null:
		_seat_sword(scabbards[d.id], it)
		return "sheath"
	if is_small(it) and sleeve_space(d):
		sleeve_of(d).append(it)
		return "sleeve"
	if hand_of(d) == null and (offhand_of(d) == null or not two_handed(it)):
		hands[d.id] = it
		return "hand"
	if offhand_of(d) == null and not two_handed(it) and not two_handed(hand_of(d)):
		offhands[d.id] = it
		return "offhand"
	return ""


static func two_handed(it) -> bool:
	return it != null and (it.kind in ["broom", "rake"] or it.get("two_handed", false))


func _where_text(where: String, it: Dictionary) -> String:
	match where:
		"offhand":
			return "You take the %s in your other hand." % it.name
		"scabbard":
			return "You sling the scabbard across your back."
		"sheath":
			return "You slide the %s into your scabbard." % it["name"]
		"sleeve":
			return "You tuck the %s into your sleeve." % it["name"]
	return "You take the %s in your hands." % it["name"]


func _full_text(d, it: Dictionary) -> String:
	var h = hand_of(d)
	if h == null:
		return "Free both hands to carry the %s." % it.name
	if is_small(it):
		return "Your sleeves are full and your hands hold %s." % a_name(h)
	return "Your hands are full (%s). Put it down first." % a_name(h)


## Take one thing of a kind out of the container at t. {ok, text}.
func take(d, t: Vector2i, kind: String) -> Dictionary:
	var c = container_at(t)
	if c == null:
		return {"ok": false, "text": "There is nothing to open here."}
	var it = _from(c["items"], kind)
	if it == null:
		return {"ok": false, "text": "The %s has no %s left." % [c["name"].to_lower(), KINDS.get(kind, {"name": kind})["name"]]}
	var where := receive(d, it)
	if where == "":
		c["items"].append(it)
		return {"ok": false, "text": _full_text(d, it)}
	_changed()
	return {"ok": true, "text": "%s (%s now holds %s.)" % [_where_text(where, it), c["name"], contents_text(c)]}


## Pick a thing up off the ground at t.
func pick_up(d, t: Vector2i, uid: int) -> Dictionary:
	var list: Array = ground_at(t)
	var it = _from(list, "", uid)
	if it == null:
		return {"ok": false, "text": "It isn't there any more."}
	if it.has("valuable"):
		var item: Dictionary = it["valuable"]
		if d.carrying != null:
			list.append(it)
			return {"ok": false, "text": "Your keepsake pouch is full."}
		if d.tile != t:
			list.append(it)
			return {"ok": false, "text": "You need to stand by the keepsake."}
		var physical = sim.item_world.get_item(item.get("item_id",""))
		if physical == null or physical.holder != "ground:" + str(t) or not sim.item_world.move(physical.id,sim.item_world.pouch_of(d.id),d.id,"carry"):
			list.append(it)
			return {"ok":false,"text":"The keepsake cannot fit in your pouch or is no longer there."}
		if list.is_empty():
			ground.erase(t)
		item["location"] = "carried by " + d.short_name()
		item.erase("set_down_by")
		d.carrying = item
		if item.get("trophy",false) and not item.get("claimed",false):
			item.claimed = true
			d.add_memory("Picked up the %s from the battlefield." % item.name,0.7)
			sim.log_event("%s picks up the %s." % [sim.link(d),item.name],true)
			var beast = sim.combat.beast if sim.combat!=null else null
			if is_instance_valid(beast) and beast.seed_value==item.beast_seed:
				for o in sim.cast:
					if o!=d and beast.attackers.has(o.id) and o.tv("greed")>0.65 and item.value>=40 and o.tile.distance_to(t)<=7 and sim.map.in_view(o.tile,t):
						o.add_grudge(d,0.2,"took the %s that should be mine" % item.name)
		_changed()
		return {"ok": true, "text": "You put the %s in your waist pouch." % item["name"]}
	if it.get("heavy", false):   # big instruments are dragged, not carried (music_system.gd)
		list.append(it)
		return {"ok": false, "text": "The %s is far too big to carry. Drag it instead." % it["name"]}
	var where := receive(d, it)
	if where == "":
		list.append(it)
		return {"ok": false, "text": _full_text(d, it)}
	it.erase("battle_drop")
	if list.is_empty():
		ground.erase(t)
	_changed()
	return {"ok": true, "text": _where_text(where, it)}


## Take something off the person. which: "hand", "scabbard" (with its sword), "sword" (sheathed only), "sleeve:<uid>".
func _take_off(d, which: String) -> Variant:
	if which == "offhand":
		var other = offhand_of(d)
		offhands.erase(d.id)
		return other
	if which == "hand":
		var h = hand_of(d)
		hands.erase(d.id)
		return h
	if which == "scabbard":
		var s = scabbard_of(d)
		if s == null:
			return null
		scabbards.erase(d.id)
		var it: Dictionary = s["item"]
		it["sword"] = s["sword"]   # a scabbard set down keeps its sword
		return it
	if which == "sword":
		var s2 = scabbard_of(d)
		if s2 == null or s2["sword"] == null:
			return null
		var sw = s2["sword"]
		s2["sword"] = null
		return sw
	if which.begins_with("sleeve:"):
		return _from(sleeve_of(d), "", int(which.substr(7)))
	return null


func _put_back_on(d, which: String, it: Dictionary) -> void:
	if which == "offhand":
		offhands[d.id] = it
	elif which == "hand":
		hands[d.id] = it
	elif which == "scabbard":
		scabbards[d.id] = {"item": it, "sword": it.get("sword", null)}
		it.erase("sword")
	elif which == "sword":
		scabbards[d.id]["sword"] = it
	else:
		sleeve_of(d).append(it)


## A scabbard put down holding a sword counts as two things in a container.
static func _bulk(it: Dictionary) -> int:
	return 2 if it.get("sword", null) != null else 1


## Put something into the container at t.
func put(d, t: Vector2i, which: String) -> Dictionary:
	var c = container_at(t)
	if c == null:
		return {"ok": false, "text": "There is nothing to put it in here."}
	var it = _take_off(d, which)
	if it == null:
		return {"ok": false, "text": "You aren't carrying that."}
	if room_in(c) < _bulk(it):
		_put_back_on(d, which, it)
		return {"ok": false, "text": "The %s is full (%d of %d)." % [c["name"].to_lower(), c["items"].size(), c["capacity"]]}
	if it.get("sword", null) != null:   # the scabbard goes in, and its sword beside it
		c["items"].append(it["sword"])
	it.erase("sword")
	c["items"].append(it)
	_changed()
	return {"ok": true, "text": "You put the %s in the %s. (%s)" % [it["name"], c["name"].to_lower(), contents_text(c)]}


## Drop something where the person stands.
func drop(d, which: String) -> Dictionary:
	var it = _take_off(d, which)
	if it == null:
		return {"ok": false, "text": "You aren't carrying that."}
	var sw = it.get("sword", null)
	it.erase("sword")
	_to_ground(d.tile, it)
	if sw != null:
		_to_ground(d.tile, sw)
		_changed()
		return {"ok": true, "text": "You unbuckle the scabbard and set it down, sword and all."}
	_changed()
	return {"ok": true, "text": "You set the %s down on the ground." % it["name"]}


## Small thing from hand to sleeve, or from sleeve to hand.
func to_sleeve(d) -> Dictionary:
	var h = hand_of(d)
	if h == null or not is_small(h):
		return {"ok": false, "text": "That won't fit in a sleeve."}
	if not sleeve_space(d):
		return {"ok": false, "text": "Your sleeves are full."}
	hands.erase(d.id)
	sleeve_of(d).append(h)
	_changed()
	return {"ok": true, "text": "You tuck the %s into your sleeve." % h["name"]}


func from_sleeve(d, uid: int) -> Dictionary:
	if hand_of(d) != null:
		return {"ok": false, "text": "Your hands are full (%s)." % a_name(hand_of(d))}
	var it = _from(sleeve_of(d), "", uid)
	if it == null:
		return {"ok": false, "text": "It isn't in your sleeve."}
	hands[d.id] = it
	_changed()
	return {"ok": true, "text": "You take the %s out of your sleeve." % it["name"]}


## Called when the draw finishes (it takes DRAW_MINUTES). Whatever was in the hand goes on the ground.
func draw_sword(d) -> Dictionary:
	if not sword_sheathed(d):
		return {"ok": false, "text": "Your scabbard is empty."}
	var h = hand_of(d)
	var extra := ""
	if h != null and not KINDS.get(h["kind"], {}).get("sword", false):
		hands.erase(d.id)
		_to_ground(d.tile, h)
		extra = " The %s drops to the ground." % h["name"]
	elif h != null:
		return {"ok": false, "text": "You already have a sword in your hand."}
	hands[d.id] = _take_off(d, "sword")
	_changed()
	return {"ok": true, "text": "You draw the %s.%s" % [hands[d.id]["name"], extra]}


func sheathe(d) -> Dictionary:
	var h = hand_of(d)
	var s = scabbard_of(d)
	if h == null or not KINDS.get(h["kind"], {}).get("sword", false):
		return {"ok": false, "text": "You aren't holding a sword."}
	if s == null or s["sword"] != null:
		return {"ok": false, "text": "You have no empty scabbard."}
	hands.erase(d.id)
	_seat_sword(s, h)
	_changed()
	return {"ok": true, "text": "You slide the %s back into its scabbard." % h["name"]}


## A body drops what was in its hands. (The robe, sleeves and scabbard stay on it.)
func on_death(d) -> void:
	if offhand_of(d) != null:
		_to_ground(d.tile, _take_off(d, "offhand"))
	var h = hand_of(d)
	if h != null:
		hands.erase(d.id)
		_to_ground(d.tile, h)


## A rushed drop spills a bucket. Ordinary placement preserves its contents.
func combat_drop(d, slot: String) -> void:
	var item = hand_of(d) if slot == "hand" else offhand_of(d)
	if item != null:
		if item.kind == "bucket":
			item["garden_water"] = 0
		item.battle_drop = true
		drop(d, slot)


func wielded_blade(d):
	var h = hand_of(d)
	return h.get("combat_blade") if h != null and h.kind == "sword" else null


func holds_sword(d) -> bool:
	var h = hand_of(d)
	return h != null and KINDS.get(h["kind"], {}).get("sword", false)


# ---------------------------------------------------------------- NPC plans (same rules as the player)

## A walkable tile next to a container (the container's own tile if it is walkable).
func access_tile(t: Vector2i, from: Vector2i) -> Vector2i:
	if map.walkable(t):
		return t
	var best := Vector2i(-1, -1)
	var best_d := INF
	for dv in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var n: Vector2i = t + dv
		if map.walkable(n) and Vector2(n - from).length() < best_d:
			best_d = Vector2(n - from).length()
			best = n
	return best


func _nearest(from: Vector2i, ok: Callable) -> Variant:
	var best = null
	var best_d := INF
	for c in containers.values():
		if not ok.call(c):
			continue
		var dd: float = Vector2(c["tile"] - from).length()
		if dd < best_d and access_tile(c["tile"], from).x >= 0:
			best_d = dd
			best = c
	return best


## Steps to fetch one thing of a kind from the nearest container that has one. [] if none anywhere.
## usable (optional) is given the tile to stand on and may rule a container out.
func plan_fetch(d, kind: String, usable := Callable()) -> Array:
	var c = _nearest(d.tile, func(cc): return count_in(cc, kind) > 0 \
		and (not usable.is_valid() or usable.call(access_tile(cc["tile"], d.tile))))
	if c == null:
		return []
	var t: Vector2i = c["tile"]
	var noun: String = KINDS.get(kind, {"name": kind})["name"]
	return [{"walk": access_tile(t, d.tile), "text": "Fetching %s from the %s" % [noun, c["name"].to_lower()]},
		{"call": func():
			var h = hand_of(d)
			if h != null and h["kind"] == kind:
				return []
			if h != null and not is_small({"kind": kind}):
				drop(d, "hand")
			take(d, t, kind)
			return []}]


## Steps to put whatever is in the hand back in a container (its home kind first). [] if nothing to do.
func plan_stow(d) -> Array:
	if holding(d,"robe"):
		return []
	var h = hand_of(d)
	if h == null:
		return []
	var home: String = HOME.get(h["kind"], "tool_chest")
	var c = _nearest(d.tile, func(cc): return cc["kind"] == home and room_in(cc) > 0)
	if c == null:
		c = _nearest(d.tile, func(cc): return room_in(cc) > 0 and cc["kind"] != "sword_stand")
	if c == null:
		return []
	var t: Vector2i = c["tile"]
	return [{"walk": access_tile(t, d.tile), "text": "Putting the %s away" % h["name"]},
		{"call": func():
			put(d, t, "hand")
			return []}]


# ---------------------------------------------------------------- drawing

func _changed() -> void:
	queue_redraw()
	if sim != null and sim.get("ui") != null and sim.ui.has_method("refresh_inventory"):
		sim.ui.refresh_inventory()


func _draw() -> void:
	if map == null:
		return
	# The Hall of Swords: each famous blade lies across the two arms of its stand.
	for c in containers.values():
		if c["kind"] == "fire_buckets":
			for i in mini(3, count_in(c, "bucket")):
				draw_item(self, "bucket", map.tile_center(c["tile"]) + Vector2(-9 + i * 9, 2))
		if c["kind"] != "sword_stand" or c["items"].is_empty():
			continue
		var it: Dictionary = c["items"][0]
		var mid: Vector2 = map.tile_center(c["tile"]) + Vector2(0, 6)
		for x in [-14.0, 11.0]:
			draw_rect(Rect2(mid + Vector2(x, -5), Vector2(3, 9)), Color(0.36, 0.14, 0.09))
			draw_rect(Rect2(mid + Vector2(x, -5), Vector2(3, 9)), Color(0.12, 0.05, 0.03), false, 1.0)
		if it.get("spec", {}).is_empty():
			draw_item(self, it["kind"], mid + Vector2(0, -5), 0.0)
		else:
			# Shown big and a little tall (the oblique camera squashes it) so each blade reads.
			draw_set_transform(mid + Vector2(-8, -6), 0.0, Vector2(1.0, 1.6))
			SwordSmith.draw_bare(self, it["spec"], Vector2.ZERO, 0.0, 0.0, 1.3)
			draw_set_transform(Vector2.ZERO)
	for t in ground.keys():
		var p: Vector2 = map.tile_center(t)
		var i := 0
		for it in ground[t]:
			draw_item(self, it["kind"], p + Vector2(-6 + i * 5, 4 + i * 2), 0.7, it.get("spec", {}))
			i += 1


## A little picture of a thing, centred on at, for the ground and for hands.
static func draw_item(ci: CanvasItem, kind: String, at: Vector2, angle := 0.0, spec := {}) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	match kind:
		"broom":
			ci.draw_line(at - dir * 8.0, at + dir * 6.0, Color(0.5, 0.35, 0.18), 1.5)
			ci.draw_circle(at + dir * 8.0, 3.0, Color(0.8, 0.7, 0.35))
		"bucket":
			ci.draw_rect(Rect2(at + Vector2(-4, -4), Vector2(8, 8)), Color(0.48, 0.34, 0.2))
			ci.draw_rect(Rect2(at + Vector2(-4, -4), Vector2(8, 2)), Color(0.3, 0.3, 0.32))
		"hoe", "trowel":
			ci.draw_line(at - dir * 4.0, at + dir * 3.0, Color(0.5, 0.35, 0.18), 1.5)
			var head := at + dir * 3.0
			ci.draw_line(head - Vector2(-dir.y, dir.x) * 2.5, head + Vector2(-dir.y, dir.x) * 2.5, Color(0.63, 0.65, 0.66), 2.0)
		"pruners":
			ci.draw_line(at - dir * 4.0, at + dir * 4.0 + Vector2(-dir.y, dir.x) * 2.0, Color(0.64, 0.67, 0.67), 1.5)
			ci.draw_line(at - dir * 4.0, at + dir * 4.0 - Vector2(-dir.y, dir.x) * 2.0, Color(0.64, 0.67, 0.67), 1.5)
		"rake", "hatchet":
			ci.draw_line(at - dir * 8.0, at + dir * 7.0, Color(0.5, 0.35, 0.18), 1.5)
			ci.draw_line(at + dir * 7.0, at + dir * 7.0 + Vector2(-dir.y, dir.x) * 4.0, Color(0.55, 0.55, 0.58), 2.5)
		"sword":
			if not spec.is_empty():
				SwordSmith.draw_bare(ci, spec, at, angle)
				return
			ci.draw_line(at - dir * 3.0, at + dir * 10.0, Color(0.86, 0.88, 0.92), 2.0)
			ci.draw_line(at - dir * 3.0 + Vector2(-dir.y, dir.x) * 3.0, at - dir * 3.0 - Vector2(-dir.y, dir.x) * 3.0, Color(0.7, 0.55, 0.2), 2.0)
			ci.draw_line(at - dir * 3.0, at - dir * 7.0, Color(0.35, 0.2, 0.12), 2.0)
		"scabbard":
			if not spec.is_empty():
				SwordSmith.draw_sheathed(ci, spec, at - dir * 8.0, at + dir * 8.0, 0.0, false, 0.9)
				return
			ci.draw_line(at - dir * 8.0, at + dir * 8.0, Color(0.30, 0.16, 0.10), 3.0)
		"knife":
			ci.draw_line(at-dir*3.0,at+dir*5.0,Color(0.30,0.31,0.34),2.0)
			ci.draw_line(at-dir*3.0,at-dir*5.0,Color(0.14,0.10,0.08),2.0)
		"talisman":
			ci.draw_rect(Rect2(at + Vector2(-2, -4), Vector2(4, 8)), Color(0.95, 0.85, 0.3))
		"instrument":
			MusicInstruments.draw(ci, str(spec.get("inst", "dizi")), at, angle)
		_:
			ci.draw_rect(Rect2(at + Vector2(-3, -3), Vector2(6, 6)), Color(0.85, 0.82, 0.75))


## Combat and passers-by use the same ground list as the map and pickup menu.
func reachable_item(d, tile: Vector2i, uid: int):
	if d.dead or d.gone or d.asleep or d.is_down() or d.tile.distance_squared_to(tile) > 1:
		return null
	if not map.walkable(tile):
		return null
	for item in ground_at(tile):
		if item.uid == uid:
			return item
	return null


func grab_weapon(d, tile: Vector2i, uid: int) -> bool:
	var item = reachable_item(d, tile, uid)
	if item == null or hand_of(d) != null or (two_handed(item) and offhand_of(d) != null):
		return false
	if item.kind != "sword" and not item.kind in ["bucket", "broom", "hatchet", "rake", "trowel", "pruners", "hoe", "scabbard"]:
		return false
	# Ready it directly, even if the finder has an empty scabbard.
	hands[d.id] = _from(ground[tile], "", uid)
	item.erase("battle_drop")
	if ground[tile].is_empty():
		ground.erase(tile)
	_changed()
	return true


func kick_landing(tile: Vector2i, direction: Vector2i) -> Vector2i:
	var at := tile
	if direction.length_squared() != 1:
		return at
	for i in 2:
		if not map.walkable(at + direction):
			break
		at += direction
	return at


func kick_weapon(d, tile: Vector2i, uid: int, direction: Vector2i) -> bool:
	var item = reachable_item(d, tile, uid)
	var dest := kick_landing(tile, direction)
	if item == null or dest == tile or (d.tile != tile and tile - d.tile != direction):
		return false
	_from(ground[tile], "", uid)
	if ground[tile].is_empty():
		ground.erase(tile)
	if item.kind == "bucket":
		item.garden_water = 0
	item.battle_drop = true
	_to_ground(dest, item)
	_changed()
	return true
