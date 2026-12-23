extends Node2D
## Music in the temple: instruments as real things, people playing them, and what the music does
## to the people who hear it.
##
##   - Instruments are gear (scripts/items/gear.gd): held ones go in the hands (flutes fit a
##     sleeve), big ones (zithers, bells, the hall drum, the gong) can't be picked up and are
##     dragged instead, then played where they stand.
##   - The player plays a MIDI file through the instrument's sound font (a Windows Explorer file
##     picker opens), or plays a tune by ear. Anyone else with an instrument nearby can join in:
##     the song's parts are shared out among everyone playing (score.gd assign).
##   - NPCs have no MIDI files: they play generated tunes (music_gen.gd) whose mood follows
##     theirs, compose pieces of their own, and join each other's music.
##   - Listeners: enjoyment, memories, friendship with the players; players grow closer and
##     better; loud music at night keeps the dormitory awake and makes enemies.
##
## Everything that changes the simulation happens on the sim clock (step, on_step) and through
## the player's journaled commands, so a saved Season replays the same. Sound is presentation
## only (performance.gd) and is never made during a replay.

const Instruments = preload("res://scripts/music/instruments.gd")
const Gen = preload("res://scripts/music/music_gen.gd")
const Midi = preload("res://scripts/music/midi_file.gd")
const Perf = preload("res://scripts/music/performance.gd")

const MUSIC_ACTIONS := {"play_flute": ["dizi", "xiao"], "play_instrument": [], "practise_instrument": []}
const HEAR_MIN := 5            # tiles: even the quietest instrument carries this far
const JOIN_RANGE := 5          # tiles: close enough to join in
const FETCH_RANGE := 16        # tiles: how far an NPC will walk for an instrument

var sim
var rng := RandomNumberGenerator.new()
var skill := {}                # person id -> 0..1
var repertoire := {}           # person id -> [{title, seed, mood}] their own compositions
var ensembles: Array = []      # see _new_ensemble
var drags := {}                # person id -> {item, tile, prev}
var dialog: FileDialog
var last_dir := ""
var _next_id := 1
var _pending_dialog := {}      # what the open file picker will play on
var _t := 0.0


func setup(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value
	z_index = 50
	for d in sim.cast:
		_init_person(d)
	_place_instruments()


func _init_person(d) -> void:
	if skill.has(d.id):
		return
	var s := rng.randf_range(0.08, 0.4)
	if d.mind != null:
		s += 0.35 * maxf(0.0, d.mind.affinity_of("music"))
	if d.role in ["prior", "elder"]:
		s += 0.15
	skill[d.id] = clampf(s, 0.05, 0.95)
	# Good players like playing: their minds lean towards musical pastimes (mind.gd score_action).
	if d.mind != null:
		for aid in ["play_instrument", "practise_instrument", "play_flute"]:
			d.mind.action_op[aid] = clampf(float(d.mind.action_op.get(aid, 0.0)) + (float(skill[d.id]) - 0.25) * 1.6, -1.0, 1.0)
	# Music lovers and the better players keep a bamboo flute of their own in a sleeve.
	if d.mind != null and (d.mind.affinity_of("music") > 0.25 or float(skill[d.id]) > 0.33) and sim.gear != null and d != sim.mode.player:
		var it := make_item("dizi" if rng.randf() < 0.6 else "xiao")
		it["owner"] = d.id
		if sim.gear.sleeve_space(d):
			sim.gear.sleeve_of(d).append(it)


## An instrument as a thing (a gear item).
func make_item(inst: String) -> Dictionary:
	var info := Instruments.info(inst)
	var it: Dictionary = sim.gear.make("instrument")
	it["name"] = str(info["name"])
	it["inst"] = inst
	it["spec"] = {"inst": inst}
	it["heavy"] = not bool(info.get("held", true))
	it["small"] = bool(info.get("small", false))
	return it


func _place_instruments() -> void:
	var map = sim.map
	var used := {}
	for i in Instruments.STARTING.size():
		var row: Array = Instruments.STARTING[i]
		var t: Vector2i = map.spot_in(row[1], map.random_courtyard_tile(rng), 3 + i)
		var tries := 0
		while (used.has(t) or not map.walkable(t) or not sim.gear.ground_at(t).is_empty()) and tries < 20:
			t = map.walkable_near(t + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))
			tries += 1
		used[t] = true
		sim.gear._to_ground(t, make_item(row[0]))


