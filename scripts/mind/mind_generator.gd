extends RefCounted
## Gives every generated person a mind, pushed hard toward distinct, readable characters
## (npc-minds.md §9): spikes not averages, a one-line hook or reroll, cast balancing against
## coverage targets (a bully, a coward, a saint...), one planned contradiction each.

const Mind = preload("res://scripts/mind/mind.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")

const MAX_TRIES := 30
const MIN_DISTANCE := 0.16


## Called from cast_generator before blades and the seeded rivalry.
static func shape_cast(rng: RandomNumberGenerator, cast: Array) -> void:
	var p: Dictionary = MindData.personality()
	var targets: Array = p["archetypes"].duplicate()
	_shuffle(rng, targets)
	var outers: Array = cast.filter(func(x): return x.role == "outer")
	var assigned := {}
	for i in mini(targets.size(), outers.size()):
		assigned[outers[i].id] = targets[i]
	var done: Array = []
	for d in cast:
		d.mind = Mind.new()
		d.mind.setup(d)
		var arche: Dictionary = assigned.get(d.id, {})
		var best_try := {}
		var best_dist := -1.0
		for attempt in MAX_TRIES:
			_roll(rng, d, arche)
			var dist := _min_distance(d, done)
			var ok := _build_hook(d)
			if ok and dist >= MIN_DISTANCE:
				best_try = {}
				break
			if ok and dist > best_dist:
				best_dist = dist
				best_try = _snapshot(d)
		if not best_try.is_empty():
			_restore(d, best_try)
		done.append(d)


## A late arrival (the player character) gets a mind rolled the same way.
static func add_one(rng: RandomNumberGenerator, d) -> void:
	d.mind = Mind.new()
	d.mind.setup(d)
	_roll(rng, d, {})
	_build_hook(d)


## Called after the rivalry and blades: crushes, rivals, backstory, final hooks.
static func finish_cast(rng: RandomNumberGenerator, cast: Array) -> void:
	for d in cast:
		var m = d.mind
		if d.tv("romance") > 0.6 and d.role != "prior":
			var options: Array = cast.filter(func(o): return o != d and o.role != "prior" and absi(o.age - d.age) <= 8)
			if not options.is_empty():
				var c = options[rng.randi_range(0, options.size() - 1)]
				m.crush_id = c.id
				var k := "crush:%d" % d.id
				m.beliefs[k] = {"key": k, "kind": "secret", "about": d.id, "partner": c.id, "action": "", "level": 0,
					"truth": true, "secret": true, "juicy": 0.9, "valence": 0.0, "source": "own heart", "day": 1,
					"text": "{who} is in love with %s" % c.given_name}
		for k in d.rel.keys():
			if float(d.rel[k]["grudge"]) >= 0.25:
				m.rival_id = k
		_build_hook(d)
		_backstory(rng, d)


static func _roll(rng: RandomNumberGenerator, d, arche: Dictionary) -> void:
	var p: Dictionary = MindData.personality()
	var m = d.mind
	var traits: Array = p["traits"]
	for t in traits:
		d.traits[t] = rng.randf_range(0.32, 0.68)
	# Spikes, not averages: two or three extremes.
	m.spikes.clear()
	var pool: Array = traits.duplicate()
	_shuffle(rng, pool)
	var n_spikes := rng.randi_range(2, 3)
	var arche_set: Dictionary = arche.get("set", {})
	for t in arche_set.keys():
		d.traits[t] = float(arche_set[t])
		m.spikes.append(t + ("+" if float(arche_set[t]) > 0.5 else "-"))
	for t in pool:
		if m.spikes.size() >= n_spikes:
			break
		if arche_set.has(t):
			continue
		var high := rng.randf() < 0.5
		d.traits[t] = rng.randf_range(0.86, 0.97) if high else rng.randf_range(0.03, 0.14)
		m.spikes.append(t + ("+" if high else "-"))
	m.archetype = arche.get("id", "")
	# Jobs shape people (the slice's role constraints).
	match d.role:
		"prior":
			d.traits["piety"] = maxf(d.traits["piety"], 0.8)
			d.traits["diligence"] = maxf(d.traits["diligence"], 0.75)
		"incense":
			d.traits["piety"] = maxf(d.traits["piety"], 0.75)
	_values(rng, d, arche)
	_affinities(rng, d)
	_contradiction(rng, d)
	_quirks_coping_voice(rng, d)


