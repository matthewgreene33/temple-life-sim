extends RefCounted
## Directional, bounded memories of what two people did to or for each other. Talk To reads them
## to decide what is worth bringing up (scripts/talk/openers.gd).
var sim
var entries := {}
var serial := 0

func _init(world) -> void:
	sim = world

func remember(a,b,kind: String,detail: String) -> void:
	var shelf: Array = entries.get_or_add(a.id,[])
	# Thanks for training together is worth a walk across the yard the first time, not every time.
	var again: bool = kind == "practice" and shelf.any(func(m): return m.other == b.id and m.kind == kind)
	serial += 1
	shelf.push_front({"id":serial,"other":b.id,"kind":kind,"detail":detail,"at":sim.total_minutes,"spoken":again})
	if shelf.size()>24:
		shelf.pop_back()

func recent(a,b) -> Dictionary:
	for m in entries.get(a.id,[]):
		if m.other == b.id and not m.spoken and sim.total_minutes - m.at < 4320:
			return m
	return {}

func wanted(a,c):
	for m in entries.get(a.id,[]):
		if m.spoken or sim.total_minutes - m.at < 30 or sim.total_minutes - m.at >= 4320:
			continue
		var b = sim.by_id.get(m.other)
		if c.can_approach(a,b) and b.tile.distance_to(a.tile)<=18 and recent(a,b).get("id",-1)==m.id:
			return b
	return null
