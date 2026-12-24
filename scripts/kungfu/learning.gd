extends RefCounted
## How techniques pass from one person to another, and how new ones are made (docs/kungfu.md).
##
## Everybody uses the same doors. A lesson is asked for, offered, traded or bought through Talk To,
## and it takes real minutes in the yard. A new technique is put together from pieces its maker
## already knows from other techniques. Whoever makes or is taught a technique knows its flaw.

const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")

const LESSON_MINS := 30.0
const MAKE_MINS := 60.0
## How many ordinary lessons each tier is worth.
const WEIGHT := [1.0, 1.0, 1.5, 2.5, 4.0]
const PRACTICE := 0.006         # progress on a half-learned technique per minute of training alone
const MADE_LIMIT := 2           # disciples who are not the player stop at this many inventions
const SIGHT := 6.0
const PIECES := ["stance", "step", "strike", "qi"]
const LISTS := {"stance": "stances", "step": "steps", "strike": "strikes", "qi": "qi"}


# ---------------------------------------------------------------- who knows what

## Every technique this person knows, whether or not they have room to bring it to a fight.
static func knows(sim, d) -> Array:
	return Tech.all_known(int(sim.season_seed), _style(d), int(d.id), int(d.realm), d.kungfu_learned + d.kungfu_stolen)


## The ones they would bring to a fight today.
static func carried(sim, d) -> Array:
	return Tech.known_by(int(sim.season_seed), _style(d), int(d.id), int(d.realm), float(d.skills.get("scripture", 0.3)),
		d.kungfu_learned + d.kungfu_stolen, d.kungfu_carry)


## The player's own choice of what to bring, from now on: nothing is swapped in behind their back.
static func settle(sim, d) -> void:
	if d.kungfu_carry.has(Tech.PICKED[0]) and d.kungfu_carry.has(Tech.PICKED[1]):
		return
	d.kungfu_carry = carried(sim, d).map(func(t): return t.id) + Tech.PICKED


## Take a technique into the set for its kind. False when there is no place left.
static func equip(sim, d, id: String, instead := "") -> bool:
	var t := find(sim, d, id)
	settle(sim, d)
	if t.is_empty() or d.kungfu_carry.has(id):
		return false
	var set_now: Array = carried(sim, d).filter(func(x): return x.blade == t.blade).map(func(x): return x.id)
	if set_now.has(instead):
		d.kungfu_carry.erase(instead)
	elif set_now.size() >= Tech.room(float(d.skills.get("scripture", 0.3))):
		return false
	d.kungfu_carry.append(id)
	return true


static func unequip(sim, d, id: String) -> void:
	settle(sim, d)
	d.kungfu_carry.erase(id)


static func find(sim, d, id: String) -> Dictionary:
	for t in knows(sim, d):
		if t.id == id:
			return t
	return {}


static func _style(d) -> Dictionary:
	return d.style if not d.style.is_empty() else {"name": "Temple Boxing", "family": "fist"}


# ---------------------------------------------------------------- lessons

## What one could teach the other, best first.
static func teachable(sim, teacher, student) -> Array:
	var has := {}
	for t in knows(sim, student):
		has[t.id] = true
	var out := knows(sim, teacher).filter(func(t): return not has.has(t.id) and can_teach(sim, teacher, student, t))
	out.sort_custom(func(a, b): return [int(a.tier), a.id] > [int(b.tier), b.id])
	return out


static func can_teach(sim, teacher, student, t: Dictionary) -> bool:
	return why_not(sim, teacher, student, t) == ""


## Why this can't be taught to them today, or "".
static func why_not(sim, teacher, student, t: Dictionary) -> String:
	if Tech.need_realm(t) > student.realm:
		return "%s has not reached %s" % [student.short_name(), sim.cultivation.REALMS[Tech.need_realm(t)]["name"]]
	# A Heaven technique goes to one heir at a time.
	if int(t.tier) == 4 and teacher.kungfu_heir >= 0 and teacher.kungfu_heir != student.id:
		var heir = sim.by_id.get(teacher.kungfu_heir)
		if heir != null and not heir.dead and not heir.gone:
			return "a Heaven technique goes to one heir, and that is %s" % heir.short_name()
	if int(student.kungfu_half.get(t.id, {}).get("day", -1)) == sim.day():
		return "one lesson in it a day is enough"
	return ""


