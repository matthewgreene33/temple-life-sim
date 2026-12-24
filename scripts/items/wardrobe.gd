extends RefCounted
## Bed chests are anchored. Gear entries move by UID. Valuables retain their
## original IDs and ownership, and use a separate one-item waist pouch.
const CAPACITY := 16
const WEAR_MINUTES := 1440.0
var sim
var stored := {}
var duty := -1
var duty_day := -1
var washed := 0

func _init(world) -> void:
	sim = world
	for d in sim.cast:
		provision(d)

func provision(d) -> void:
	if stored.has(d.id):
		return
	var g = sim.gear
	var worn: Dictionary = g.robe_on(d)
	worn.merge({"owner":d.id,"style":"robe","wear":0.0})
	stored[d.id] = []
	for style in ["robe","padded_robe"]:
		var spare: Dictionary = g.make("robe")
		spare.merge({"owner":d.id,"style":style,"wear":0.0})
		spare.name = "padded robe" if style == "padded_robe" else "robe"
		stored[d.id].append(spare)

func describe(it: Dictionary) -> String:
	if it.kind != "robe":
		return it.name
	var state := "dirty" if it.wear >= WEAR_MINUTES else "clean"
	return "%s · %s · %d in sleeves" % [it.name,state,it.pockets.size()]

func used(d) -> int:
	var count: int = sim.mode.chest_contents(d).size()
	for it in stored.get(d.id,[]):
		count += sim.gear._bulk(it) + it.get("pockets",[]).size()
	return count

func _at(d,owner) -> bool:
	return d.tile == owner.bed_tile and not d.dead and not d.gone and not d.is_down() and d.fight == null

func wear(d,uid: int) -> bool:
	if not _at(d,d):
		return false
	provision(d)
	var g = sim.gear
	var old = g.robes.get(d.id)
	var next = null
	for it in stored[d.id]:
		if it.uid == uid and it.kind == "robe":
			next = it
	if uid != -1 and next == null:
		return false
	var space: int = CAPACITY - used(d)
	if next != null:
		space += 1 + next.pockets.size()
	if old != null and space < 1 + old.pockets.size():
		return false
	if old != null:
		stored[d.id].append(old)
	g.robes.erase(d.id)
	d.clothing = "undergarments"
	if next != null:
		stored[d.id].erase(next)
		g.robes[d.id] = next
		d.clothing = next.style
	if d.get("_art") != null and d._art.has_method("refresh_clothing"):
		d._art.refresh_clothing()
	g._changed()
	return true

## Whether a clean one of this style is waiting in their chest.
func has_clean(d,style: String) -> bool:
	provision(d)
	for it in stored[d.id]:
		if it.kind == "robe" and it.style == style and it.wear < WEAR_MINUTES:
			return true
	return false

func change(d,style: String) -> bool:
	if not _at(d,d):
		return false
	provision(d)
	var current = sim.gear.robes.get(d.id)
	if current != null and current.style == style and current.wear < WEAR_MINUTES:
		return true
	for it in stored[d.id]:
		if it.kind == "robe" and it.style == style and it.wear < WEAR_MINUTES:
			return wear(d,it.uid)
	return false

func transfer(d,action: String,uid: int) -> bool:
	if not _at(d,d):
		return false
	provision(d)
	var g = sim.gear
	if action == "wear":
		return wear(d,uid)
	if action == "store" or action.begins_with("store:"):
		var slot := "hand" if action == "store" else action.trim_prefix("store:")
		var h = null
		match slot:
			"hand": h = g.hand_of(d)
			"offhand": h = g.offhand_of(d)
			"sword", "scabbard":
				var sc = g.scabbard_of(d)
				if sc != null:
					h = sc.item if slot == "scabbard" else sc.sword
			"sleeve":
				for pocket in g.sleeve_of(d):
					if pocket.uid == uid:
						h = pocket
						break
				slot = "sleeve:%d" % uid
		if h == null or h.uid != uid or h.has("valuable"):
			return false
		if h.kind == "robe" and h.get("owner",-1) != d.id:
			return false
		var cost: int = g._bulk(h) + h.get("pockets",[]).size()
		if slot == "scabbard" and g.sword_sheathed(d):
			cost += 1
		if used(d) + cost > CAPACITY:
			return false
		var removed = g._take_off(d,slot)
		if removed == null:
			return false
		# As with a gear cabinet, stored blades sit alongside their scabbard.
		if removed.get("sword") != null:
			stored[d.id].append(removed.sword)
		removed.erase("sword")
		stored[d.id].append(removed)
	else:
		for it in stored[d.id]:
			if it.uid != uid:
				continue
			if action == "empty" and it.kind == "robe":
				stored[d.id].append_array(it.pockets)
				it.pockets.clear()
			elif action == "take" and it.kind != "robe" and g.receive(d,it) != "":
				stored[d.id].erase(it)
			elif action == "collect" and _can_collect(d,it):
				g.hands[d.id] = it
				stored[d.id].erase(it)
			else:
				return false
			g._changed()
			return true
		return false
	g._changed()
	return true