# ---------------------------------------------------------------- finding instruments

static func is_instrument(it) -> bool:
	return it is Dictionary and it.get("kind", "") == "instrument"


## What `d` could play right now: {item, tile (heavy ones), where: "hand"|"sleeve"|"ground"}, or {}.
## Prefers what is in the hands, then the sleeve, then a big instrument within a step.
func instrument_for(d, prefer: Array = []) -> Dictionary:
	var h = sim.gear.hand_of(d)
	if is_instrument(h):
		return {"item": h, "where": "hand"}
	for it in sim.gear.sleeve_of(d):
		if is_instrument(it) and (prefer.is_empty() or prefer.has(it["inst"])):
			return {"item": it, "where": "sleeve"}
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var t: Vector2i = d.tile + Vector2i(dx, dy)
			for it in sim.gear.ground_at(t):
				if is_instrument(it) and it.get("heavy", false) and _player_of(it) == null:
					return {"item": it, "tile": t, "where": "ground"}
	return {}


## The nearest free instrument lying somewhere (not being played or dragged). [tile, item] or [].
func nearest_free(from: Vector2i, prefer: Array = [], max_dist := FETCH_RANGE) -> Array:
	var best: Array = []
	var best_d := INF
	for t in sim.gear.ground.keys():
		for it in sim.gear.ground[t]:
			if not is_instrument(it) or _player_of(it) != null or _dragger_of(it) != null:
				continue
			if not prefer.is_empty() and not prefer.has(it["inst"]):
				continue
			var dd: float = Vector2(t - from).length()
			if dd < best_d and dd <= max_dist:
				best_d = dd
				best = [t, it]
	return best


func _player_of(it):
	for e in ensembles:
		for m in e["members"].values():
			if m["item"] == it:
				return m["who"]
	return null


func _dragger_of(it):
	for id in drags.keys():
		if drags[id]["item"] == it:
			return sim.by_id.get(id, null)
	return null


func ensemble_of(d) -> Dictionary:
	for e in ensembles:
		if e["members"].has(d.id):
			return e
	return {}


func is_playing(d) -> bool:
	return not ensemble_of(d).is_empty()


## Ensembles close enough for d to join.
func joinable(d) -> Array:
	return ensembles.filter(func(e): return not e["members"].has(d.id) and _dist(e["leader"].tile, d.tile) <= JOIN_RANGE)