static func _values(rng: RandomNumberGenerator, d, arche: Dictionary) -> void:
	var p: Dictionary = MindData.personality()
	var m = d.mind
	var scored: Array = []
	for v in p["values"].keys():
		var s := rng.randf() * 0.6
		var vt: Dictionary = p["value_traits"].get(v, {})
		for t in vt.keys():
			s += float(vt[t]) * (d.tv(t) - 0.5) * 2.0
		scored.append([s, v])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	m.values.clear()
	var weights := [1.0, 0.6, 0.35]
	if arche.has("value"):
		m.values[arche["value"]] = 1.0
	for row in scored:
		if m.values.size() >= 3:
			break
		if not m.values.has(row[1]):
			m.values[row[1]] = weights[m.values.size()]
	m.values[scored[scored.size() - 1][1]] = -0.5   # the thing they scorn


static func _affinities(rng: RandomNumberGenerator, d) -> void:
	var p: Dictionary = MindData.personality()
	var m = d.mind
	m.affinity.clear()
	m.obsession = ""
	if rng.randf() < 0.7:
		var obs: Array = p["obsession_topics"]
		var t: String = obs[rng.randi_range(0, obs.size() - 1)]
		m.obsession = t
		m.affinity[t] = {"kind": "covet" if t in ["gold", "treasure"] else "love", "w": 1.0}
		m.spikes.append(t + " obsession")
	var topics: Array = p["topics"].keys()
	for _i in rng.randi_range(1, 2):
		var t2: String = topics[rng.randi_range(0, topics.size() - 1)]
		if not m.affinity.has(t2):
			m.affinity[t2] = {"kind": "love", "w": rng.randf_range(0.4, 0.8)}
	var fears: Array = p["fear_topics"]
	var f: String = fears[rng.randi_range(0, fears.size() - 1)]
	if not m.affinity.has(f):
		m.affinity[f] = {"kind": "fear", "w": rng.randf_range(0.5, 1.0) * (1.3 - d.tv("courage"))}
	if rng.randf() < 0.5:
		var t3: String = topics[rng.randi_range(0, topics.size() - 1)]
		if not m.affinity.has(t3):
			m.affinity[t3] = {"kind": "disdain", "w": rng.randf_range(0.3, 0.7)}


static func _test(d, cond: Dictionary) -> bool:
	for t in cond.keys():
		var c: Array = cond[t]
		if (c[0] == ">" and d.tv(t) <= float(c[1])) or (c[0] == "<" and d.tv(t) >= float(c[1])):
			return false
	return true


static func _contradiction(rng: RandomNumberGenerator, d) -> void:
	var m = d.mind
	m.contradiction = {}
	m.flags.clear()
	var options: Array = MindData.personality()["contradictions"].filter(func(c): return _test(d, c["if"]))
	if options.is_empty():
		return
	var c: Dictionary = options[rng.randi_range(0, options.size() - 1)]
	m.contradiction = c
	if c.has("fear"):
		m.affinity[c["fear"]] = {"kind": "fear", "w": 0.9}
	if c.has("love"):
		m.affinity[c["love"]] = {"kind": "love", "w": 0.8}
	if c.has("flag"):
		m.flags[c["flag"]] = true


static func _quirks_coping_voice(rng: RandomNumberGenerator, d) -> void:
	var p: Dictionary = MindData.personality()
	var m = d.mind
	var qs: Array = MindData.quirks().map(func(q): return q["text"])
	_shuffle(rng, qs)
	d.quirks = qs.slice(0, rng.randi_range(2, 3))
	var best := ""
	var best_s := -INF
	for c in p["coping_traits"].keys():
		var s := rng.randf() * 0.5
		var ct: Dictionary = p["coping_traits"][c]
		for t in ct.keys():
			s += float(ct[t]) * (d.tv(t) - 0.5) * 2.0
		if s > best_s:
			best_s = s
			best = c
	d.coping = best
	var v: Dictionary = p["voices"]
	var tics: Array = []
	if d.tv("pride") > 0.75 or d.tv("vanity") > 0.75:
		tics.append_array(v["boast_tics"])
	elif d.tv("pride") < 0.25:
		tics.append_array(v["humble_tics"])
	if d.tv("piety") > 0.75 or d.role == "prior":
		tics.append_array(v["formal_tics"])
	if d.tv("imagination") > 0.75:
		tics.append_array(v["dreamy_tics"])
	if d.tv("sociability") < 0.2:
		tics.append_array(v["terse_tics"])
	if tics.is_empty():
		tics.append_array(v["casual_tics"])
	_shuffle(rng, tics)
	m.voice = {"tics": tics.slice(0, 2), "terse": d.tv("sociability") < 0.15}


