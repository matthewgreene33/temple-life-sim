extends RefCounted
## Generates the Season's cast: names, traits, quirks, belongings, beds, and one old rivalry.
## Traits are pushed toward the extremes on purpose (npc-minds.md: "push the spikes harder").

const Disciple = preload("res://scripts/disciple.gd")
const Lines = preload("res://scripts/lines.gd")
const Combat = preload("res://scripts/combat.gd")
const MindGenerator = preload("res://scripts/mind/mind_generator.gd")

const SURNAMES := ["Zhao", "Qian", "Sun", "Li", "Zhou", "Wu", "Zheng", "Wang", "Feng", "Chen",
	"Xu", "Lin", "Pang", "Bai", "Tang", "Han", "Lu", "Gao", "Song", "Yan"]
const GIVEN := ["Wen", "Jun", "Mei", "Bao", "Ming", "Hua", "Lan", "Yun", "Tao", "Ning", "Fei", "Hao",
	"Rui", "Xin", "Jing", "Shan", "Yi", "Qing", "Lei", "Zhen", "Ying", "Kai", "Dong", "Li"]
const TRAITS := ["courage", "diligence", "pride", "greed", "piety", "sociability", "honesty", "temper", "curiosity", "kindness"]
const HOMES := ["the river delta", "the northern steppe", "a salt-merchant town", "the southern hills",
	"the capital", "a fishing village", "a mountain hamlet", "a tea plantation"]
const QUIRKS := ["always counts the koi", "hums while sweeping", "sleeps with a knife under the pillow",
	"bows too deeply", "collects pebbles", "talks to objects", "eats rice one grain at a time",
	"never sits with their back to a door", "cracks knuckles before every task", "names every broom",
	"sneezes at incense", "walks only on the cracks", "keeps a dream diary", "laughs at own jokes first"]
const COPING := ["lash out", "hide", "joke", "pray", "work harder", "eat", "gossip", "go quiet", "seek a friend", "run to the waterfall"]
const SANDALS := ["straw sandals", "cloth shoes", "wooden clogs"]
const SIZES := ["small", "medium", "large"]
const ITEMS := [
	{"name": "carved bowl", "value": 2}, {"name": "jade pendant", "value": 5},
	{"name": "calligraphy brush", "value": 3}, {"name": "letter from home", "value": 1},
	{"name": "lucky copper coin", "value": 2}, {"name": "silver hairpin", "value": 4},
	{"name": "little wooden horse", "value": 1}, {"name": "tin of chilli oil", "value": 2},
]
const MARKS := ["a plum blossom", "a tiny fish", "their name brushed underneath", "a crooked star", "three dots", "a crane"]
const BACKSTORIES := [
	"Grandmother told dragon stories every night.", "The home village flooded two springs ago.",
	"Sent here after an embarrassing incident with a magistrate's son.", "Youngest of nine. Nobody noticed when they left.",
	"Father is a famous cook. Hates congee as a result.", "Walked up the mountain alone, in winter, at twelve.",
	"Once saw a ghost in the well. Still checks.", "Was a pickpocket in the capital. Says reformed.",
]

const CAST_SIZE := 12
const Elders = preload("res://scripts/elders.gd")