## What you know that you can't teach them today, and why, in one line. "" when there is nothing to explain.
static func not_offered(sim, teacher, student) -> String:
	var has := {}
	for t in knows(sim, student):
		has[t.id] = true
	var why := {}
	var shared := 0
	for t in knows(sim, teacher):
		var no := why_not(sim, teacher, student, t)
		if has.has(t.id):
			shared += 1
		elif no != "":
			why[no] = why.get(no, []) + [t.name]
	var out: Array = why.keys().map(func(no): return "%s: %s." % [", ".join(PackedStringArray(why[no])), no])
	var line: String = "" if out.is_empty() else "Not today: " + " ".join(PackedStringArray(out)) + " "
	if shared > 0:
		line += "%s already knows %d of yours." % [student.short_name(), shared]
	return line.strip_edges()


## The technique a request means. "" is "whatever you think I am ready for".
static func meant(sim, teacher, student, id: String) -> Dictionary:
	var list := teachable(sim, teacher, student)
	for t in list:
		if t.id == id or (id == "" and student.kungfu_half.has(t.id)):
			return t
	if id != "" or list.is_empty():
		return {}
	# Nobody opens with the family treasure: the simplest one they lack.
	return list.back()


## The ones `asker` has reason to know about: their own school's, what they have watched,
## the Yellow ones everybody knows of, and anything a friend or an Elder can do.
static func heard_of(sim, teacher, asker) -> Array:
	var open: bool = float(teacher.rel_to(asker.id).affection) > 0.35 \
		or (sim.cultivation != null and sim.cultivation.is_teacher(teacher))
	return teachable(sim, teacher, asker).filter(func(t):
		return open or int(t.tier) == 1 or asker.kungfu_seen.has(t.id) or asker.kungfu_half.has(t.id) or str(t.get("school", "")) == str(asker.style.get("name", "")))


## How much it goes against the grain to teach this, 0 to 1 or so.
static func price(sim, teacher, student, t: Dictionary) -> float:
	var c: float = [0.12, 0.12, 0.3, 0.6, 0.95][clampi(int(t.tier), 0, 4)] - 0.12 * teacher.tv("kindness")
	var school := str(t.get("school", ""))
	if school == str(student.style.get("name", "")):
		c -= 0.15
	elif school == str(teacher.style.get("name", "")):
		c += 0.2 * teacher.tv("loyalty")        # it was not theirs alone to give away
	if int(t.get("by", -1)) == teacher.id:
		c += 0.2 * teacher.tv("pride")
	if sim.cultivation != null and sim.cultivation.is_teacher(teacher):
		c -= 0.12
	if sim.lineage != null and sim.lineage.disciple_of(teacher) == student:
		c -= 0.5
	if student.kungfu_half.has(t.id):
		c -= 0.1
	return maxf(0.05, c)


## Both of them take their places. False when one of them can't just now.
static func begin(sim, teacher, student, id: String) -> bool:
	var t := meant(sim, teacher, student, id)
	if t.is_empty():
		return false
	for d in [teacher, student]:
		if d.fight != null or d.is_down() or d.asleep or d.dead or d.gone:
			return false
	if teacher.tile.distance_to(student.tile) > 4.0:
		return false
	for pair in [[student, teacher, LESSON_MINS + 1.0, "Learning %s from %s", Callable()],
			[teacher, student, LESSON_MINS, "Teaching %s to %s", _finish.bind(sim, teacher, student, t.id)]]:
		var d = pair[0]
		d._abort()
		d.goal_key = "kungfu:lesson"
		d.hold_until = sim.total_minutes + float(pair[2])      # they are giving it this half hour
		d.plan = [{"act": "train", "mins": pair[2], "text": pair[3] % [t.name, pair[1].short_name()], "face": pair[1].tile, "face_who": pair[1], "done": pair[4]}]
		d._next_step()
	sim.log_event("%s begins to show %s %s." % [sim.link(teacher), sim.link(student), _title(t)], false)
	return true