## Every NPC has to be describable in one sentence built from their spikes (§9.2).
static func _build_hook(d) -> bool:
	var p: Dictionary = MindData.personality()
	var m = d.mind
	var phrases: Dictionary = p["trait_phrases"]
	var adj := ""
	var noun := ""
	var clause := ""
	var used := {}
	if m.obsession != "":
		adj = "%s-obsessed" % m.obsession
	for sp in m.spikes:
		if not phrases.has(sp) or used.has(sp):
			continue
		var ph: Dictionary = phrases[sp]
		if adj == "":
			adj = ph["adj"]
		elif noun == "":
			noun = ph["noun"]
		elif clause == "":
			clause = ph["clause"]
		used[sp] = true
	if noun == "":
		return false
	if clause == "":
		var top := ""
		var w := 0.0
		for v in m.values.keys():
			if float(m.values[v]) > w:
				w = m.values[v]
				top = v
		clause = p["value_clauses"].get(top, "")
	if clause == "":
		return false
	m.hook = "the %s %s who %s" % [adj, noun, clause]
	if not m.contradiction.is_empty():
		m.hook += ", " + str(m.contradiction["text"])
	return true


static func _backstory(rng: RandomNumberGenerator, d) -> void:
	var hooks: Dictionary = MindData.personality()["backstory_hooks"]
	var found: Array = []
	var keys: Array = d.mind.affinity.keys()
	if d.mind.obsession != "":
		keys.erase(d.mind.obsession)
		keys.push_front(d.mind.obsession)
	for t in keys:
		var k: String = "%s:%s" % [d.mind.affinity[t]["kind"], t]
		if hooks.has(k) and not found.has(hooks[k]):
			found.append(hooks[k])
		if found.size() >= 2:
			break
	if found.is_empty():
		return
	# Replace the slice's random line with ones that explain the tags; keep generated history.
	var keep: Array = d.backstory.slice(1)
	d.backstory = found + keep


## Distance in personality space to the nearest person already made (§9.3 cast balancing).
static func _min_distance(d, others: Array) -> float:
	if others.is_empty():
		return 1.0
	var traits: Array = MindData.personality()["traits"]
	var best := INF
	for o in others:
		var s := 0.0
		for t in traits:
			s += absf(d.tv(t) - o.tv(t))
		s /= float(traits.size())
		if d.mind.obsession != "" and d.mind.obsession == o.mind.obsession:
			s -= 0.08
		if d.coping == o.coping:
			s -= 0.04
		if d.mind.archetype != "" and d.mind.archetype == o.mind.archetype:
			s -= 0.1
		best = minf(best, s)
	return best


static func _snapshot(d) -> Dictionary:
	var m = d.mind
	return {"traits": d.traits.duplicate(), "quirks": d.quirks.duplicate(), "coping": d.coping,
		"spikes": m.spikes.duplicate(), "values": m.values.duplicate(), "affinity": m.affinity.duplicate(true),
		"obsession": m.obsession, "contradiction": m.contradiction, "flags": m.flags.duplicate(),
		"voice": m.voice.duplicate(true), "hook": m.hook, "archetype": m.archetype}


static func _restore(d, s: Dictionary) -> void:
	var m = d.mind
	d.traits = s["traits"]
	d.quirks = s["quirks"]
	d.coping = s["coping"]
	m.spikes = s["spikes"]
	m.values = s["values"]
	m.affinity = s["affinity"]
	m.obsession = s["obsession"]
	m.contradiction = s["contradiction"]
	m.flags = s["flags"]
	m.voice = s["voice"]
	m.hook = s["hook"]
	m.archetype = s["archetype"]


static func _shuffle(rng: RandomNumberGenerator, arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