static func generate(rng: RandomNumberGenerator, map, sim) -> Array:
	var cast: Array = []
	var used_names := {}
	var item_id := 0
	# The temple's extra Elders replace the last outer-disciple slots (the Prior is always an Elder).
	var elder_slots: int = Elders.extra_count(rng)
	var elders_seated := 0
	for i in CAST_SIZE:
		var d = Disciple.new()
		d.sim = sim
		d.map = map
		d.id = i
		d.rng = rng
		var nm := _unique_name(rng, used_names)
		d.surname = nm[0]
		d.given_name = nm[1]
		var sister := rng.randf() < 0.5
		for t in TRAITS:
			d.traits[t] = _spiky(rng)
		match i:
			0:
				d.role = "prior"
				d.rank = "Elder"
				d.hall = "Abbot's Pavilion (the Prior)"
				d.honorific = "Elder"
				d.age = rng.randi_range(48, 70)
				d.traits["piety"] = maxf(d.traits["piety"], 0.8)
				d.traits["diligence"] = maxf(d.traits["diligence"], 0.75)
				d.robe = Color(0.62, 0.36, 0.14)
			1:
				d.role = "cook"
				d.rank = "Inner disciple"
				d.hall = "Refectory and Gardens (cook)"
				d.honorific = "Sister" if sister else "Brother"
				d.age = rng.randi_range(22, 34)
				d.robe = Color(0.36, 0.46, 0.58)
			2:
				d.role = "incense"
				d.rank = "Inner disciple"
				d.hall = "Refectory and Gardens (incense keeper)"
				d.honorific = "Sister" if sister else "Brother"
				d.age = rng.randi_range(20, 30)
				d.traits["piety"] = maxf(d.traits["piety"], 0.75)
				d.robe = Color(0.36, 0.46, 0.58)
			_:
				if i >= CAST_SIZE - elder_slots:
					d.role = "elder"
					d.rank = "Elder"
					d.hall = "Elders' Court"
					d.honorific = "Elder"
					d.age = rng.randi_range(46, 74)
					d.traits["piety"] = maxf(d.traits["piety"], 0.55)
					d.robe = Color(0.55, 0.18, 0.16)
				else:
					d.role = "outer"
					d.rank = "Outer disciple"
					d.hall = "No hall"
					d.honorific = "Sister" if sister else "Brother"
					d.age = rng.randi_range(14, 22)
					d.robe = Color(0.62, 0.62, 0.64)
		d.robe = d.robe.lerp(Color(rng.randf(), rng.randf(), rng.randf()), 0.12)
		d.skin = Color(0.93, 0.78, 0.62).lerp(Color(0.62, 0.45, 0.32), rng.randf())
		d.home = HOMES[rng.randi_range(0, HOMES.size() - 1)]
		d.quirks = _pick_n(rng, QUIRKS, 2)
		d.coping = COPING[rng.randi_range(0, COPING.size() - 1)]
		d.catchphrase = Lines.CATCHPHRASES[rng.randi_range(0, Lines.CATCHPHRASES.size() - 1)]
		d.backstory = _pick_n(rng, BACKSTORIES, 1)
		d.sandal = SANDALS[rng.randi_range(0, SANDALS.size() - 1)]
		d.foot_size = SIZES[rng.randi_range(0, SIZES.size() - 1)]
		# The Prior and the Elders sleep in their own quarters; everyone else in the dormitories.
		var bed: Dictionary = map.beds[(i % 2) * 8 + i / 2]
		if d.role == "prior" and not map.prior_bed.is_empty():
			bed = map.prior_bed
		elif d.role == "elder" and not map.elder_beds.is_empty():
			bed = map.elder_beds[mini(elders_seated, map.elder_beds.size() - 1)]
			elders_seated += 1
		d.bed_tile = bed["tile"]
		d.dorm = bed["dorm"]
		d.tile = d.bed_tile
		if d.traits["pride"] > 0.6:
			d.fav_seat = map.seats[rng.randi_range(0, map.seats.size() - 1)]
		for it in _pick_n(rng, ITEMS, rng.randi_range(1, 2)):
			var item := {"id": item_id, "name": it["name"], "value": it["value"], "owner": i,
				"mark": MARKS[rng.randi_range(0, MARKS.size() - 1)], "location": "chest", "missed": false}
			item_id += 1
			d.items.append(item)
		# Fighting: elders are dangerous, outer disciples mostly flail.
		match d.role:
			"prior", "elder":
				d.fighting = rng.randf_range(0.6, 0.9)
			"outer":
				d.fighting = clampf(rng.randf_range(0.05, 0.4) + d.traits["courage"] * 0.15, 0.0, 1.0)
			_:
				d.fighting = rng.randf_range(0.25, 0.55)
		d.style = Combat.make_style(rng, d.traits)
		d.signature = Combat.make_signature(rng, d.style)
		cast.append(d)
	MindGenerator.shape_cast(rng, cast)   # npc-minds.md §9: spiky, distinct people
	_give_blades(rng, cast)
	_seed_rivalry(rng, cast)
	MindGenerator.finish_cast(rng, cast)
	return cast