func _dist(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length()


# ---------------------------------------------------------------- playing

func _new_ensemble(leader, score, kind: String) -> Dictionary:
	var e := {"id": _next_id, "leader": leader, "members": {}, "score": score, "kind": kind,
		"title": str(score.title), "start": sim.total_minutes, "heard": {}, "applause": 0,
		"perf": null, "mood": "", "tune_seed": 0, "order": [], "left": {}}
	_next_id += 1
	ensembles.append(e)
	return e


## d starts or joins playing on the instrument in `found` (instrument_for). Returns the ensemble.
func _add_member(e: Dictionary, d, found: Dictionary) -> void:
	var it: Dictionary = found["item"]
	if found.get("where", "") == "sleeve":
		# Out of the sleeve and into the hands (whatever was held goes down).
		var h = sim.gear.hand_of(d)
		if h != null:
			sim.gear.drop(d, "hand")
		sim.gear.sleeve_of(d).erase(it)
		sim.gear.hands[d.id] = it
		sim.gear._changed()
	e["members"][d.id] = {"who": d, "item": it, "inst": str(it["inst"]), "tile": found.get("tile", Vector2i(-1, -1)),
		"since": sim.total_minutes, "goal": str(d.goal_key)}
	e["order"].append(d.id)
	_restage(e)


func _remove_member(e: Dictionary, d) -> void:
	if not e["members"].has(d.id):
		return
	var mm: Dictionary = e["members"][d.id]
	if d != sim.mode.player and mm["tile"].x < 0 and sim.gear.hand_of(d) == mm["item"]:
		# NPCs put a held instrument away: a flute back in the sleeve, anything else down where they are.
		if mm["item"].get("small", false) and sim.gear.sleeve_space(d):
			sim.gear.to_sleeve(d)
		elif sim.map.walkable(d.tile):
			sim.gear.drop(d, "hand")
	e["members"].erase(d.id)
	e["order"].erase(d.id)
	e["left"][d.id] = true
	if e["perf"] != null:
		e["perf"].remove_member(str(d.id))
	if e["members"].is_empty() or d == e["leader"]:
		_end(e)
	else:
		_restage(e)


## (Re)shares the parts among everyone playing, and (re)starts the sound.
func _restage(e: Dictionary) -> void:
	if not _audible():
		return
	var players: Array = []
	var ids: Array = e["order"]
	for id in ids:
		var inst: String = e["members"][id]["inst"]
		players.append({"perc": Instruments.is_perc(inst), "centre": Instruments.centre(inst)})
	var parts: Array = e["score"].assign(players)
	if e["perf"] == null:
		var p = Perf.new()
		p.setup(e["score"])
		add_child(p)
		p.finished.connect(_on_piece_finished.bind(e["id"]))
		e["perf"] = p
	for i in ids.size():
		var id: int = ids[i]
		var m: Dictionary = e["members"][id]
		e["perf"].add_member(str(id), m["inst"], _anchor_for(m), e["score"].notes_of(parts[i]),
			float(skill.get(id, 0.3)), hash([e["id"], id, e["tune_seed"]]))


func _anchor_for(m: Dictionary) -> Callable:
	var who = m["who"]
	var t: Vector2i = m["tile"]
	if t.x >= 0:
		var p: Vector2 = sim.map.tile_center(t)
		return func(): return sim.map.to_global(p) if is_instance_valid(sim.map) else p
	return func(): return who.global_position if is_instance_valid(who) else Vector2.ZERO


func _audible() -> bool:
	return sim.mode == null or not sim.mode.replaying


func _on_piece_finished(eid: int) -> void:
	for e in ensembles:
		if e["id"] != eid:
			continue
		if e["kind"] == "tune":
			# NPCs carry on with another tune until they stop (on the sim clock).
			e["tune_seed"] = int(e["tune_seed"]) + 1
			e["score"] = Gen.compose(hash([eid, e["tune_seed"]]), {"mood": e["mood"], "beats_min": 48})
			e["title"] = e["score"].title
			if e["perf"] != null:
				e["perf"].queue_free()
				e["perf"] = null
			_restage(e)
		elif e["leader"] == sim.mode.player and not sim.mode.replaying:
			sim.mode.act("music", ["stop"])   # the song is over: journaled, so a replay stops here too
		return


func _end(e: Dictionary) -> void:
	if not ensembles.has(e):
		return
	ensembles.erase(e)
	if e["perf"] != null:
		e["perf"].stop()
		e["perf"].queue_free()
		e["perf"] = null
	var mins: float = sim.total_minutes - float(e["start"])
	if mins < 2.0:
		return
	var leader = e["leader"]
	if e["heard"].size() >= 2 and e["applause"] > 0:
		var with := ""
		if e["members"].size() > 1:
			with = " with %d other%s" % [e["members"].size() - 1, "" if e["members"].size() == 2 else "s"]
		sim.log_event("%s%s finishes \"%s\". %s." % [sim.link(leader), with, e["title"],
			"One listener applauds" if int(e["applause"]) == 1 else "%d listeners applaud" % int(e["applause"])], true)


## Starts d playing. score null: a generated tune in `mood`. Returns "" or why not.
func start_playing(d, found: Dictionary, score = null, mood := "", title := "") -> String:
	if found.is_empty():
		return "You have no instrument to hand."
	var playing := ensemble_of(d)
	if not playing.is_empty():
		_remove_member(playing, d)
	var kind := "midi"
	if score == null:
		kind = "tune"
		if mood == "":
			mood = mood_for(d)
		var seed_value := hash([d.id, sim.total_minutes, rng.randi()])
		var own: Array = repertoire.get(d.id, [])
		if not own.is_empty() and rng.randf() < 0.5:
			var piece: Dictionary = own[rng.randi_range(0, own.size() - 1)]
			seed_value = int(piece["seed"])
			mood = str(piece["mood"])
			title = str(piece["title"])
		score = Gen.compose(seed_value, {"mood": mood, "beats_min": 48, "title": title})
	var e := _new_ensemble(d, score, kind)
	e["mood"] = mood
	_add_member(e, d, found)
	var inst_name: String = Instruments.info(found["item"]["inst"])["name"]
	sim.log_event("%s plays \"%s\" on the %s." % [sim.link(d), e["title"], inst_name], true)
	return ""


func join(e: Dictionary, d, found: Dictionary) -> String:
	if found.is_empty():
		return "You have no instrument to join in with."
	if not ensembles.has(e):
		return "The music has stopped."
	var mine := ensemble_of(d)
	if not mine.is_empty():
		_remove_member(mine, d)
	_add_member(e, d, found)
	var inst_name: String = Instruments.info(found["item"]["inst"])["name"]
	sim.log_event("%s joins %s's music on the %s." % [sim.link(d), sim.link(e["leader"]), inst_name], true)
	if e["leader"] != d:
		d.add_affection(e["leader"], 0.02, "we made music together")
		e["leader"].add_affection(d, 0.02, "we made music together")
	return ""


func stop_playing(d) -> void:
	var e := ensemble_of(d)
	if not e.is_empty():
		_remove_member(e, d)


## The kind of tune d's mood calls for.
func mood_for(d) -> String:
	if sim.is_night_for(d):
		return "calm" if rng.randf() < 0.6 else "sad"
	var dom := ""
	if d.mind != null:
		dom = d.mind.dominant_emotion(0.3)
	match dom:
		"grief", "shame", "love":
			return "sad"
		"joy", "pride":
			return "lively"
		"fear", "suspicion":
			return "eerie"
		"awe":
			return "solemn"
		"anger":
			return "festive"
	return "calm"


# ---------------------------------------------------------------- NPCs

## Hook from mind.gd _begin: an NPC starts a musical pastime. Returns plan steps to insert
## (walking to fetch an instrument first), or [].
func npc_begin(d, action_id: String, mins: float) -> Array:
	if action_id == "compose_music":
		_compose(d)
		return []
	if not MUSIC_ACTIONS.has(action_id) or d == sim.mode.player:
		return []
	var prefer: Array = MUSIC_ACTIONS[action_id]
	var found := instrument_for(d, prefer)
	if not found.is_empty():
		start_playing(d, found)
		return []
	var far := nearest_free(d.tile, prefer)
	if far.is_empty():
		return []
	var t: Vector2i = far[0]
	var it: Dictionary = far[1]
	return [{"walk": t, "text": "Fetching the %s" % it["name"]},
		{"call": func():
			if not sim.gear.ground_at(t).has(it) or _player_of(it) != null:
				return []
			if it.get("heavy", false):
				start_playing(d, {"item": it, "tile": t, "where": "ground"})
			else:
				var r: Dictionary = sim.gear.pick_up(d, t, int(it["uid"]))
				if r["ok"]:
					start_playing(d, instrument_for(d))
			return []}]


func _compose(d) -> void:
	var mood := mood_for(d)
	var seed_value := hash([d.id, "composition", sim.total_minutes])
	var s = Gen.compose(seed_value, {"mood": mood})
	if not repertoire.has(d.id):
		repertoire[d.id] = []
	repertoire[d.id].append({"title": s.title, "seed": seed_value, "mood": mood})
	d.add_memory("Composed a piece: \"%s\"." % s.title, 0.4)
	skill[d.id] = minf(0.95, float(skill.get(d.id, 0.3)) + 0.01)


## NPCs near the music who like it and have an instrument may join in.
func _npc_joins(e: Dictionary) -> void:
	var leader = e["leader"]
	if e["members"].size() >= 6:
		return
	for d in sim.cast:
		if d == sim.mode.player or e["members"].has(d.id) or e["left"].has(d.id) or is_playing(d) or not _can_hear(d):
			continue
		if _dist(d.tile, leader.tile) > JOIN_RANGE or d.asleep:
			continue
		if not (d.activity in ["watch", "chat", "mind", ""]) or str(d.goal_key).begins_with("sleep"):
			continue
		var taste: float = d.mind.affinity_of("music") if d.mind != null else 0.0
		var chance := 0.04 + 0.1 * maxf(0.0, taste) + 0.08 * float(skill.get(d.id, 0.2))
		if leader != sim.mode.player:
			chance += 0.1 * float(d.rel_to(leader.id)["affection"])
		if rng.randf() >= chance:
			continue
		var found := instrument_for(d)
		if found.is_empty():
			# Pick up something lying close by.
			var near := nearest_free(d.tile, [], 3)
			if near.is_empty():
				continue
			if near[1].get("heavy", false):
				if _dist(near[0], d.tile) > 1.5:
					continue
				found = {"item": near[1], "tile": near[0], "where": "ground"}
			elif sim.gear.hand_of(d) == null and sim.gear.pick_up(d, near[0], int(near[1]["uid"]))["ok"]:
				found = instrument_for(d)
		if found.is_empty():
			continue
		join(e, d, found)
		return   # one at a time


## Music lovers on a pastime drift over to listen when the player plays.
func _draw_listeners(e: Dictionary) -> void:
	var leader = e["leader"]
	for d in sim.cast:
		if d == leader or e["members"].has(d.id) or e["heard"].has(d.id) or d.asleep or sim.is_night_for(d):
			continue
		var gk := str(d.goal_key)
		if not gk.begins_with("mind:") or gk == "mind:hold" or gk.begins_with("mind:join"):
			continue
		if _dist(d.tile, leader.tile) > 14 or d.mind == null or d.mind.affinity_of("music") < 0.15:
			continue
		if rng.randf() >= 0.08:
			continue
		var spot: Vector2i = sim.map.walkable_near(leader.tile + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))
		d._abort()
		d.goal_key = "mind:hold"
		d.hold_until = sim.total_minutes + 25.0
		d.plan = [{"walk": spot, "text": "Going to listen to %s" % leader.given_name},
			{"act": "watch", "mins": 20.0, "text": "Listening to %s play" % leader.given_name, "face_who": leader}]
		return


