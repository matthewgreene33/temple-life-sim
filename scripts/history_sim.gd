extends RefCounted
## Years of history before the Season starts (the New Game screen's "years of history").
##
## This is a quick year-by-year pass in the spirit of Dwarf Fortress's world history, not a replay
## of every day: each person gets a length of stay at the temple, people who are gone (dead,
## expelled, wandered off) are invented around them, and each year things happen among whoever
## was there. Events grow out of earlier ones: a quarrel becomes a duel, the duel leaves a bad arm,
## the arm costs somebody the place they wanted, and so a new grudge starts. Each event keeps the
## events that caused it, so the Why Scroll can walk back through them.
## What happened leaves real marks on the Season's cast:
##   relationships (affection, respect, grudges), memories, fighting skill, fame, and ranks
## (long-serving outer disciples may already have passed their examinations).
## Every line goes in the temple's annals, read from the temple page (T).
##
## Duels between two people who are still here are not decided by this file: they are fought with
## the live game's own battle rules, and the winner, the hurts and what never mended are whatever
## came out of the fight. Kitchen fires, carrying the fallen out, and the Weeping Cough are decided
## the same way (history_live.gd). Those who are gone before the Season are real people while it
## lasts. Thefts between two of the cast, what the Hall of Discipline did, and what a teacher
## managed to teach come from their rules too. Everything else is told: there are no real rules behind it yet.
##
## It uses its own RNG, so a Season with no history plays exactly as before.

const Why = preload("res://scripts/why/why.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")
const LiveBattle = preload("res://scripts/battle/live_battle.gd")
const HistoryLive = preload("res://scripts/history_live.gd")
const Progression = preload("res://scripts/progression.gd")

const FIGHT_MINUTES := 30   # a duel that has not ended by now is called off, as in the Season
const MEND_MINUTES := 90 * 1440

const ZODIAC := ["Rat", "Ox", "Tiger", "Rabbit", "Dragon", "Snake", "Horse", "Goat", "Monkey", "Rooster", "Dog", "Pig"]
const FATES := [
	{"text": "%s died of a winter fever and was buried below the pines.", "dead": true},
	{"text": "%s left to marry a tea merchant's child and never wrote.", "dead": false},
	{"text": "%s was expelled for stealing from the offering box.", "dead": false},
	{"text": "%s slipped on the cliff path in the rains and was not found.", "dead": true},
	{"text": "%s wandered off to live as a hermit in the high caves.", "dead": false},
	{"text": "%s went down to the capital to sit the imperial examination.", "dead": false},
	{"text": "%s died peacefully during evening prayer.", "dead": true},
	{"text": "%s ran away after a beating from a senior and joined a travelling opera troupe.", "dead": false},
]
const DISASTERS := [
	{"text": "A fire broke out in the kitchens.", "kills": 0.15, "live": "fire"},
	{"text": "A hard winter: snow sealed the Mountain Gate for a month and the rice ran short.", "kills": 0.25},
	{"text": "Spring floods washed out the lower path; the temple was cut off for weeks.", "kills": 0.1},
	{"text": "The Weeping Cough came up from the valley.", "kills": 0.4, "live": "fever"},
	{"text": "Bandits of the Black Banner tried the walls one moonless night and were driven off.", "kills": 0.3},
	{"text": "A great beast came down from the peaks and was driven off at the gate.", "kills": 0.35},
	{"text": "An earthquake cracked the Hall's great beam; the Hall of Works shored it up.", "kills": 0.05},
]
const GOOD_YEARS := [
	"A good harvest in the valley: the villagers brought rice and pickled vegetables as offerings.",
	"A rich pilgrim paid for new roof tiles.",
	"A wandering master stayed the winter and taught in the training yard.",
	"The festival of the god drew more pilgrims than anyone could remember.",
	"A quiet year. The old monks call it the best kind.",
]


## Runs `years` of history over sim.cast. Returns the annals, oldest first:
## [{id, ago, year, kind, text, notable, who: [cast ids], causes: [event ids]}]
static func run(sim, years: int) -> Array:
	if years <= 0 or sim.cast.is_empty():
		return []
	var h := History.new()
	# What happens in these years is not this Season's news.
	var lines: int = sim.feed.size()
	var numbered: int = sim._feed_n
	h.run(sim, years)
	sim.feed.resize(lines)
	sim._feed_n = numbered
	return h.annals