## One generated piece of history: an outer disciple who still resents another.
## This gives the first Season a grudge with somewhere to go (systems-map.md §13-14).
static func _seed_rivalry(rng: RandomNumberGenerator, cast: Array) -> void:
	var outers: Array = cast.filter(func(d): return d.role == "outer")
	var schemer = outers[0]
	for d in outers:
		if d.traits["pride"] + d.traits["greed"] + (1.0 - d.traits["honesty"]) > schemer.traits["pride"] + schemer.traits["greed"] + (1.0 - schemer.traits["honesty"]):
			schemer = d
	schemer.traits["pride"] = maxf(schemer.traits["pride"], 0.8)
	schemer.traits["greed"] = maxf(schemer.traits["greed"], 0.65)
	schemer.traits["honesty"] = minf(schemer.traits["honesty"], 0.3)
	# A coward with a grudge steals; a hothead would challenge instead (systems-map.md §13).
	schemer.traits["temper"] = minf(schemer.traits["temper"], 0.4)
	schemer.traits["courage"] = minf(schemer.traits["courage"], 0.45)
	var target = null
	for d in outers:
		if d == schemer:
			continue
		if target == null or d.traits["diligence"] > target.traits["diligence"]:
			target = d
	target.traits["diligence"] = maxf(target.traits["diligence"], 0.85)
	# Different sandals, so the footprints can point somewhere.
	if target.sandal == schemer.sandal:
		target.sandal = SANDALS[(SANDALS.find(schemer.sandal) + 1) % SANDALS.size()]
	schemer.backstory.append("Lost the entrance test to %s. Still thinks about it every night." % target.short_name())
	target.backstory.append("Beat %s in the entrance test. Barely remembers it." % schemer.short_name())
	var r: Dictionary = schemer.rel_to(target.id)
	r["grudge"] = 0.3
	schemer.add_memory("%s beat me in the entrance test. Everyone clapped." % target.short_name(), 0.8)


## Wuxia is sword fantasy: a couple of people carry legendary blades.
static func _give_blades(rng: RandomNumberGenerator, cast: Array) -> void:
	var holders: Array = []
	if rng.randf() < 0.5:
		holders.append(cast[0])
	var others: Array = cast.filter(func(d): return d.role != "prior")
	while holders.size() < 2:
		var d = others[rng.randi_range(0, others.size() - 1)]
		if not holders.has(d):
			holders.append(d)
	for d in holders:
		d.blade = Combat.make_blade(rng)
		d.fighting = minf(1.0, d.fighting + 0.1)
		d.backstory.append("Carries %s, a legendary blade %s. Nobody agrees how they got it." % [d.blade["name"], d.blade["desc"]])


static func _spiky(rng: RandomNumberGenerator) -> float:
	var v := rng.randf()
	if rng.randf() < 0.6:
		var dv := v - 0.5
		v = 0.5 + signf(dv) * sqrt(absf(dv) * 2.0) * 0.5
	return clampf(v, 0.0, 1.0)


static func _unique_name(rng: RandomNumberGenerator, used: Dictionary) -> Array:
	for _i in 100:
		var s: String = SURNAMES[rng.randi_range(0, SURNAMES.size() - 1)]
		var g: String = GIVEN[rng.randi_range(0, GIVEN.size() - 1)]
		if not used.has(s) and s != g:
			used[s] = true
			return [s, g]
	return ["Nameless", str(rng.randi())]


static func _pick_n(rng: RandomNumberGenerator, from: Array, n: int) -> Array:
	var pool := from.duplicate()
	var out: Array = []
	for _i in mini(n, pool.size()):
		var j := rng.randi_range(0, pool.size() - 1)
		out.append(pool[j])
		pool.remove_at(j)
	return out