# ---------------------------------------------------------------- the sim clock

func step(m: float) -> void:
	for d in sim.cast:
		if not skill.has(d.id):
			_init_person(d)
	for e in ensembles.duplicate():
		_check_members(e)
	for e in ensembles.duplicate():
		if not ensembles.has(e):
			continue
		_effects(e, m)
		_npc_joins(e)
		if e["leader"] == sim.mode.player:
			_draw_listeners(e)
	_check_drags()
	queue_redraw()


func _can_hear(d) -> bool:
	return not (d.get("dead") == true or d.get("gone") == true or d.is_down())


## People stop when they've moved on: an NPC's pastime is over, someone walked off from a big
## instrument, an instrument left the hands, someone went down.
func _check_members(e: Dictionary) -> void:
	for id in e["members"].keys():
		var mm: Dictionary = e["members"][id]
		var d = mm["who"]
		var stop: bool = not _can_hear(d) or d.asleep
		if mm["tile"].x >= 0:
			stop = stop or _dist(mm["tile"], d.tile) > 1.5 or not sim.gear.ground_at(mm["tile"]).has(mm["item"])
		else:
			stop = stop or sim.gear.hand_of(d) != mm["item"]
		if d != sim.mode.player:
			if str(d.goal_key) != str(mm["goal"]):
				stop = true
			if d.get("fight") != null and d.fight is Dictionary and not d.fight.is_empty():
				stop = true
		if stop:
			_remove_member(e, d)
			if not ensembles.has(e):
				return