static func _finish(sim, teacher, student, id: String) -> void:
	if student.dead or student.gone or student.is_down() or student.fight != null or teacher.tile.distance_to(student.tile) > 5.0:
		return
	lesson(sim, teacher, student, id)


## One lesson. True when the student now has the technique.
static func lesson(sim, teacher, student, id: String) -> bool:
	var t := meant(sim, teacher, student, id)
	if t.is_empty():
		return false
	var mind: float = 0.5 + 0.7 * float(student.skills.get("scripture", 0.3)) + 0.3 * student.tv("curiosity")
	var half: Dictionary = student.kungfu_half.get_or_add(t.id, {"p": 0.0, "tech": t.duplicate(true), "from": teacher.id})
	half.day = sim.day()
	half.p = float(half.p) + 0.65 * mind / WEIGHT[int(t.tier)]
	if int(t.tier) == 4:
		teacher.kungfu_heir = student.id
	student.add_affection(teacher, 0.05)
	var r: Dictionary = student.rel_to(teacher.id)
	r.respect = float(r.respect) + 0.05
	_overlooked(sim, teacher, student, t)
	if float(half.p) >= 1.0:
		_got_it(sim, student, t.id)
		return true
	sim.log_event("%s has part of %s now. (%d%%)" % [sim.link(student), _title(t), int(float(half.p) * 100.0)], false)
	_tell_player(sim, student, "You have part of %s: %d%%. Train to practise it, or ask for another lesson tomorrow." % [t.name, int(float(half.p) * 100.0)])
	return false


static func _got_it(sim, d, id: String) -> void:
	var half: Dictionary = d.kungfu_half[id]
	d.kungfu_half.erase(id)
	var t: Dictionary = half.tech
	t.from = int(half.from)
	var mine: bool = _is_player(sim, d)
	if mine:
		settle(sim, d)
	d.kungfu_stolen = d.kungfu_stolen.filter(func(x): return x.id != id)      # the real one replaces the copy
	d.kungfu_learned.append(t)
	var brought: String = _brought(sim, d, id) if mine else ""
	d.kungfu_flaws[id] = true
	var teacher = sim.by_id.get(int(half.from))
	if teacher != null:
		d.add_memory("%s taught me %s." % [teacher.short_name(), t.name], 0.5 + 0.12 * int(t.tier))
		d.add_affection(teacher, 0.08)
	var flaw: String = Data.row("flaws", t.flaw).text
	sim.log_event("%s has learned %s." % [sim.link(d), _title(t)], true)
	_tell_player(sim, d, "You have learned %s. Its flaw: %s. %s" % [t.name, flaw, brought])
	if d.mind != null:
		d.mind.feel("pride", 0.3)


## Training alone works through whatever was half learned (cultivation.gd on_activity).
static func practise(sim, d, minutes: float) -> void:
	if d.kungfu_half.is_empty():
		return
	var best := ""
	for id in d.kungfu_half:
		if best == "" or float(d.kungfu_half[id].p) > float(d.kungfu_half[best].p):
			best = id
	var half: Dictionary = d.kungfu_half[best]
	half.p = float(half.p) + PRACTICE * minutes / WEIGHT[int(half.tech.tier)]
	if float(half.p) >= 1.0:
		_got_it(sim, d, best)


