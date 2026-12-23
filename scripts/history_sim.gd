extends RefCounted
## Years of history before the Season starts (the New Game screen's "years of history").
##
## This is a quick abstract pass in the spirit of Dwarf Fortress's world history, not a replay
## of every day: each person gets a length of stay at the temple, people who are gone (dead,
## expelled, wandered off) are invented around them, and each year a few things happen among
## whoever was there. What happened leaves real marks on the Season's cast:
##   relationships (affection, respect, grudges), memories, fighting skill, fame, and ranks
## (long-serving outer disciples may already have passed their examinations).
## Every line goes in the temple's annals, read from the temple page (T).
##
## It uses its own RNG, so a Season with no history plays exactly as before.

const Why = preload("res://scripts/why/why.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")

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
	{"text": "A fire in the kitchens spread to the woodshed. The monks formed a bucket chain from the well.", "kills": 0.15},
	{"text": "A hard winter: snow sealed the Mountain Gate for a month and the rice ran short.", "kills": 0.25},
	{"text": "Spring floods washed out the lower path; the temple was cut off for weeks.", "kills": 0.1},
	{"text": "A fever came up from the valley. The Medicine Hall worked night and day.", "kills": 0.4},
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
## [{ago, year, text, notable}]
static func run(sim, years: int) -> Array:
	var annals: Array = []
	if years <= 0 or sim.cast.is_empty():
		return annals
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sim.season_seed) ^ 0x415709
	var cast: Array = sim.cast
	# How long each person has been at the temple.
	var tenure := {}
	for d in cast:
		var room: int = clampi(int(d.age) - 12, 0, years)
		match d.role:
			"prior", "elder":
				tenure[d.id] = rng.randi_range(room / 2, room)
			"cook", "incense":
				tenure[d.id] = rng.randi_range(room / 3, room)
			_:
				var cap: int = mini(room, {"Outer disciple": 4, "Inner disciple": 9, "Core disciple": 15}.get(d.rank, 6))
				tenure[d.id] = rng.randi_range(0, cap)
	# The people who are not here any more.
	var former: Array = []
	var used := {}
	for d in cast:
		used[d.surname] = true
	for _i in mini(40, maxi(1, years / 2)):
		var nm: Array = CastGenerator._unique_name(rng, used)
		used.erase(nm[0])   # many families send more than one child over the years
		var join: int = rng.randi_range(1, years)
		var leave: int = rng.randi_range(maxi(1, join - 15), join)
		former.append({"name": "%s %s" % nm, "join": join, "leave": leave, "fate": FATES[rng.randi_range(0, FATES.size() - 1)]})
	# The Prior took over some years ago; before that, other Priors held the seat.
	var prior = null
	for d in cast:
		if d.role == "prior":
			prior = d
	var prior_since: int = 0
	if prior != null:
		prior_since = rng.randi_range(mini(years, 1), maxi(1, int(tenure[prior.id])))
	var promoted := {}

	for ago in range(years, 0, -1):
		var year := "Year of the %s" % ZODIAC[(1000 - ago) % 12]
		var add := func(text: String, notable: bool) -> void:
			annals.append({"ago": ago, "year": year, "text": text, "notable": notable})
		var here: Array = cast.filter(func(x): return int(tenure[x.id]) >= ago)
		for d in here:
			if int(tenure[d.id]) == ago and ago < years:
				add.call("%s arrived at the Mountain Gate%s." % [d.short_name(), "" if d.age - ago >= 18 else ", aged %d" % (d.age - ago)], d.role in ["prior", "elder"] or not d.custom.is_empty())
			d.fighting = minf(0.95, d.fighting + 0.004)
		if prior != null and ago == prior_since:
			var old: String = "%s %s" % CastGenerator._unique_name(rng, used)
			add.call("The old Prior, %s, died in meditation. %s was chosen to lead the temple." % [old, prior.short_name()], true)
			prior.add_memory("%d years ago I took the Prior's seat after %s died." % [ago, old], 0.7)
		for f in former:
			if int(f["leave"]) == ago:
				add.call(f["fate"]["text"] % f["name"], bool(f["fate"]["dead"]))
				for d in here:
					if rng.randf() < 0.25:
						d.add_memory("%d years ago: %s" % [ago, f["fate"]["text"] % f["name"]], 0.3)
		# One or two things worth writing down.
		for _e in rng.randi_range(1, 2):
			_event(rng, sim, ago, here, add, promoted, former)
	for d in cast:
		d.fame = maxf(d.fame, 0.0)
	return annals


