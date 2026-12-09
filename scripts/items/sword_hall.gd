extends RefCounted
## The Hall of Swords at night. Famous blades stand on display (gear.gd fills the stands) and one
## Outer disciple guards them by day (progression.gd "guard"). Each night a greedy soul may try
## for a blade: a slack guard means it is gone by morning and the guard takes the blame; a
## watchful one catches the thief, and the Hall of Discipline hears of it.
##
## Its own RNG (season seed + day), so seeds without a hall, or with nobody greedy enough, play
## exactly as before.

const NIGHTLY_CHANCE := 0.12


## The stands in the hall, and the blades still on them.
static func stands(sim) -> Array:
	if sim.get("gear") == null:
		return []
	return sim.gear.containers.values().filter(func(c): return c["kind"] == "sword_stand")


static func blades_on_display(sim) -> Array:
	var out: Array = []
	for c in stands(sim):
		out.append_array(c["items"])
	return out


## Who would try: greedy, not very honest, and bold enough. Never an Elder or the Prior.
static func would_steal(d) -> bool:
	if d.get("dead") == true or d.get("controlled") == true or d.role in ["elder", "prior"]:
		return false
	return d.tv("greed") > 0.62 and d.tv("honesty") < 0.42 and d.tv("courage") > 0.35


## Call at dawn, before duties are handed out again, so last night's guard is still on the job.
static func night(sim, force := false) -> Dictionary:
	var shown := blades_on_display(sim)
	if shown.is_empty() or sim.day() < 2:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(sim.season_seed), "hall_theft", sim.day()])
	if not force and rng.randf() >= NIGHTLY_CHANCE:
		return {}
	var thieves: Array = sim.cast.filter(func(d): return would_steal(d))
	if thieves.is_empty():
		return {}
	var thief = thieves[rng.randi_range(0, thieves.size() - 1)]
	var guard = null
	for d in sim.cast:
		if d.job == "guard" and d != thief and d.get("dead") != true:
			guard = d
	# Pick the finest blade (legendary first), then try it.
	var it: Dictionary = shown[0]
	for x in shown:
		if x.get("legendary", false) and not it.get("legendary", false):
			it = x
	var name: String = str(it.get("name", "a sword"))
	var watch: float = 0.0 if guard == null else 0.25 + 0.55 * guard.tv("diligence") + 0.1 * guard.tv("courage")
	if guard != null and rng.randf() < watch:
		_caught(sim, thief, guard, name)
		return {"caught": true, "thief": thief.id, "guard": guard.id, "sword": name}
	for c in stands(sim):
		c["items"].erase(it)
	sim.gear._changed()
	sim.gear.stolen.append({"item": it, "thief": thief.id, "day": sim.day()})
	thief.add_memory("Took %s from the Hall of Swords in the dark." % name, 1.0)
	sim.log_event("%s slips into the Hall of Swords at night and takes %s from its stand." % [sim.link(thief), name], false)
	sim.log_event("[b]A blade is gone![/b] %s is missing from its stand in the Hall of Swords.%s" % [name,
		(" %s was meant to be guarding it." % sim.link(guard)) if guard != null else ""], true)
	if guard != null:
		guard.face -= 0.25
		guard.add_memory("%s was stolen from the Hall of Swords on my watch." % name, 0.9)
		for d in sim.cast:
			if d.role in ["elder", "prior"]:
				d.add_grudge(guard, 0.15, "let %s be stolen" % name)
	return {"caught": false, "thief": thief.id, "guard": guard.id if guard != null else -1, "sword": name}


static func _caught(sim, thief, guard, name: String) -> void:
	thief.face -= 0.3
	thief.add_memory("Caught reaching for %s in the Hall of Swords." % name, 1.0)
	thief.add_grudge(guard, 0.3, "caught me in the Hall of Swords")
	guard.face += 0.2
	guard.add_memory("Caught %s reaching for %s in the Hall of Swords." % [thief.short_name(), name], 1.0)
	sim.log_event("[b]Thief in the Hall of Swords![/b] %s catches %s with a hand on %s." % [sim.link(guard), sim.link(thief), name], true)
	if sim.get("word") != null:   # the guard takes it to an Elder (word.gd)
		sim.word.witness(guard, thief, "theft", "reaching for %s in the Hall of Swords" % name, guard)