## Anyone standing near sees a lesson. That is one way techniques get stolen, and one way envy starts.
static func _overlooked(sim, teacher, student, t: Dictionary) -> void:
	var outsider: bool = str(t.get("school", "")) == str(teacher.style.get("name", "")) and str(student.style.get("name", "")) != str(teacher.style.get("name", ""))
	for o in sim.cast:
		if o == teacher or o == student or o.asleep or o.is_down() or o.gone or o.dead or o.fight != null:
			continue
		if o.tile.distance_to(teacher.tile) > SIGHT or not sim.map.in_view(o.tile, teacher.tile):
			continue
		o.kungfu_seen[t.id] = int(o.kungfu_seen.get(t.id, 0)) + 2
		if outsider and int(t.tier) >= 2 and str(o.style.get("name", "")) == str(teacher.style.get("name", "")):
			o.add_grudge(teacher, 0.05 * int(t.tier), "gave our school's %s to an outsider" % t.name)
			sim.log_event("%s sees %s giving %s to somebody outside the school." % [sim.link(o), sim.link(teacher), _title(t)], true)
		elif int(t.tier) >= 3 and (o.tv("pride") + o.tv("ambition")) * 0.5 > 0.45 and not o.kungfu_learned.any(func(x): return x.id == t.id):
			o.add_grudge(student, 0.08, "was shown %s, and I was not" % t.name)
			if o.mind != null:
				o.mind.feel("envy", 0.35)


# ---------------------------------------------------------------- making one

## The pieces somebody has mastered: those of every technique they know. {stance: [ids], step: ...}
static func mastered(sim, d) -> Dictionary:
	var out := {"stance": [], "step": [], "strike": [], "qi": ["none"]}
	for t in knows(sim, d):
		for k in PIECES:
			if not out[k].has(t[k]):
				out[k].append(t[k])
	for k in PIECES:       # always in the order of the tables
		out[k] = Data.rows(LISTS[k]).map(func(r): return r.id).filter(func(id): return out[k].has(id))
	return out


## Every technique gives something away. These are the ways this one could.
static func flaws_for(p: Dictionary) -> Array:
	var out: Array = []
	for k in ["stance", "step", "strike"]:
		for f in Data.row(LISTS[k], str(p.get(k, ""))).get("leans", []):
			if not out.has(f):
				out.append(f)
	return out


## Put the pieces together, before anyone knows how good it is.
static func draft(p: Dictionary, title := "") -> Dictionary:
	var grade := int(Data.row("flaws", p.flaw).grade)
	if float(Data.row("strikes", p.strike).dmg) >= 1.25 and grade < 2:
		grade += 1       # the harder it hits, the more it gives away
	var t: Dictionary = Tech.build(p.stance, p.step, p.strike, p.qi, p.flaw, grade, absi(hash([p.stance, p.step, p.strike])))
	var clean := title.replace("[", "").replace("]", "").replace("\n", " ").strip_edges().left(40)
	if clean != "":
		t.name = clean
	return t


## Why this can't be made, or "".
static func problem(sim, d, p: Dictionary) -> String:
	if int(d.kungfu_made_day) == sim.day():
		return "You have already made a technique today. Sleep on it."
	var have := mastered(sim, d)
	for k in PIECES:
		if not str(p.get(k, "")) in have[k]:
			return "You have not mastered that %s." % k
	if not str(p.get("flaw", "")) in flaws_for(p):
		return "Choose what it gives away. Every technique gives something away."
	var id: String = draft(p).id
	for t in knows(sim, d):
		if t.id == id:
			return "That is %s. You know it already." % t.name
	for t in Tech.pool(int(sim.season_seed), _style(d)).techs:
		if t.id == id:
			return "Your school made that long ago. They call it %s." % t.name
	return ""