func _can_collect(d,it: Dictionary) -> bool:
	return it.kind == "robe" and it.wear >= WEAR_MINUTES and it.pockets.is_empty() and sim.gear.hand_of(d) == null and sim.gear.offhand_of(d) == null and d.carrying == null

func _load(d):
	var h = sim.gear.hand_of(d)
	return h if h != null and h.kind == "robe" and h.has("owner") else null

func step(m: float) -> void:
	if duty_day != sim.day() or (duty >= 0 and (sim.by_id[duty] not in sim.cast or sim.by_id[duty].dead or sim.by_id[duty].get("controlled") == true)):
		duty_day = sim.day()
		var eligible: Array = sim.cast.filter(func(d): return d.role == "outer" and d.get("controlled") != true and not d.dead and not d.gone)
		duty = -1 if eligible.is_empty() else eligible[posmod(duty_day-1,eligible.size())].id
	for d in sim.cast:
		if not stored.has(d.id):
			provision(d)
		if sim.gear.robes.has(d.id) and not d.asleep and not d.dead:
			var r: Dictionary = sim.gear.robes[d.id]
			r.wear = minf(WEAR_MINUTES,r.wear + m * (2 if d.activity in ["train","dust","chop"] else 1))

func _job(d) -> Dictionary:
	if d.id != duty or sim.gear.hand_of(d) != null:
		return {}
	for owner in sim.cast:
		if owner.dead or owner.gone:
			continue
		for it in stored.get(owner.id,[]):
			if _can_collect(d,it):
				return {"owner":owner.id,"uid":it.uid}
	return {}

func _needs_change(d) -> bool:
	var robe = sim.gear.robes.get(d.id)
	if robe == null or robe.wear < WEAR_MINUTES:
		return false
	for spare in stored.get(d.id,[]):
		if spare.kind == "robe" and spare.wear < WEAR_MINUTES and used(d)+robe.pockets.size()-spare.pockets.size() <= CAPACITY:
			return true
	return false

func candidates(d) -> Array:
	if _load(d) != null:
		return [{"key":"laundry","score":0.91}]
	if not _job(d).is_empty():
		return [{"key":"laundry","score":0.88}]
	if _needs_change(d):
		return [{"key":"laundry","score":0.82}]
	return []

func plan(d) -> Array:
	var h = _load(d)
	if h == null:
		var job := _job(d)
		if job.is_empty():
			if _needs_change(d):
				return [{"walk":d.bed_tile,"text":"Going to change a dirty robe"},
					{"act":"look","mins":2.0,"text":"Changing robes","done":bedtime.bind(d)}]
			return []
		var owner = sim.by_id[job.owner]
		return [{"walk":owner.bed_tile,"text":"Laundry duty · collecting a dirty robe"},
			{"call":collect.bind(d,owner,job.uid)}]
	var owner = sim.by_id.get(h.owner)
	if owner == null:
		return []
	var steps := []
	if h.wear >= WEAR_MINUTES:
		steps.append_array([{"walk":sim.map.WELL_SIDE,"text":"Taking a robe to the well"},
			{"act":"wash","mins":8.0,"text":"Washing a robe at the well","done":wash.bind(d,h.uid)}])
	return steps + [{"walk":owner.bed_tile,"text":"Returning a washed robe"},
		{"act":"look","mins":1.0,"text":"Folding a robe","done":deliver.bind(d,owner,h.uid)}]

func collect(d,owner,uid: int) -> Array:
	if d.id == duty and _at(d,owner):
		for it in stored[owner.id]:
			if it.uid == uid and _can_collect(d,it):
				sim.gear.hands[d.id] = it
				stored[owner.id].erase(it)
				return plan(d)
	return []

func wash(d,uid: int) -> void:
	var h = _load(d)
	if h != null and h.uid == uid and h.wear >= WEAR_MINUTES and h.pockets.is_empty() and d.tile == sim.map.WELL_SIDE:
		h.wear = 0.0
		washed += 1
		sim.log_event("%s washes a %s at the well." % [sim.link(d),h.name],false)
		d.add_memory("Washed a robe at the well.",0.3)
		sim.gear._changed()

func deliver(d,owner,uid: int) -> void:
	var h = _load(d)
	if h == null or h.uid != uid or h.owner != owner.id or h.wear != 0 or not _at(d,owner):
		return
	if used(owner) >= CAPACITY:
		sim.gear.drop(d,"hand")
		return
	stored[owner.id].append(sim.gear._take_off(d,"hand"))
	sim.log_event("%s puts a clean %s in %s’s chest." % [sim.link(d),h.name,sim.link(owner)],false)
	sim.gear._changed()

func bedtime(d) -> void:
	if not _at(d,d):
		return
	var worn = sim.gear.robes.get(d.id)
	if worn == null or worn.wear < WEAR_MINUTES:
		return
	if change(d,worn.style) or change(d,"robe") or change(d,"padded_robe"):
		# The wearer empties their own dirty sleeves before the washer arrives.
		transfer(d,"empty",worn.uid)
		sim.log_event("%s changes into a clean %s and leaves the dirty one in the chest." % [sim.link(d),sim.gear.robes[d.id].name],false)