static func _event(rng: RandomNumberGenerator, sim, ago: int, here: Array, add: Callable, promoted: Dictionary, former: Array) -> void:
	var r := rng.randf()
	if here.size() < 2 or r < 0.18:
		if rng.randf() < 0.55:
			var dis: Dictionary = DISASTERS[rng.randi_range(0, DISASTERS.size() - 1)]
			var text: String = dis["text"]
			var victims: Array = former.filter(func(f): return int(f["join"]) >= ago and int(f["leave"]) < ago and not f.has("lost"))
			if not victims.is_empty() and rng.randf() < float(dis["kills"]):
				var v: Dictionary = victims[rng.randi_range(0, victims.size() - 1)]
				v["lost"] = true
				text += " %s did not live through it." % v["name"]
			add.call(text, true)
			for d in here:
				d.add_memory("%d years ago: %s" % [ago, text], 0.35)
		else:
			add.call(GOOD_YEARS[rng.randi_range(0, GOOD_YEARS.size() - 1)], false)
		return
	var a = here[rng.randi_range(0, here.size() - 1)]
	var b = here[rng.randi_range(0, here.size() - 1)]
	if a == b:
		b = here[(here.find(a) + 1) % here.size()]
	if r < 0.36:
		_bump(a, b, "affection", rng.randf_range(0.12, 0.25), "we became close friends %d years ago" % ago)
		_bump(b, a, "affection", rng.randf_range(0.12, 0.25), "we became close friends %d years ago" % ago)
		add.call("%s and %s became close friends." % [a.short_name(), b.short_name()], false)
		a.add_memory("%d years ago %s and I became friends." % [ago, b.short_name()], 0.5)
		b.add_memory("%d years ago %s and I became friends." % [ago, a.short_name()], 0.5)
	elif r < 0.52:
		var size := rng.randf_range(0.1, 0.22)
		var why: String = ["over a broken tea bowl", "over a seat at the Refectory", "over who was to blame for a burnt pot of rice", "over a borrowed brush never returned", "over a joke at the morning bell"][rng.randi_range(0, 4)]
		_bump(a, b, "grudge", size, "quarrelled with me %s, %d years ago" % [why, ago])
		add.call("%s quarrelled with %s %s." % [a.short_name(), b.short_name(), why], false)
		a.add_memory("%d years ago %s wronged me %s. I have not forgotten." % [ago, b.short_name(), why], 0.6)
	elif r < 0.62:
		_bump(b, a, "affection", 0.2, "pulled me out of the icy pond %d years ago" % ago)
		_bump(b, a, "respect", 0.25, "pulled me out of the icy pond %d years ago" % ago)
		a.fame += 0.1
		add.call("%s pulled %s out of the icy pond." % [a.short_name(), b.short_name()], true)
		b.add_memory("%d years ago %s saved my life at the pond." % [ago, a.short_name()], 0.75)
	elif r < 0.74:
		var win = a if a.fighting + rng.randf_range(-0.2, 0.2) >= b.fighting else b
		var lose = b if win == a else a
		win.fighting = minf(0.95, win.fighting + 0.03)
		lose.fighting = minf(0.95, lose.fighting + 0.02)
		win.fame += 0.15
		_bump(lose, win, "grudge", 0.12, "beat me in a duel %d years ago" % ago)
		_bump(lose, win, "respect", 0.1, "beat me in a duel %d years ago" % ago)
		add.call("%s beat %s in a duel in the training yard." % [win.short_name(), lose.short_name()], true)
		lose.add_memory("%d years ago %s beat me in a duel in front of everyone." % [ago, win.short_name()], 0.65)
		win.add_memory("%d years ago I beat %s in a duel." % [ago, lose.short_name()], 0.4)
	elif r < 0.86:
		var teachers: Array = here.filter(func(x): return x.role in ["prior", "elder"] or x.rank == "Core disciple")
		if teachers.is_empty():
			return
		var t = teachers[rng.randi_range(0, teachers.size() - 1)]
		var s = a if a != t else b
		if s == t:
			return
		s.fighting = minf(0.95, s.fighting + 0.04)
		_bump(s, t, "respect", 0.2, "taught me for a year, %d years ago" % ago)
		add.call("%s took %s as a student for a year." % [t.short_name(), s.short_name()], false)
		s.add_memory("%d years ago %s taught me for a whole year." % [ago, t.short_name()], 0.5)
	else:
		# Long-serving outer disciples pass their examinations before the Season starts.
		var cands: Array = here.filter(func(x): return x.role == "outer" and x.custom.is_empty() and not promoted.has(x.id))
		if cands.is_empty():
			return
		var p = cands[rng.randi_range(0, cands.size() - 1)]
		if p.rank == "Outer disciple" and int(p.age) - ago >= 15:
			p.rank = "Inner disciple"
			promoted[p.id] = true
			add.call("%s passed the examination and became an Inner disciple." % p.short_name(), true)
			p.add_memory("%d years ago I passed the examination. The Prior nodded at me." % ago, 0.55)


static func _bump(from, to, key: String, amount: float, why: String) -> void:
	Why.shift(from, to, key, clampf(float(from.rel_to(to.id)[key]) + amount, 0.0, 1.0), why, 0)


## The annals as text for the temple page.
static func annals_text(annals: Array, limit := 200) -> String:
	if annals.is_empty():
		return ""
	var years: int = int(annals[0]["ago"])
	var s := "\n[b]The annals[/b] (the last %d years)\n" % years
	var shown := 0
	var last_ago := -1
	for e in annals:
		if shown >= limit:
			s += "  ...\n"
			break
		if int(e["ago"]) != last_ago:
			last_ago = int(e["ago"])
			s += "[i]%d years ago, %s[/i]\n" % [last_ago, e["year"]] if last_ago != 1 else "[i]Last year, %s[/i]\n" % e["year"]
		s += "  %s%s%s\n" % ["[b]" if e["notable"] else "", e["text"], "[/b]" if e["notable"] else ""]
		shown += 1
	return s