func quality(e: Dictionary) -> float:
	var s := 0.0
	for id in e["members"].keys():
		s += float(skill.get(id, 0.3))
	var n: int = maxi(1, e["members"].size())
	return clampf(s / n * (1.0 + 0.08 * (n - 1)), 0.0, 1.0)


func loudness(e: Dictionary) -> float:
	var l := float(HEAR_MIN)
	for mm in e["members"].values():
		l = maxf(l, float(Instruments.info(mm["inst"]).get("loud", 8)))
	return l


func _effects(e: Dictionary, m: float) -> void:
	var q := quality(e)
	var loud := loudness(e)
	var leader = e["leader"]
	var members: Array = e["members"].values().map(func(x): return x["who"])
	# Playing: practice, and playing together brings people closer.
	for mm in e["members"].values():
		var d = mm["who"]
		skill[d.id] = minf(0.98, float(skill.get(d.id, 0.3)) + 0.0015 * m * (1.0 - float(skill.get(d.id, 0.3))))
		if d.mind != null:
			d.mind.needs["fun"] = maxf(0.0, float(d.mind.needs.get("fun", 0.0)) - 0.01 * m)
			d.mind.feel("joy", 0.01 * m)
		for o in members:
			if o != d:
				d.add_affection(o, 0.003 * m, "I enjoyed their music")
	# Listening.
	for d in sim.cast:
		if e["members"].has(d.id) or not _can_hear(d):
			continue
		var dist := _dist(d.tile, leader.tile)
		if dist > loud:
			continue
		var taste: float = d.mind.affinity_of("music") if d.mind != null else 0.0
		if d.asleep:
			# Loud music wakes people, and they remember who did it.
			var wakes: bool = loud >= (6 if sim.is_night_for(d) else 12)
			if wakes and dist <= loud * 0.7 and not e["heard"].has(d.id) and rng.randf() < 0.05 * m * loud / 8.0:
				e["heard"][d.id] = -1
				var inst_name: String = Instruments.info(e["members"].values()[0]["inst"])["name"]
				if d != sim.mode.player and leader != d:
					d.add_grudge(leader, 0.06 if taste < 0.3 else 0.03, "kept me awake with the %s" % inst_name)
				sim.log_event("%s's %s keeps %s awake." % [sim.link(leader), inst_name, sim.link(d)], false)
			continue
		if d == sim.mode.player or d.mind == null:
			continue
		var like := q * (0.6 + taste) - (0.3 if sim.is_night_for(d) and loud >= 10 else 0.0)
		d.mind.needs["fun"] = maxf(0.0, float(d.mind.needs.get("fun", 0.0)) - 0.004 * m * maxf(0.0, like))
		if e["mood"] == "sad":
			d.mind.feel("grief", 0.004 * m)
		if like > 0.1:
			d.mind.feel("joy", 0.006 * m * like)
		elif like < -0.1:
			d.mind.feel("anger", 0.004 * m)
		if not e["heard"].has(d.id):
			e["heard"][d.id] = like
			var inst_names: Array = []
			for mm in e["members"].values():
				inst_names.append(Instruments.info(mm["inst"])["name"])
			d.add_memory("Heard %s play \"%s\" (%s)." % [leader.short_name(), e["title"], ", ".join(PackedStringArray(inst_names))], 0.15 + 0.3 * absf(like))
			if d.mind != null and leader.get("id") != null:
				d.mind.learn_interest(leader.id, "music")
			for p in members:
				if like > 0.0:
					d.add_affection(p, 0.04 * like, "played something I liked")
			if rng.randf() < 0.35:
				d.say(_reaction(like, taste))
			if like > 0.25 and dist <= 6:
				e["applause"] = int(e["applause"]) + 1


