extends RefCounted
## The parts of the years before a Season that the live game's own rules decide. history_sim.gd
## picks who and when; fire, smoke, carrying people out, sickness and nursing happen here by the
## same code the Season runs, without walking or drawing. Nothing here chooses an outcome.
##
## The temple itself is left as it was: fires burn on a scratch copy that breaks no walls, and
## whatever the rules touched (cots, medicine, the feed) is put back when the history is done.

const EnvSim = preload("res://scripts/env/environment_sim.gd")
const Disciple = preload("res://scripts/disciple.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")
const Combat = preload("res://scripts/combat.gd")
const Learning = preload("res://scripts/kungfu/learning.gd")

const FIRE_SLICES := 24        # five game minutes each
const SICK_SLICES := 80        # six game hours each: twenty days
const BUCKET := 0.5
const LESSONS := 12             # as many as it takes, up to this, to learn one technique

var sim
var rng := RandomNumberGenerator.new()
var made: Array = []           # bodies made for people who are not in the Season
var _kept := {}


func _init(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value
	sim.before_season = true
	var med = _medicine()
	if med != null:
		for key in ["illness", "stock", "immune", "wet", "last_care", "skill", "ward_until"]:
			if med.get(key) != null:
				_kept[key] = med.get(key).duplicate(true)
		for key in ["outbreaks", "plague_cases_total", "quarantine"]:
			_kept[key] = med.get(key)
	if sim.outdoors != null:
		_kept["cots"] = sim.outdoors.cot_occ.duplicate()
	_kept["notices"] = sim.notices.size()
	_kept["notices_version"] = sim.notices_version
	_kept["events"] = sim.events_today.size()
	if sim.law != null:
		_kept["law_stats"] = sim.law.stats.duplicate()
		_kept["crime_stats"] = sim.crime.stats.duplicate()
	_kept["schemes"] = {}
	for d in sim.cast:
		_kept.schemes[d] = d.scheme.duplicate(true)


func _medicine():
	return sim.outdoors.medicine if sim.outdoors != null else null


## A person who will be gone by the time the Season starts, as real as anyone else. They are not
## in the temple's cast and nothing draws them.
func body(number: int, surname: String, given: String, age: int):
	var d = Disciple.new()
	d.sim = sim
	d.map = sim.map
	d.id = 1000 + number
	d.rng = rng
	d.surname = surname
	d.given_name = given
	d.age = clampi(age, 14, 60)
	d.role = "outer"
	d.rank = "Inner disciple" if age >= 22 else "Outer disciple"
	d.honorific = "Brother" if rng.randf() < 0.5 else "Sister"
	for t in CastGenerator.TRAITS:
		d.traits[t] = rng.randf()
	d.fighting = clampf(rng.randf_range(0.1, 0.55) + d.traits["courage"] * 0.1, 0.0, 1.0)
	d.style = Combat.make_style(rng, d.traits)
	d.signature = Combat.make_signature(rng, d.style)
	made.append(d)
	return d


## A fire in the kitchens with these people about. Burns and smoke are the live environment's;
## whoever can still stand throws water, and carries anyone who cannot to the Medicine Hall.
## Returns {hurt: [body], down: [body], dead: [body], carried: [[carrier, patient]]}.
func fire(people: Array) -> Dictionary:
	var out := {"hurt": [], "down": [], "dead": [], "carried": []}
	var floor_tiles: Array = _room_tiles("kitchen")
	if floor_tiles.is_empty() or people.is_empty():
		return out
	var env = EnvSim.new()
	env.scratch = true
	env.setup(sim.map, null, rng.randi())
	var start: Vector2i = floor_tiles[rng.randi_range(0, floor_tiles.size() - 1)]
	env.ignite(start, "a cooking fire", true)
	for d in people:
		d.tile = floor_tiles[rng.randi_range(0, floor_tiles.size() - 1)]
	for slice in FIRE_SLICES:
		env.step(5.0, people.filter(func(d): return not d.dead))
		for d in people:
			if d.dead or d.is_down():
				continue
			var burning: Array = env.burning_tiles()
			if not burning.is_empty():
				env.douse(burning[rng.randi_range(0, burning.size() - 1)], BUCKET)
		if env.burning_tiles().is_empty():
			break
	for d in people:
		if d.dead:
			out.dead.append(d)
		elif d.is_down():
			out.down.append(d)
		elif d.health() < 0.85:
			out.hurt.append(d)
	env.free()
	var able: Array = people.filter(func(d): return not d.dead and not d.is_down())
	for patient in out.down:
		if able.is_empty():
			break
		var carrier = able[rng.randi_range(0, able.size() - 1)]
		if _carry(carrier, patient):
			out.carried.append([carrier, patient])
	return out


## The live carry: take hold, walk to a free cot, lay them down.
func _carry(carrier, patient) -> bool:
	var out = sim.outdoors
	if out == null:
		return false
	out.cot_occ.clear()
	carrier.tile = patient.tile
	if not out.start_rescue(carrier, patient):
		return false
	carrier.tile = out.cot_occ.find_key(patient.id)
	out._finish_rescue(carrier, carrier.tile)
	var laid: bool = patient.tile in out.cots
	for d in [carrier, patient]:
		d.plan.clear()
		d.path.clear()
	return laid


## The Weeping Cough goes through the temple: the live sickness, nursed day by day. Those still
## here in the Season are nursed without a break. Returns {sick: [body], dead: [body]}.
func fever(people: Array, carriers: int) -> Dictionary:
	var out := {"sick": [], "dead": []}
	var med = _medicine()
	if med == null or people.is_empty():
		return out
	med.illness.clear()
	med.immune.clear()
	var first: Array = people.duplicate()
	for i in mini(carriers, first.size()):
		var d = first.pop_at(rng.randi_range(0, first.size() - 1))
		med.catch(d, "plague", "from the valley")
		out.sick.append(d)
	var doctor = null
	for d in people:
		if doctor == null or float(med.skill.get(d.id, 0.2)) > float(med.skill.get(doctor.id, 0.2)):
			doctor = d
	for slice in SICK_SLICES:
		for d in out.sick:
			if d.dead or not med.illness.has(d.id):
				continue
			if slice % 4 == 0:
				if sim.by_id.get(d.id) == d:
					med.illness[d.id]["treated_until"] = sim.total_minutes + 1.0
				elif doctor != d and not doctor.dead and rng.randf() < 0.5:
					med.treat(doctor, d)
				else:
					med.illness[d.id]["treated_until"] = 0.0
			med._progress(d, 360.0)
		if med.illness.is_empty():
			break
	out.dead = out.sick.filter(func(d): return d.dead)
	med.illness.clear()
	return out


## A theft from a chest by the live rules: who was there to see it, whether they caught the thief
## in the act, and what the Hall of Discipline did. Returns {} when there was nothing to take,
## else {item, caught, seen_by: body or null, sentence: ""}.
func theft(thief, victim, others: Array) -> Dictionary:
	if sim.crime == null or sim.law == null or sim.item_world == null or thief.carrying != null:
		return {}
	var room: Array = _room_tiles(victim.dorm)
	if room.is_empty():
		return {}
	sim.law.register(thief)
	var back := {}             # those not about then, the player among them
	for d in sim.cast:
		if d == thief:
			continue
		if d in others:
			# Most are elsewhere; now and then somebody is in the dormitory.
			d.tile = room[rng.randi_range(0, room.size() - 1)] if rng.randf() < 0.3 else sim.map.GATE_INSIDE
			d.asleep = false
		else:
			back[d] = d.tile
			d.tile = sim.map.GATE_INSIDE   # not here yet: nothing to see
	thief.tile = victim.bed_tile
	thief.asleep = false
	thief.scheme = {"method": "empty_room", "target": victim.id}
	var before: int = sim.crime.thefts.size()
	var faults: int = sim.law.ledger[thief.id].history.size()
	sim.crime.do_theft(thief, victim)
	for d in back:
		d.tile = back[d]
	if sim.crime.thefts.size() == before:
		return {}
	var rec: Dictionary = sim.crime.thefts[-1]
	var out := {"item": str(rec.item.name), "caught": rec.resolved, "seen_by": null, "sentence": ""}
	for d in others:
		if d != thief and d.beliefs.has("theft:%d" % rec.item.id):
			out.seen_by = d
	if not out.caught and out.seen_by != null:
		sim.law.punish_offence(thief, "serious", "taking %s's %s" % [victim.short_name(), out.item])
	if sim.law.ledger[thief.id].history.size() > faults:
		out.sentence = _sentence_of(thief)
	if thief.carrying != null:
		# Never handed back: it stays in the thief's own chest, and everyone gave up long ago.
		sim.item_world.move(thief.carrying.item_id, sim.item_world.chest_of(thief.id), thief.id, "stash")
		thief.carrying = null
	rec.resolved = true
	rec.discovered = true
	for d in others:
		d.beliefs.erase("theft:%d" % rec.item.id)
	sim.law.sentences.erase(thief.id)      # served, long before the Season
	sim.law.ledger[thief.id].status = "clean"
	return out


## The words of the punishment the Hall handed down last.
func _sentence_of(d) -> String:
	var given: Array = sim.law.sentences.get(d.id, [])
	return str(given[-1].text) if not given.is_empty() else "a reprimand before the Hall"


## Lessons by the live teaching rules until one technique is learned. Returns its name, or "".
func teach(teacher, student) -> String:
	var known: int = student.kungfu_learned.size()
	for i in LESSONS:
		for id in student.kungfu_half:
			student.kungfu_half[id].day = -1    # another day
		var lesson: Dictionary = Learning.meant(sim, teacher, student, "")
		if lesson.is_empty():
			break
		if Learning.lesson(sim, teacher, student, lesson.id):
			break
	return str(student.kungfu_learned[-1].name) if student.kungfu_learned.size() > known else ""


func _room_tiles(room: String) -> Array:
	var out: Array = []
	for i in sim.map.room_ids.size():
		if sim.map.room_ids[i] == room:
			var t := Vector2i(i % sim.map.W, i / sim.map.W)
			if sim.map.walkable(t):
				out.append(t)
	return out


## Puts the temple back and lets the extra bodies go.
func done() -> void:
	var med = _medicine()
	if med != null:
		for key in ["illness", "stock", "immune", "wet", "last_care", "skill", "ward_until", "outbreaks", "plague_cases_total", "quarantine"]:
			if _kept.has(key):
				med.set(key, _kept[key])
	if _kept.has("cots"):
		sim.outdoors.cot_occ = _kept["cots"]
		sim.outdoors.care_requests.clear()
	sim.notices.resize(_kept.notices)
	sim.notices_version = _kept.notices_version
	sim.events_today.resize(_kept.events)
	if sim.law != null:
		sim.law.stats = _kept.law_stats
		sim.crime.stats = _kept.crime_stats
	for d in _kept.schemes:
		d.scheme = _kept.schemes[d]
	for d in made:
		if sim.law != null:
			sim.law.ledger.erase(d.id)
		d.free()
	made.clear()
	sim.before_season = false
