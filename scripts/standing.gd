extends RefCounted
## Standing: what a person's face and secrets lead to, day by day ("So what?" links).
##
##   * Face matters. It drifts back toward nothing over days, but while it is low it weighs on mood,
##     and the proud try to win it back with a duel against whoever they blame. High face catches
##     the Elders' eye (a little merit).
##   * Secret societies can be found out. An Elder who hears of one breaks it up, and a strict
##     Elder docks the members' merit.
##   * Gambling can be caught (caught_gambling, called by the dice in letters.gd and mind_system.gd).
##
## main.gd makes one, calls new_day() each morning, and other systems call caught_gambling().

var sim
var rng := RandomNumberGenerator.new()


func setup(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value


func new_day() -> void:
	if sim.day() <= 1:
		return
	_face_daily()
	_societies_daily()


# ---------------------------------------------------------------- face

func _face_daily() -> void:
	for d in sim.cast:
		if d.gone or d.is_down():
			continue
		d.face = move_toward(d.face, 0.0, 0.05)
		if d.face <= -0.4:
			d.mood = maxf(-1.0, d.mood - 0.1)
			if d.tv("pride") > 0.6 and d.tv("courage") > 0.4 and sim.combat.beast == null:
				var target = _blamed(d)
				if target != null and rng.randf() < 0.5:
					d.add_memory("Everyone has seen me humiliated. I will win my face back from %s." % target.short_name(), 0.7)
					sim.log_event("%s has lost too much face to bear it, and marches off to find %s." % [sim.link(d), sim.link(target)], true)
					sim.combat.issue_challenge(d, target)
		elif d.face >= 0.6 and d.role == "outer" and rng.randf() < 0.5:
			d.merit += 0.3
			d.add_memory("The Elders nod to me in the corridor now.", 0.3)


## The person they hold the biggest grudge against, who has not been challenged yet.
func _blamed(d):
	var best = null
	var best_g := 0.25
	for o in sim.cast:
		if o == d or o.gone or o.is_down() or o.role == "prior" or d.challenged.has(o.id):
			continue
		var g: float = float(d.rel_to(o.id)["grudge"])
		if g > best_g:
			best_g = g
			best = o
	return best


# ---------------------------------------------------------------- secret societies

func _societies_daily() -> void:
	for d in sim.cast:
		if d.mind == null or d.mind.society.is_empty():
			continue
		var members: Array = d.mind.society.get("members", [])
		if members.size() < 2:
			continue
		# The bigger it gets, the more likely someone talks.
		if rng.randf() > 0.04 * float(members.size()):
			continue
		var elder = _an_elder()
		if elder == null:
			return
		var strict: float = sim.elders.strictness(elder) if sim.get("elders") != null else 0.5
		var everyone: Array = [d]
		for id in members:
			if sim.by_id.has(id):
				everyone.append(sim.by_id[id])
		var names: Array = []
		for p in everyone:
			names.append(sim.link(p))
			p.face -= 0.15
			if strict >= 0.45:
				p.merit = maxf(0.0, p.merit - (2.0 if p == d else 1.0))
			if p != d and p.mind != null:
				p.mind.member_of = -1
			p.add_memory("%s found out about the Society of the %s." % [elder.short_name(), d.mind.society["name"]], 0.6)
		var how := "docks everyone's merit and" if strict >= 0.45 else "sighs, and"
		sim.log_event("[b]%s discovers the secret Society of the %s[/b] (%s), %s breaks it up." % [sim.link(elder), d.mind.society["name"], ", ".join(PackedStringArray(names)), how], true)
		d.mind.society = {}
		return   # one scandal a day is plenty


func _an_elder():
	var pool: Array = sim.cast.filter(func(o): return (o.role == "elder" or o.role == "prior") and not o.gone and not o.is_down())
	if pool.is_empty():
		return null
	return pool[rng.randi_range(0, pool.size() - 1)]


# ---------------------------------------------------------------- gambling

## Dice behind the Woodshed break the precepts. Sometimes someone is watching.
func caught_gambling(players: Array) -> bool:
	if rng.randf() > 0.2:
		return false
	var elder = _an_elder()
	if elder == null:
		return false
	var names: Array = []
	for p in players:
		if p == null or p == elder:
			continue
		names.append(sim.link(p))
		p.merit = maxf(0.0, p.merit - 1.0)
		p.face -= 0.1
		p.mood = maxf(-1.0, p.mood - 0.15)
		p.add_memory("%s caught me at dice behind the Woodshed." % elder.short_name(), 0.5)
		if p.tv("pride") > 0.6:
			p.add_grudge(elder, 0.1, "caught me gambling")
	if names.is_empty():
		return false
	sim.log_event("%s catches %s at dice behind the Woodshed. The dice go in the stove; the merit goes with them." % [sim.link(elder), " and ".join(PackedStringArray(names))], true)
	return true