func _reaction(like: float, taste: float) -> String:
	var good := ["Ah... like water over stones.", "Play it again!", "My grandmother sang this one.", "So beautiful my rice is cold.",
		"The birds are stop to listen.", "This is make me homesick."]
	var meh := ["Hm. Not bad.", "Is that the right note?", "Somebody is still learning.", "Keep practise, keep practise."]
	var bad := ["Please. My ears.", "Is a cat being stepped on?", "Not again with the music.", "Even the ghosts are leaving."]
	var pool: Array = good if like > 0.3 else (meh if like > -0.05 else bad)
	if taste < -0.3:
		pool = bad
	return pool[rng.randi_range(0, pool.size() - 1)]


# ---------------------------------------------------------------- dragging big instruments

func start_drag(d, t: Vector2i, uid: int) -> String:
	if _dist(d.tile, t) > 1.5:
		return "You need to be next to it."
	if sim.gear.hand_of(d) != null:
		return "Your hands are full (%s). Put it down first." % sim.gear.a_name(sim.gear.hand_of(d))
	for it in sim.gear.ground_at(t):
		if int(it["uid"]) == uid:
			if _player_of(it) != null:
				return "Someone is playing it."
			stop_drag(d)
			stop_playing(d)
			drags[d.id] = {"item": it, "tile": t, "prev": d.tile}
			return "You take hold of the %s and drag it along behind you." % it["name"]
	return "It isn't there any more."


func stop_drag(d) -> String:
	if not drags.has(d.id):
		return ""
	var it: Dictionary = drags[d.id]["item"]
	drags.erase(d.id)
	return "You let go of the %s." % it["name"]


func dragging(d):
	return drags[d.id]["item"] if drags.has(d.id) else null


## Called by main.on_step: whatever is being dragged follows into the tile just left.
func on_step(d, t: Vector2i) -> void:
	if not drags.has(d.id):
		return
	var g: Dictionary = drags[d.id]
	var prev: Vector2i = g["prev"]
	g["prev"] = t
	if prev == t or prev == g["tile"] or not sim.map.walkable(prev):
		return
	var it: Dictionary = g["item"]
	var list: Array = sim.gear.ground_at(g["tile"])
	if not list.has(it):
		drags.erase(d.id)
		return
	list.erase(it)
	if list.is_empty():
		sim.gear.ground.erase(g["tile"])
	sim.gear._to_ground(prev, it)
	g["tile"] = prev