## Make it. How good it turns out depends on the maker's learning, imagination and realm, and on
## luck; a secret is shaped by the moment it was found in. {} when it can't be made.
static func invent(sim, d, p: Dictionary, title := "") -> Dictionary:
	if problem(sim, d, p) != "":
		return {}
	var t := draft(p, title)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(sim.season_seed), int(d.id), sim.day(), t.id])
	var here := moments_here(sim, d)
	var spark: float = 0.55 * rng.randf() + 0.22 * float(d.skills.get("scripture", 0.3)) + 0.22 * d.tv("imagination") + 0.08 * d.realm \
		+ (0.06 if not here.is_empty() else 0.0)
	var tier := 1
	for row in Data.rows("tiers"):
		if spark >= [0.0, 0.45, 0.72, 0.95][int(row.n) - 1] and d.realm >= int(row.realm):
			tier = int(row.n)
	Tech.refine(rng, t, tier)
	if not t.secrets.is_empty() and not here.is_empty():
		t.secrets[0].when = here[rng.randi_range(0, here.size() - 1)]
	t.school = "the hand of %s" % d.short_name()
	t.by = d.id
	d.kungfu_made_day = sim.day()
	if _is_player(sim, d):
		settle(sim, d)
	d.kungfu_learned.append(t)
	var brought: String = _brought(sim, d, t.id) if _is_player(sim, d) else ""
	d.kungfu_flaws[t.id] = true
	if d.mind != null:
		d.mind.techniques.append(t.name)
		d.mind.feel("pride", 0.2 + 0.1 * tier)
	d.fame += 0.02 * tier * tier
	var where: String = "" if t.secrets.is_empty() or here.is_empty() else ", found %s" % str(Data.row("moments", t.secrets[0].when).get("told", Data.row("moments", t.secrets[0].when).text))
	d.add_memory("I made %s with my own hands%s." % [t.name, where], 0.55 + 0.1 * tier)
	sim.log_event("%s has made a new technique: %s%s." % [sim.link(d), _title(t), where], true)
	if tier >= 3 and sim.chronicle != null:
		sim.chronicle.record("kungfu", 0.4 + 0.12 * tier, [d], {"text": "%s made a technique nobody had seen before: %s%s." % [d.short_name(), t.name, where]})
	_tell_player(sim, d, "You have made %s. Quality: %s. %s %s" % [t.name, Tech.tier_of(t).name, brought, Tech.describe(t)])
	return t


## Someone who is not the player tries to make one from what they know. {} when nothing comes.
static func dream_up(sim, d) -> Dictionary:
	if d.kungfu_learned.filter(func(t): return int(t.get("by", -1)) == d.id).size() >= MADE_LIMIT:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(sim.season_seed), "dream", int(d.id), sim.day()])
	var have := mastered(sim, d)
	for attempt in 8:
		var p := {}
		for k in PIECES:
			if have[k].is_empty():
				return {}
			p[k] = have[k][rng.randi_range(0, have[k].size() - 1)]
		var flaws := flaws_for(p)
		p.flaw = flaws[rng.randi_range(0, flaws.size() - 1)]
		var t := invent(sim, d, p)
		if not t.is_empty():
			return t
	return {}


## Which moments (pieces.json) are true for somebody at work in the yard right now.
static func moments_here(sim, d) -> Array:
	var spot := Vector2(d.tile)
	var arena = Arena.of_map(sim, spot)
	var sky: Dictionary = arena.sky(spot)
	var out: Array = ["rain", "night", "snow", "low_sun"].filter(func(k): return sky.has(k))
	if d.health() < 0.5:
		out.append("wounded")
	if arena.nearest(spot, Arena.WATER, 2.5) != null:
		out.append("water")
	var near: int = sim.cast.filter(func(o): return o != d and not o.gone and not o.dead and not o.asleep and o.tile.distance_to(d.tile) <= SIGHT).size()
	if near >= 5:
		out.append("crowd")
	return out


# ---------------------------------------------------------------- words

static func _title(t: Dictionary) -> String:
	return "[b][color=%s]%s[/color][/b]" % [Tech.tier_of(t).colour, t.name]


static func _is_player(sim, d) -> bool:
	return sim.mode != null and not sim.mode.watch and sim.mode.player == d


## A new technique takes an empty place, and never pushes another one out.
static func _brought(sim, d, id: String) -> String:
	return "It is equipped." if d.kungfu_carry.has(id) or equip(sim, d, id) else "Your places are full, so it is not equipped. Press U to choose what it replaces."


static func _tell_player(sim, d, text: String) -> void:
	if _is_player(sim, d):
		sim.mode._toast(text, 9.0)