## Ties that need systems built after the cast: who is still somebody's personal disciple.
static func settle(sim) -> void:
	if sim.lineage == null:
		return
	for i in range(sim.annals.size() - 1, -1, -1):
		var e: Dictionary = sim.annals[i]
		if e.kind != "student" or e.who.size() < 2:
			continue
		var master = sim.by_id.get(e.who[0])
		var student = sim.by_id.get(e.who[1])
		if master == null or student == null or not (master.role == "prior" or master.role == "elder"):
			continue
		if sim.lineage.bonds.has(master.id) or sim.lineage.master_of.has(student.id) or student.role == "prior" or student.role == "elder":
			continue
		sim.lineage.bonds[master.id] = {"disciple": student.id, "day": 1, "lessons": 0, "last_lesson_day": 1}
		sim.lineage.master_of[student.id] = master.id


## One run. People are numbered by cast id; the ones who are gone have numbers below zero.
class History extends RefCounted:
	var sim
	var years := 0
	var rng := RandomNumberGenerator.new()
	var annals: Array = []
	var people := {}        # number -> {d, name, join, leave}
	var queue: Array = []   # what will follow from something: {due, what, a, b, cause}
	var students := {}      # teacher -> [{s, event}]
	var taught_by := {}     # student -> event
	var promoted := {}
	var ago := 0
	var live                # history_live.gd: what the game's own rules decide
	var year := ""

	func run(s, n: int) -> void:
		sim = s
		years = n
		rng.seed = int(sim.season_seed) ^ 0x415709
		# You arrive with the Season, so none of this happened to you.
		var player = sim.mode.get("player") if sim.mode != null else null
		var cast: Array = sim.cast.filter(func(d): return d != player)
		live = HistoryLive.new(sim, int(sim.season_seed) ^ 0x11FE)
		var kept := {}
		for d in cast:
			kept[d] = [d.tile, d.mood, d.energy]
		# How long each person has been at the temple.
		var used := {}
		for d in cast:
			var room: int = clampi(int(d.age) - 12, 0, years)
			var tenure := 0
			match d.role:
				"prior", "elder":
					tenure = rng.randi_range(room / 2, room)
				"cook", "incense":
					tenure = rng.randi_range(room / 3, room)
				_:
					var cap: int = mini(room, {"Outer disciple": 4, "Inner disciple": 9, "Core disciple": 15}.get(d.rank, 6))
					tenure = rng.randi_range(0, cap)
			people[d.id] = {"d": d, "name": d.short_name(), "join": tenure, "leave": 0}
			used[d.surname] = true
		# The people who are not here any more.
		var gone: Array = []
		for i in mini(40, maxi(1, years / 2)):
			var nm: Array = CastGenerator._unique_name(rng, used)
			used.erase(nm[0])   # many families send more than one child over the years
			var join: int = rng.randi_range(1, years)
			var leave: int = rng.randi_range(maxi(0, join - 15), join - 1)
			people[-(i + 1)] = {"d": null, "name": "%s %s" % nm, "join": join, "leave": leave,
				"fate": FATES[rng.randi_range(0, FATES.size() - 1)]}
			gone.append(-(i + 1))
		for p in people:
			var here_now = people[p].d
			var parts: PackedStringArray = str(people[p].name).split(" ")
			people[p]["body"] = here_now if here_now != null else live.body(-p, parts[0], parts[parts.size() - 1], 16 + int(people[p].join) - int(people[p].leave))
		# The Prior took over some years ago; before that, other Priors held the seat.
		var prior := -1
		for d in cast:
			if d.role == "prior":
				prior = d.id
		var prior_since: int = 0
		if prior >= 0:
			prior_since = rng.randi_range(mini(years, 1), maxi(1, int(people[prior].join)))
		# What the old monks still talk about happened in one of these years.
		var remembered := ""
		for line in sim.temple.get("history", []):
			if str(line).begins_with("Old monks still talk about "):
				remembered = str(line).trim_prefix("Old monks still talk about ").trim_suffix(".")
		var remembered_in: int = rng.randi_range(1, years)

		for back in range(years, 0, -1):
			ago = back
			year = "Year of the %s" % ZODIAC[(1000 - ago) % 12]
			for p in people:
				var d = people[p].d
				if d == null:
					continue
				if int(people[p].join) == ago and ago < years:
					add("arrived", "%s arrived at the Mountain Gate%s." % [d.short_name(), "" if d.age - ago >= 18 else ", aged %d" % (d.age - ago)],
						d.role in ["prior", "elder"] or not d.custom.is_empty(), [p])
				if int(people[p].join) >= ago:
					d.fighting = minf(0.95, d.fighting + 0.004)
			if prior >= 0 and ago == prior_since:
				_new_prior(prior, used)
			if ago == remembered_in and remembered != "":
				var id := add("disaster", "This was the year of %s, which the old monks still talk about." % remembered, true, [])
				_after_disaster(id, 0.3)
			# What earlier years set going comes due first.
			var due: Array = queue.filter(func(q): return q.due == ago)
			queue = queue.filter(func(q): return q.due != ago)
			for q in due:
				_follow(q)
			for p in gone:
				if int(people[p].leave) == ago:
					_leaves(p)
			for i in rng.randi_range(1, 2):
				_spark()
		for d in cast:
			d.fame = maxf(d.fame, 0.0)
		_blades()
		for d in cast:
			_mend(d)
			d.tile = kept[d][0]
			d.mood = kept[d][1]
			d.energy = kept[d][2]
		live.done()

	# ------------------------------------------------------------ recording

	func add(kind: String, text: String, notable: bool, actors: Array, causes: Array = []) -> int:
		var id := annals.size()
		annals.append({"id": id, "ago": ago, "year": year, "kind": kind, "text": text, "notable": notable, "played": false, "blows": [],
			"who": actors.filter(func(p): return p >= 0), "causes": causes.filter(func(c): return c >= 0)})
		return id

	## How one of the cast came to feel about another, tied to the event that did it.
	func feel(from: int, to: int, key: String, amount: float, why: String, id: int) -> void:
		if from < 0 or to < 0 or from == to:
			return
		var d = people[from].d
		var other = people[to].d
		Why.shift(d, other, key, clampf(float(d.rel_to(to)[key]) + amount, 0.0, 1.0), "%s, %s" % [why, _when()], 0, id)

	func remember(p: int, text: String, salience: float) -> void:
		if p >= 0:
			people[p].d.add_memory("%s, %s" % ["%d years ago" % ago if ago > 1 else "Last year", text], salience)
			# Always called just after the event it remembers is written down.
			people[p].d.memories[-1]["event"] = annals.size() - 1

	func _when() -> String:
		return "%d years ago" % ago if ago > 1 else "last year"

	func later(what: String, a: int, b: int, cause: int, soonest := 1, latest := 4) -> void:
		# It can only come due while both are still here.
		var last: int = maxi(1, maxi(int(people[a].leave), int(people[b].leave)) + 1)
		var due := maxi(ago - rng.randi_range(soonest, latest), last)
		if due < ago:
			queue.append({"due": due, "what": what, "a": a, "b": b, "cause": cause})

	# ------------------------------------------------------------ who is around

	func here(p: int) -> bool:
		return int(people[p].join) >= ago and int(people[p].leave) < ago

	func present(ok := Callable()) -> Array:
		return people.keys().filter(func(p): return here(p) and (not ok.is_valid() or ok.call(p)))

	func nm(p: int) -> String:
		return people[p].name

	func tv(p: int, t: String) -> float:
		var d = people[p].d
		return d.tv(t) if d != null else 0.5

	func skill(p: int) -> float:
		var d = people[p].d
		return d.fighting if d != null else 0.4

	## Somebody from a list, one of the cast more often than not: their past is the one you can ask about.
	func pick(list: Array) -> int:
		var cast_only: Array = list.filter(func(p): return p >= 0)
		var from: Array = cast_only if not cast_only.is_empty() and rng.randf() < 0.75 else list
		return from[rng.randi_range(0, from.size() - 1)]

	func one(list: Array) -> String:
		return list[rng.randi_range(0, list.size() - 1)]

	func is_teacher(p: int) -> bool:
		var d = people[p].d
		if d != null:
			return d.role in ["prior", "elder"] or d.rank == "Core disciple"
		return int(people[p].join) - ago >= 6

	# ------------------------------------------------------------ things that start

	func _spark() -> void:
		var all := present()
		var r := rng.randf()
		if all.size() < 2 or r < 0.14:
			if rng.randf() < 0.5:
				var dis: Dictionary = DISASTERS[rng.randi_range(0, DISASTERS.size() - 1)]
				var id := add("disaster", dis["text"], true, [])
				for p in all:
					if p >= 0 and rng.randf() < 0.5:
						remember(p, "there was a bad time: %s" % dis["text"], 0.35)
				match dis.get("live", ""):
					"fire": _fire(id, all)
					"fever": _fever(id, all)
					_: _after_disaster(id, float(dis["kills"]))
			else:
				add("good", GOOD_YEARS[rng.randi_range(0, GOOD_YEARS.size() - 1)], false, [])
			return
		var a := pick(all)
		var rest: Array = all.filter(func(p): return p != a)
		var b := pick(rest)
		if r < 0.42:
			var over := one(["over a broken tea bowl", "over a seat at the Refectory", "over who was to blame for a burnt pot of rice",
				"over a borrowed brush never returned", "over a joke at the morning bell"])
			var id := add("quarrel", "%s quarrelled with %s %s." % [nm(a), nm(b), over], false, [a, b])
			feel(a, b, "grudge", rng.randf_range(0.1, 0.22), "quarrelled with me %s" % over, id)
			remember(a, "%s wronged me %s. I have not forgotten." % [nm(b), over], 0.6)
			if rng.randf() < 0.9:
				later("answer", a, b, id, 1, 3)
		elif r < 0.52:
			var id := add("friends", "%s and %s became close friends." % [nm(a), nm(b)], false, [a, b])
			for pair in [[a, b], [b, a]]:
				feel(pair[0], pair[1], "affection", rng.randf_range(0.12, 0.25), "we became close friends", id)
				remember(pair[0], "%s and I became friends." % nm(pair[1]), 0.5)
			if rng.randf() < 0.6:
				later("repay", a, b, id)
		elif r < 0.62:
			_rescue(a, b, "%s pulled %s out of the icy pond." % [nm(a), nm(b)], -1)
		elif r < 0.84:
			var teachers := present(func(p): return is_teacher(p))
			if teachers.is_empty():
				return
			var t := pick(teachers)
			var pupils: Array = all.filter(func(p): return p != t and not is_teacher(p) and not taught_by.has(p))
			if not pupils.is_empty():
				_take_student(t, pick(pupils), -1)
		else:
			_examination()

	func _rescue(a: int, b: int, text: String, cause: int) -> void:
		var id := add("rescue", text, true, [a, b], [cause])
		feel(b, a, "affection", 0.2, "saved my life", id)
		feel(b, a, "respect", 0.25, "saved my life", id)
		remember(b, "%s saved my life." % nm(a), 0.75)
		if rng.randf() < 0.5:
			later("repay", b, a, id)

	func _take_student(t: int, s: int, cause: int) -> void:
		var teacher = people[t].body
		var pupil = people[s].body
		var serial: int = pupil.history_serial
		var learned: String = live.teach(teacher, pupil)
		var text := "%s took %s as a student." % [nm(t), nm(s)]
		if learned != "":
			text = "%s took %s as a student and taught them %s." % [nm(t), nm(s), learned]
		var id := add("student", text, false, [t, s], [cause])
		annals[id].played = learned != ""
		_link(pupil, t, serial, id)
		students.get_or_add(t, []).append({"s": s, "event": id})
		taught_by[s] = id
		feel(s, t, "respect", 0.2, "took me as a student", id)
		feel(s, t, "affection", 0.1, "took me as a student", id)
		var d = people[s].d if s >= 0 else null
		if d != null:
			d.fighting = minf(0.95, d.fighting + 0.04)
		remember(s, "%s began to teach me." % nm(t), 0.5)
		later("heir", t, s, id, 2, 6)

	## Long-serving outer disciples pass their examinations before the Season starts.
	func _examination() -> void:
		var cands := present(func(p): return p >= 0 and people[p].d.role == "outer" and people[p].d.custom.is_empty() and not promoted.has(p))
		if cands.is_empty():
			return
		var p := pick(cands)
		var d = people[p].d
		if d.rank != "Outer disciple" or int(d.age) - ago < 15:
			return
		d.rank = "Inner disciple"
		d.rank_level = maxi(0, Progression.RANKS.find(d.rank))
		promoted[p] = true
		var id := add("examination", "%s passed the examination and became an Inner disciple." % nm(p), true, [p],
			[taught_by.get(p, -1)])
		remember(p, "I passed the examination. The Prior nodded at me.", 0.55)
		# Somebody who has been waiting longer does not enjoy it.
		var others := present(func(q): return q != p and q >= 0 and people[q].d.role == "outer" and people[q].d.rank == "Outer disciple")
		if not others.is_empty() and rng.randf() < 0.4:
			var q := pick(others)
			annals[id].who.append(q)
			feel(q, p, "grudge", 0.15, "was promoted while I was not", id)
			later("answer", q, p, id)

	func _new_prior(prior: int, used: Dictionary) -> void:
		var old: String = "%s %s" % CastGenerator._unique_name(rng, used)
		var died := add("death", "The old Prior, %s, died in meditation." % old, true, [])
		var id := add("seat", "%s was chosen to lead the temple." % nm(prior), true, [prior], [died])
		remember(prior, "I took the Prior's seat after %s died." % old, 0.7)
		var passed := present(func(p): return p != prior and p >= 0 and people[p].d.role == "elder")
		if not passed.is_empty():
			var e := pick(passed)
			var sore := add("passed_over", "%s had expected the Prior's seat, and did not get it." % nm(e), true, [e, prior], [id])
			feel(e, prior, "grudge", 0.3, "got the seat I expected", sore)
			remember(e, "The seat went to %s. It should have been mine." % nm(prior), 0.8)
			later("answer", e, prior, sore, 1, 6)

	func _after_disaster(cause: int, kills: float) -> void:
		var lost: Array = people.keys().filter(func(p): return p < 0 and here(p) and not people[p].has("lost"))
		if not lost.is_empty() and rng.randf() < kills:
			var v: int = lost[rng.randi_range(0, lost.size() - 1)]
			people[v]["lost"] = true
			people[v].leave = ago
			var id := add("death", "%s did not live through it." % nm(v), true, [], [cause])
			_orphaned(v, id)

	## Their students are left without a teacher, and somebody has to take them.
	func _orphaned(v: int, id: int) -> void:
			for row in students.get(v, []):
				var s: int = row.s
				if not here(s):
					continue
				remember(s, "I lost my teacher, %s." % nm(v), 0.7)
				var teachers := present(func(p): return p != v and p != s and is_teacher(p))
				if not teachers.is_empty():
					taught_by.erase(s)
					_take_student(pick(teachers), s, id)

	## The people about, by the body the live rules work on.
	func _bodies(list: Array, most: int) -> Array:
		var pool := list.duplicate()
		var out: Array = []
		while not pool.is_empty() and out.size() < most:
			out.append(people[pool.pop_at(rng.randi_range(0, pool.size() - 1))].body)
		return out

	func _who(body) -> int:
		for p in people:
			if people[p].body == body:
				return p
		return -999

	func _fire(cause: int, all: Array) -> void:
		var there := _bodies(all, 6)
		var out: Dictionary = live.fire(there)
		annals[cause].played = true
		for d in out.dead:
			_died(_who(d), cause, "%s died in the fire.")
		for pair in out.carried:
			var a := _who(pair[0])
			var b := _who(pair[1])
			var id := add("rescue", "%s carried %s out of the fire to the Medicine Hall." % [nm(a), nm(b)], true, [a, b], [cause])
			annals[id].played = true
			feel(b, a, "affection", 0.2, "saved my life", id)
			feel(b, a, "respect", 0.25, "saved my life", id)
			remember(b, "%s saved my life." % nm(a), 0.75)
			if a >= 0 and b >= 0 and rng.randf() < 0.5:
				later("repay", b, a, id)
		for d in out.hurt:
			var p := _who(d)
			var id := add("injury", "%s was burned in the fire." % nm(p), false, [p], [cause])
			annals[id].played = true
			remember(p, "I was burned in the kitchen fire.", 0.6)
		for d in there:
			if not d.dead:
				_mend(d)

	func _fever(cause: int, all: Array) -> void:
		var there := _bodies(all, all.size())
		var out: Dictionary = live.fever(there, 3)
		annals[cause].played = true
		for d in out.sick:
			var p := _who(d)
			if d.dead:
				_died(p, cause, "%s died of the Weeping Cough.")
			else:
				remember(p, "I caught the Weeping Cough and came through it.", 0.55)
				_mend(d)

	func _died(p: int, cause: int, text: String) -> void:
		if p >= 0 or p == -999 or people[p].has("lost"):
			return
		people[p]["lost"] = true
		people[p].leave = ago
		var id := add("death", text % nm(p), true, [], [cause])
		annals[id].played = true
		_orphaned(p, id)

	func _leaves(p: int) -> void:
		if people[p].has("lost"):
			return
		var fate: Dictionary = people[p].fate
		var id := add("death" if fate["dead"] else "left", fate["text"] % nm(p), bool(fate["dead"]), [])
		for q in people:
			if q >= 0 and int(people[q].join) >= ago and rng.randf() < 0.25:
				remember(q, "it happened: %s" % (fate["text"] % nm(p)), 0.3)
		for row in students.get(p, []):
			var teachers := present(func(t): return t != p and t != row.s and is_teacher(t))
			if here(row.s) and not teachers.is_empty() and rng.randf() < 0.6:
				taught_by.erase(row.s)
				_take_student(pick(teachers), row.s, id)

	# ------------------------------------------------------------ what follows

	func _follow(q: Dictionary) -> void:
		var a: int = q.a
		var b: int = q.b
		if not here(a) or not here(b):
			return
		match q.what:
			"answer": _answer(a, b, q.cause)
			"rematch": _duel(a, b, q.cause)
			"passed_over": _passed_over(a, q.cause)
			"heir": _heir(a, b, q.cause)
			"repay":
				var id := add("repay", "%s stood up for %s when others would not." % [nm(a), nm(b)], false, [a, b], [q.cause])
				feel(b, a, "affection", 0.2, "stood up for me", id)
				remember(b, "%s stood up for me." % nm(a), 0.6)

	## Somebody with a grievance does something about it, in the way that suits them.
	func _answer(a: int, b: int, cause: int) -> void:
		var ways := {"duel": tv(a, "courage") + tv(a, "temper"), "rumour": 1.2 * (1.0 - tv(a, "honesty")) + 0.3,
			"theft": 0.8 * tv(a, "greed") + 0.6 * (1.0 - tv(a, "honesty")), "peace": 0.9 * tv(a, "kindness")}
		var total := 0.0
		for w in ways:
			total += ways[w]
		var roll := rng.randf() * total
		var way := "peace"
		for w in ways:
			roll -= ways[w]
			if roll <= 0.0:
				way = w
				break
		match way:
			"duel": _duel(a, b, cause)
			"rumour":
				var id := add("rumour", "%s told the Refectory an ugly story about %s." % [nm(a), nm(b)], false, [a, b], [cause])
				feel(b, a, "grudge", 0.18, "told an ugly story about me", id)
				remember(b, "%s spread a story about me." % nm(a), 0.6)
				if rng.randf() < 0.6:
					later("answer", b, a, id)
			"theft":
				if a >= 0 and b >= 0 and _theft(a, b, cause):
					return
				var thing := one(["a jade pendant", "a sword manual", "a month's silver", "a mother's letter"])
				var id := add("theft", "%s's %s disappeared from the dormitory. %s had taken it." % [nm(b), thing.trim_prefix("a "), nm(a)], true, [a, b], [cause])
				if rng.randf() < 0.55:
					var found := add("caught", "It was found in %s's bedding. %s knelt three days at the Hall of Discipline." % [nm(a), nm(a)], true, [a, b], [id])
					feel(b, a, "grudge", 0.25, "stole from me", found)
					feel(a, b, "grudge", 0.2, "got me punished", found)
					remember(b, "%s was caught with my things." % nm(a), 0.7)
					if rng.randf() < 0.4:
						later("answer", a, b, found, 2, 5)
				else:
					remember(a, "I took something of %s's. Nobody ever found out." % nm(b), 0.6)
			"peace":
				var id := add("peace", "%s and %s sat down to tea and let it go." % [nm(a), nm(b)], false, [a, b], [cause])
				feel(a, b, "grudge", -0.2, "made it up with me", id)
				feel(a, b, "affection", 0.12, "made it up with me", id)
				feel(b, a, "affection", 0.12, "made it up with me", id)

	## A theft between two of the cast, by the live rules. False if there was nothing to take.
	func _theft(a: int, b: int, cause: int) -> bool:
		var thief = people[a].body
		var victim = people[b].body
		var serial := {thief: thief.history_serial, victim: victim.history_serial}
		var others: Array = present(func(p): return p >= 0).map(func(p): return people[p].body)
		var out: Dictionary = live.theft(thief, victim, others)
		if out.is_empty():
			return false
		var id := add("theft", "%s took %s's %s from their chest." % [nm(a), nm(b), out.item], true, [a, b], [cause])
		annals[id].played = true
		if not out.caught and out.seen_by == null:
			remember(a, "I took %s's %s. Nobody ever found out." % [nm(b), out.item], 0.6)
			return true
		var saw := a
		if out.seen_by != null:
			saw = _who(out.seen_by)
		var how := "%s was caught in the act." % nm(a) if out.caught else "%s saw it and it came before the Hall." % nm(saw)
		if out.sentence != "":
			how += " The sentence: %s." % out.sentence
		var found := add("caught", how, true, [a, b] if saw == a or saw == b else [a, b, saw], [id])
		annals[found].played = true
		if not out.caught:
			feel(b, a, "grudge", 0.25, "stole from me", found)
		_link(victim, a, serial[victim], found)
		_link(thief, b, serial[thief], found)
		remember(b, "%s was caught with my things." % nm(a), 0.7)
		if rng.randf() < 0.4:
			later("answer", a, b, found, 2, 5)
		return true

	## Feelings the live rules changed just now lead back to the annal that did it.
	func _link(d, other: int, serial: int, id: int) -> void:
		for e in d.history.get(people[other].body.id, []):
			if e.n > serial and e.event < 0:
				e.event = id
				e.day = 0
				e.why = "%s, %s" % [e.why, _when()]

	func _duel(a: int, b: int, cause: int) -> void:
		var bout := fight(people[a].body, people[b].body)
		var win: int
		if not bout.is_empty():
			if bout.winner == null:
				var drawn := add("duel", "%s and %s fought in the training yard until neither could go on." % [nm(a), nm(b)], true, [a, b], [cause])
				_fought_out(drawn, bout, [a, b])
				return
			win = a if bout.winner == people[a].body else b
		else:
			win = a if skill(a) + rng.randf_range(-0.2, 0.2) >= skill(b) else b
		var lose: int = b if win == a else a
		var id := add("duel", "%s beat %s in a duel in the training yard." % [nm(win), nm(lose)], true, [win, lose], [cause])
		for p in [win, lose]:
			var d = people[p].d if p >= 0 else null
			if d != null:
				d.fighting = minf(0.95, d.fighting + (0.03 if p == win else 0.02))
		if win >= 0:
			people[win].d.fame += 0.15
		feel(lose, win, "grudge", 0.14, "beat me in a duel", id)
		feel(lose, win, "respect", 0.1, "beat me in a duel", id)
		remember(lose, "%s beat me in a duel in front of everyone." % nm(win), 0.65)
		remember(win, "I beat %s in a duel." % nm(lose), 0.4)
		if not bout.is_empty():
			var hurt_id := _fought_out(id, bout, [win, lose])
			if hurt_id >= 0:
				later("passed_over", lose, win, hurt_id, 1, 3)
				return
		if rng.randf() < 0.4:
			var teachers := present(func(p): return is_teacher(p) and p != lose and p != win and not students.get(p, []).any(func(row): return row.s == lose))
			if not teachers.is_empty() and not is_teacher(lose):
				var t := pick(teachers)
				taught_by.erase(lose)
				_take_student(t, lose, id)
				later("rematch", lose, win, taught_by.get(lose, id), 1, 3)

	## Two people fight it out by the live game's rules, then have a season to mend.
	func fight(x, y) -> Dictionary:
		if sim.combat == null or x.is_down() or y.is_down():
			return {}
		var before := {x: x.lost.keys(), y: y.lost.keys()}
		var battle = LiveBattle.new(sim.combat, "duel", rng.randi(), true)
		battle.add(x, "ally")
		battle.add(y, "enemy")
		for minute in FIGHT_MINUTES:
			battle.step_minute()
			if battle.over():
				break
		var up := func(d): return battle.fighter_of(d).alive() and not d.is_down()
		var winner = null
		if up.call(x) != up.call(y):
			winner = x if up.call(x) else y
		var blows: Array = []
		for e in battle.battle.events:
			if str(e.get("kind", "")) in ["crit", "cripple", "sever", "out", "fallen", "exploit"]:
				blows.append(str(e["text"]))
		# What the fight left, before they mend.
		var crippled := {}
		for d in [x, y]:
			for part in d.limbs:
				if d.limb(part) >= 0.8 and not part in before[d]:
					crippled.get_or_add(d, []).append(part)
			_mend(d)
		return {"winner": winner, "blows": blows.slice(maxi(0, blows.size() - 6)), "before": before, "crippled": crippled}

	## Rest and the live healing rules. Whatever is still wrong afterwards stays with them.
	func _mend(d) -> void:
		var lying: bool = d.asleep
		d.asleep = true
		for i in MEND_MINUTES / 360:
			if d.dead:
				break
			d._heal(360.0)
		d.asleep = lying

	## Ties the real fight to its annal. Returns the annal of a hurt that never mended, or -1.
	func _fought_out(id: int, bout: Dictionary, who: Array) -> int:
		annals[id].played = true
		annals[id].blows = bout.blows
		var out := -1
		for p in who:
			var d = people[p].body
			for part in d.LIMB_NAMES:
				var gone: bool = d.lost.has(part) and not part in bout.before[d]
				if not gone and not (part in bout.crippled.get(d, []) and d.limb(part) >= 0.4):
					continue
				var name: String = d.LIMB_NAMES[part]
				out = add("injury", "%s lost their %s." % [nm(p), name] if gone else "%s's %s never healed right." % [nm(p), name], true, [p], [id])
				annals[out].played = true
				d.scars.append({"text": "Lost %s" % name if gone else "A bad %s" % name, "event": out})
				if d.hurts.has(part):
					d.hurts[part]["event"] = out
		return out

	## A lasting hurt costs somebody the place they wanted.
	func _passed_over(a: int, cause: int) -> void:
		var peers := present(func(p): return p != a and is_teacher(p) == is_teacher(a))
		if peers.is_empty():
			return
		var s := pick(peers)
		var place := "the drill to lead" if is_teacher(a) else "a place on the Mountain Gate watch"
		var id := add("passed_over", "%s was given %s instead of %s, who was not fit for it." % [nm(s), place, nm(a)], true, [a, s], [cause])
		feel(a, s, "grudge", 0.25, "was given my place", id)
		remember(a, "%s has the place that should have been mine." % nm(s), 0.75)
		if s >= 0:
			people[s].d.fame += 0.1
		later("answer", a, s, id)

	## A master chooses one student over the rest, and the rest notice.
	func _heir(t: int, s: int, cause: int) -> void:
		var id := add("heir", "%s named %s as heir to the family's forms." % [nm(t), nm(s)], true, [t, s], [cause])
		feel(s, t, "affection", 0.2, "named me heir", id)
		feel(s, t, "respect", 0.15, "named me heir", id)
		remember(s, "%s named me heir." % nm(t), 0.8)
		for row in students.get(t, []):
			var o: int = row.s
			if o == s or not here(o):
				continue
			var sore := add("passed_over", "%s had learned from %s too, and was not chosen." % [nm(o), nm(t)], false, [o, s, t], [id, row.event])
			feel(o, s, "grudge", 0.22, "was chosen over me", sore)
			feel(o, t, "grudge", 0.12, "chose somebody else", sore)
			remember(o, "%s chose %s and not me." % [nm(t), nm(s)], 0.75)
			later("answer", o, s, sore)
		students.erase(t)

	## Every named blade among the cast came to them somehow.
	func _blades() -> void:
		for p in people:
			var d = people[p].d
			if d == null or d.blade == null or not d.blade.has("name") or int(people[p].join) < 1:
				continue
			# From the last thing that earned it, if there is one.
			var from: Dictionary = {}
			for e in annals:
				if e.who.size() == 2 and (e.kind == "heir" and e.who[1] == p or e.kind == "duel" and e.who[0] == p):
					from = e
			ago = int(from.ago) if not from.is_empty() else rng.randi_range(1, int(people[p].join))
			year = "Year of the %s" % ZODIAC[(1000 - ago) % 12]
			add("blade", "%s came to carry %s." % [nm(p), d.blade.name], true, [p], [from.get("id", -1)])
		# Keep the annals in order; numbers stay with their events.
		annals.sort_custom(func(x, y): return x.ago > y.ago if x.ago != y.ago else x.id < y.id)


## The annals as text for the temple page. linked: each line opens in the Why Scroll.
static func annals_text(annals: Array, limit := 200, linked := false) -> String:
	if annals.is_empty():
		return ""
	var years: int = int(annals[0]["ago"])
	var s := "\n[b]The annals[/b] (the last %d years)\n" % years
	s += "[i]Lines marked (played out) really happened by the game's rules. The rest are stories the temple tells.[/i]\n"
	# When there is too much to show, the small things go first, oldest first.
	var drop := annals.size() - limit
	var last_ago := -1
	for e in annals:
		if drop > 0 and not e["notable"]:
			drop -= 1
			continue
		if int(e["ago"]) != last_ago:
			last_ago = int(e["ago"])
			s += "[i]%d years ago, %s[/i]\n" % [last_ago, e["year"]] if last_ago != 1 else "[i]Last year, %s[/i]\n" % e["year"]
		var text: String = e["text"]
		if linked:
			text = "[url=why:event:%d]%s[/url]" % [e["id"], text]
		s += "  %s%s%s%s\n" % ["[b]" if e["notable"] else "", text, "[/b]" if e["notable"] else "", " (played out)" if e.get("played", false) else ""]
	return s