func _check_drags() -> void:
	for id in drags.keys():
		var d = sim.by_id.get(id, null)
		var g: Dictionary = drags[id]
		if d == null or not _can_hear(d) or _dist(d.tile, g["tile"]) > 2.5 or sim.gear.hand_of(d) != null:
			drags.erase(id)


# ---------------------------------------------------------------- the player

## Journaled player commands (play_mode act("music", [...])).
func player_cmd(p, a: Array) -> String:
	var msg := ""
	match str(a[0]):
		"midi":
			var found := _found_from_args(p, a, 2)
			var r := Midi.load_file(str(a[1]))
			if not r["ok"]:
				return r["error"]
			var score = r["score"]
			msg = start_playing(p, found, score)
			if msg == "":
				msg = "You play \"%s\" (%d part%s, %d:%02d)." % [score.title, score.parts.size(), "" if score.parts.size() == 1 else "s", int(score.length) / 60, int(score.length) % 60]
		"tune":
			var found2 := _found_from_args(p, a, 2)
			msg = start_playing(p, found2, null, str(a[1]) if a.size() > 1 else "")
			if msg == "":
				msg = "You play \"%s\" by ear." % ensemble_of(p)["title"]
		"join":
			for e in ensembles:
				if int(e["id"]) == int(a[1]):
					msg = join(e, p, _found_from_args(p, a, 2))
					if msg == "":
						msg = "You join in. The parts are shared out again."
		"stop":
			stop_playing(p)
		"drag":
			msg = start_drag(p, Vector2i(int(a[1]), int(a[2])), int(a[3]))
		"let_go":
			msg = stop_drag(p)
	return msg


## Which instrument a command means: args [.., x, y, uid] name a big one on the ground; none: in hand.
func _found_from_args(p, a: Array, at: int) -> Dictionary:
	if a.size() >= at + 3:
		var t := Vector2i(int(a[at]), int(a[at + 1]))
		for it in sim.gear.ground_at(t):
			if int(it["uid"]) == int(a[at + 2]) and _dist(p.tile, t) <= 1.5 and _player_of(it) == null:
				return {"item": it, "tile": t, "where": "ground"}
		return {}
	var h = sim.gear.hand_of(p)
	return {"item": h, "where": "hand"} if is_instrument(h) else {}


## Opens the Windows Explorer file picker for a MIDI file. on_ground: [x, y, uid] or [].
func pick_midi(on_ground: Array) -> void:
	_pending_dialog = {"ground": on_ground}
	if dialog == null:
		dialog = FileDialog.new()
		dialog.use_native_dialog = true
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		dialog.title = "Choose a MIDI song to play"
		dialog.filters = PackedStringArray(["*.mid, *.midi ; MIDI songs"])
		dialog.file_selected.connect(_on_midi_chosen)
		add_child(dialog)
	if last_dir == "":
		last_dir = OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if last_dir != "":
		dialog.current_dir = last_dir
	dialog.popup_centered_ratio(0.6)


func _on_midi_chosen(path: String) -> void:
	last_dir = path.get_base_dir()
	var args: Array = ["midi", path]
	args.append_array(_pending_dialog.get("ground", []))
	var msg = sim.mode.act("music", args)
	if msg is String and msg != "" and sim.mode.has_method("_toast"):
		sim.mode._toast(msg)


# ---------------------------------------------------------------- drawing: notes over the players

func _process(delta: float) -> void:
	_t += delta
	if not ensembles.is_empty():
		queue_redraw()


func _draw() -> void:
	for e in ensembles:
		for mm in e["members"].values():
			var d = mm["who"]
			if not is_instance_valid(d):
				continue
			var base: Vector2 = to_local(d.global_position) + Vector2(6, -34)
			var col: Color = Instruments.info(mm["inst"])["colour"].lightened(0.35)
			for k in 2:
				var ph := fmod(_t * 0.6 + k * 0.5 + d.id * 0.37, 1.0)
				var p := base + Vector2(sin(ph * TAU + k) * 4.0 + k * 7.0, -ph * 16.0)
				var a := 1.0 - ph
				draw_circle(p, 2.2, Color(col, a))
				draw_line(p + Vector2(2.0, 0), p + Vector2(2.0, -6), Color(col, a), 1.0)
				if k == 1:
					draw_line(p + Vector2(2.0, -6), p + Vector2(5.0, -4), Color(col, a), 1.0)
