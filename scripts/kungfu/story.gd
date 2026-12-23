extends RefCounted
## What a fight leaves behind (docs/kungfu.md): the best moments become the event feed, memories,
## gossip among those who saw it, a page of the Chronicle, and now and then a grudge.
## Only real Season fighters (those with Gear bound) are touched.

const SIGHT := 8.0


## Disciples close enough to watch, who are not in the fight.
static func onlookers(sim, battle) -> Array:
	var out: Array = []
	if sim == null or sim.get("cast") == null:
		return out
	var fighters: Array = battle.fighters.filter(func(f): return f.gear != null)
	var inside := {}
	for f in fighters:
		inside[f.who.id] = true
	for d in sim.cast:
		if inside.has(d.id) or d.asleep or d.is_down() or d.gone or d.dead:
			continue
		for f in fighters:
			if d.tile.distance_to(f.who.tile) <= SIGHT and sim.map.in_view(d.tile, f.who.tile):
				out.append(d)
				break
	return out


static func tell(sim, battle) -> void:
	if battle == null or battle.flow == null or sim == null:
		return
	var flow = battle.flow
	var best: Array = flow.moments.duplicate()
	flow.moments.clear()
	var people := {}
	for f in battle.fighters:
		if f.gear != null and is_instance_valid(f.who) and not f.who.dead:
			people[f.id] = f
	if people.is_empty():
		return
	best.sort_custom(func(a, b): return a.weight > b.weight)
	var floor_w := 0.75 if battle.mode == "spar" else 0.55
	best = best.filter(func(m): return m.weight >= floor_w).slice(0, 1 if battle.mode == "spar" else 2)
	for m in best:
		var actors: Array = m.actors.filter(func(id): return people.has(id)).map(func(id): return people[id].who)
		sim.log_event("They will be telling this one for a while: %s" % m.text, true)
		for d in actors:
			d.add_memory(m.text, clampf(m.weight, 0.4, 0.9))
		if sim.chronicle != null and battle.mode != "spar":
			sim.chronicle.record("kungfu", 0.45 + m.weight * 0.35, actors, {"text": m.text})
		if not actors.is_empty():
			_gossip(sim, flow.watchers, actors, m)
	_grudges(sim, battle, people)


static func _gossip(sim, watchers: Array, actors: Array, m: Dictionary) -> void:
	var about = actors[0]
	var key := "kungfu:%d:%d" % [about.id, hash(m.text)]
	for w in watchers:
		if w.mind == null or w in actors or w.mind.beliefs.has(key):
			continue
		w.add_memory("Saw it myself: %s" % m.text, 0.35)
		w.mind.beliefs[key] = {"key": key, "kind": "rumour", "about": about.id,
			"partner": actors[1].id if actors.size() > 1 else -1, "action": "", "level": 0, "truth": true, "secret": false,
			"juicy": clampf(m.weight, 0.3, 1.0), "valence": 0.2, "source": "saw it", "day": sim.day(),
			"text": "there was a fight, and " + str(m.text).trim_suffix(".")}


static func _grudges(sim, battle, people: Dictionary) -> void:
	var crowd: int = battle.flow.watchers.size()
	for f in people.values():
		var d = f.who
		for g in people.values():
			if g.side == f.side:
				continue
			var e = g.who
			if g.dirty > 0 and battle.mode != "hunt":
				d.add_grudge(e, minf(0.2, 0.07 * g.dirty), "fought dirty")
				e.face -= 0.04 * g.dirty
				if crowd > 0:
					sim.log_event("The onlookers did not care for how %s fought." % sim.link(e), false)
			# Your own school's move, copied by eye and used against you.
			var theft = g.last_tech
			if theft != null and theft.get("copied", false) and int(theft.get("by", -1)) == d.id:
				d.add_grudge(e, 0.25, "stole %s, which I made myself" % theft.name)
				sim.log_event("%s made %s. Now it has come back, in the hands of %s." % [sim.link(d), theft.name, sim.link(e)], true)
			elif theft != null and theft.get("copied", false) and str(theft.get("school", "-")) == f.style_name:
				d.add_grudge(e, 0.18, "stole %s from our school" % theft.name)
				sim.log_event("%s recognised %s. %s never taught it to %s." % [sim.link(d), theft.name, f.school, sim.link(e)], true)
