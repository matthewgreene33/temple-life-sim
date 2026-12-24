extends SceneTree
## Plays one whole Season headlessly and reports what a person would otherwise have to watch for:
## broken invariants, slow minutes, fires and whether anyone fought them, repeated lines, and
## whether a save made half way through loads back and then carries on exactly the same.
## tools/season_playtest.py runs many of these and sums them up.
##
##   godot --headless --path . -s res://tools/season_playtest.gd -- --seed=N --out=report.json
##     --size=small|medium|large  --years=N (history)  --elder=NAME (play a hand-made Elder)
##     --play      play mode with a random but seeded player at the keys (default: watch)
##     --stir      nudge a lamp fire, a beast, a raid and a poisoning into the Season
##     --old-fire   no well buckets, gong or dash through flames (as saves made before them play)
##     --no-save   skip the save/load check
##     --days=N    stop early
##     --feed=PATH also write the whole feed as text

const H := preload("res://tests/lib/sim_harness.gd")
const MainScript := preload("res://scripts/main.gd")
const SeasonSave := preload("res://scripts/save/season_save.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const PlayMode := preload("res://scripts/watch/play_mode.gd")
const SeasonDirector := preload("res://scripts/season_director.gd")

const SLOW_MS := 250.0      # a single game minute this slow is a visible hitch

var opt := {"seed": 423701, "size": "large", "years": 20, "elder": "", "play": false, "stir": false,
	"save": true, "old-fire": false, "days": 40, "out": "", "feed": ""}
var report := {"problems": [], "slow": [], "fires": [], "days": []}
var seen_problems := {}
var feed: Array = []       # every line of the run, plain
var last_n := 0
var re := RegEx.new()
var fuzz := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _parse() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=")
		var key := kv[0]
		if key == "play" or key == "stir" or key == "old-fire":
			opt[key] = true
		elif key == "no-save":
			opt.save = false
		elif opt.has(key) and kv.size() > 1:
			opt[key] = int(kv[1]) if opt[key] is int else kv[1]


func _problem(kind: String, detail: String, sim) -> void:
	if seen_problems.has(kind):
		seen_problems[kind].count += 1
		return
	var row := {"kind": kind, "detail": detail, "count": 1, "day": sim.day(), "time": sim.fmt_time(sim.minute_of_day())}
	seen_problems[kind] = row
	report.problems.append(row)
	print("PROBLEM %s day %d %s: %s" % [kind, row.day, row.time, detail])


func _setup_game() -> void:
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = opt.seed
	GameSetup.temple_size = opt.size
	GameSetup.history_years = opt.years
	GameSetup.start_watch = not opt.play
	if str(opt.elder) != "":
		var c: Dictionary = GameSetup.blank_character()
		var parts: PackedStringArray = str(opt.elder).split(" ")
		c["surname"] = parts[0]
		c["given_name"] = parts[1] if parts.size() > 1 else ""
		c["role"] = "elder"
		GameSetup.characters.append(GameSetup.normalised(c))
		GameSetup.play_as = 0


func _start() -> Node:
	var sim = H.MainScene.instantiate()
	sim.season_seed = opt.seed
	sim.persist = false
	sim.set("_next_seed", 0)
	SeasonDirector.history.clear()
	sim.fire_buckets_enabled = not opt["old-fire"]
	root.add_child(sim)
	sim.speed_index = 0
	# The player's own spars and duels wait for the battle screen, which nobody here will play.
	# Without it they are fought out by the simulation, as they are while a save loads.
	sim.battle_sim.queue_free()
	sim.battle_sim = null
	return sim


## A player who walks about, talks, sweeps and now and then steals, chosen by a seeded stream.
func _act(sim) -> void:
	var m = sim.mode
	var p = m.player
	if p == null or p.dead or p.gone:
		return
	if not sim.conversations.active.is_empty():
		var answers: Array = sim.conversations.quick_replies()
		if answers.is_empty() or fuzz.randf() < 0.3:
			m.act("conversation_leave")
		else:
			var a: Dictionary = answers[fuzz.randi_range(0, answers.size() - 1)]
			m.say_line({"ideas": [a.idea], "tone": a.tone, "volume": 1, "all": false})
		return
	if sim.cast.size() < 2:
		return
	var who = sim.cast[fuzz.randi_range(0, sim.cast.size() - 1)]
	if who == p:
		return
	match fuzz.randi_range(0, 5):
		0:
			var t := Vector2i(p.tile.x + fuzz.randi_range(-8, 8), p.tile.y + fuzz.randi_range(-8, 8))
			if sim.map.walkable(t):
				m._order({"kind": "walk", "tile": t})
		1, 2:
			m._order({"kind": "talk", "who": who})
		3:
			m.act("broom", [fuzz.randf() < 0.5])
		4:
			m._order({"kind": "call", "who": who, "cmd": ["pickpocket", who.id]})
		5:
			m._order({"kind": "call", "tile": who.bed_tile, "cmd": ["search_chest", who.id]})


func _stir(sim) -> void:
	var at := {600: "main:lamp", 1440 + 700: "main:beast", 2 * 1440 + 1300: "main:raid", 3 * 1440 + 400: "main:poison",
		4 * 1440 + 1380: "main:lamp"}
	if at.has(sim.steps):
		sim.mode.act("nudge", [at[sim.steps]])


func _count_item(item, seen: Dictionary, sim) -> void:
	if item == null or not item.has("uid"):
		return
	if seen.has(item.uid):
		_problem("duplicate_item", "uid %s %s" % [item.uid, item.get("name", "")], sim)
	seen[item.uid] = true
	for pocket in item.get("pockets", []):
		_count_item(pocket, seen, sim)
	_count_item(item.get("sword"), seen, sim)


## Things that must hold at the end of every game minute.
func _check(sim) -> void:
	var down := 0
	for d in sim.cast:
		if not H.in_bounds(d.tile):
			_problem("off_map", "%s at %s" % [d.short_name(), d.tile], sim)
		for need in ["hunger", "energy"]:
			var v: float = d.get(need)
			if is_nan(v) or v < -0.001 or v > 1.001:
				_problem("bad_" + need, "%s %s" % [d.short_name(), v], sim)
		if is_nan(d.mood) or is_nan(d.health()):
			_problem("nan", d.short_name(), sim)
	if sim.total_minutes as int % 60 != 0:
		return
	var seen := {}
	for slots in [sim.gear.hands, sim.gear.offhands, sim.gear.robes]:
		for id in slots:
			_count_item(slots[id], seen, sim)
	for t in sim.gear.ground:
		for it in sim.gear.ground[t]:
			_count_item(it, seen, sim)
	for t in sim.gear.containers:
		for it in sim.gear.containers[t].items:
			_count_item(it, seen, sim)
	# Somebody down, hungry or exhausted for half a day is a system that stopped caring for them.
	for d in sim.cast:
		for stuck in [["down", d.is_down()], ["starving", d.hunger <= 0.02], ["exhausted", d.energy <= 0.02]]:
			var key := "%s:%d" % [stuck[0], d.id]
			if not stuck[1]:
				seen_problems.erase("since:" + key)
				continue
			var since: int = seen_problems.get_or_add("since:" + key, sim.total_minutes as int)
			if sim.total_minutes - since >= 720:
				_problem("long_" + stuck[0], "%s for 12 hours, doing '%s' (%s)" % [d.short_name(), d.activity, d.goal_key], sim)


func _drain(sim) -> void:
	for e in sim.feed:
		if int(e["n"]) <= last_n:
			continue
		last_n = int(e["n"])
		feed.append(re.sub(e["text"], "", true))


## Each outbreak: when and where it began, what lit it, how long it burned and who fought it.
var fire: Dictionary = {}
var smoke_rooms := {}
func _watch_fire(sim) -> void:
	var env = sim.env
	var burning: int = env.fire_count()
	if burning > 0:
		if fire.is_empty():
			var t: Vector2i = env.burning_tiles()[0]
			fire = {"day": sim.day(), "time": sim.fmt_time(sim.minute_of_day()), "start": sim.total_minutes,
				"room": sim.map.room_at(t), "peak": 0, "fighters": {}, "line": ""}
		fire.peak = maxi(fire.peak, burning)
		for d in sim.cast:
			if d.goal_key.begins_with("env:") and env.job_by_id(int(d.goal_key.substr(4))).get("type", "") == "fight_fire":
				fire.fighters[d.short_name()] = true
	elif not fire.is_empty():
		_close_fire(sim, true)
	if sim.total_minutes as int % 10 != 0:
		return
	for id in sim.map.rooms:
		if id == "courtyard":
			continue
		var r: Rect2i = sim.map.rooms[id]["rect"]
		var smoke: float = env.smoke_at(r.get_center())
		if smoke < env.SMOKE_THICK:
			continue
		var row: Dictionary = smoke_rooms.get_or_add(id, {"first_day": sim.day(), "first_time": sim.fmt_time(sim.minute_of_day()),
			"minutes": 0, "peak": 0.0, "lit_sources": {}, "burning": false})
		row.minutes += 10
		row.peak = maxf(row.peak, smoke)
		row.burning = row.burning or burning > 0
		for s in env.sources:
			if s["lit"] and r.has_point(s["tile"]):
				row.lit_sources[s["type"]] = true


func _close_fire(sim, out: bool) -> void:
	fire.minutes = int(sim.total_minutes - fire.start)
	fire.out = out
	fire.fighters = fire.fighters.keys()
	report.fires.append(fire)
	fire = {}


## The same sentence with the names and numbers taken out, so near-copies count together.
func _repeats(sim) -> Array:
	var names: Array = []
	for d in sim.cast:
		names.append_array(d.full_title().split(" "))
		names.append_array(d.short_name().split(" "))
	names = names.filter(func(n): return n.length() > 1)
	names.sort_custom(func(a, b): return a.length() > b.length())
	var strip := RegEx.new()
	strip.compile("^(\\(secret\\) )?Day \\d+ [0-9:]+( [ap]\\.?m\\.?)?\\s+")
	var word := RegEx.new()
	word.compile("\\b(%s)\\b" % "|".join(PackedStringArray(names)))
	var digits := RegEx.new()
	digits.compile("\\d+")
	var count := {}
	var example := {}
	for line in feed:
		var body: String = strip.sub(line, "")
		var key: String = digits.sub(word.sub(body, "_", true), "#", true)
		count[key] = count.get(key, 0) + 1
		example[key] = body
	var keys: Array = count.keys().filter(func(k): return count[k] >= 8)
	keys.sort_custom(func(a, b): return count[a] > count[b])
	return keys.slice(0, 25).map(func(k): return {"n": count[k], "like": example[k], "key": k})


func _run() -> void:
	re.compile("\\[[^\\]]*\\]")
	_parse()
	fuzz.seed = int(opt.seed) * 7 + 3
	_setup_game()
	PlayMode.start_watch = not opt.play
	var t0 := Time.get_ticks_msec()
	var sim = _start()
	report.options = opt
	report.setup_ms = Time.get_ticks_msec() - t0
	report.length_days = sim.season.length_days
	report.focus = str(sim.focus.get("name", ""))
	report.cast = sim.cast.map(func(d): return "%s (%s)" % [d.full_title(), d.role])
	report.annals = sim.annals.size()
	var save_at: int = int(sim.season.length_days) * 1440 / 2
	var saved := {}
	var day_ms := 0.0
	var day: int = sim.day()
	while not sim.season.ended and sim.day() <= mini(int(opt.days), int(sim.season.length_days) + 2):
		if opt.play and sim.steps % 45 == 0:
			_act(sim)
		if opt.stir:
			_stir(sim)
		var s := Time.get_ticks_usec()
		sim._sim_step(1.0)
		var ms := float(Time.get_ticks_usec() - s) / 1000.0
		day_ms += ms
		if ms >= SLOW_MS and report.slow.size() < 40:
			report.slow.append({"day": sim.day(), "time": sim.fmt_time(sim.minute_of_day()), "ms": snappedf(ms, 1.0)})
		_check(sim)
		_watch_fire(sim)
		_drain(sim)
		if sim.day() != day:
			report.days.append({"day": day, "ms": snappedf(day_ms, 1.0), "nodes": sim.get_tree().get_node_count(),
				"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "mem_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)})
			print("day %d done in %.1f s" % [day, day_ms / 1000.0])
			day = sim.day()
			day_ms = 0.0
		if opt.save and saved.is_empty() and sim.steps >= save_at:
			saved = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(sim)))   # through JSON, as on disk
	if not fire.is_empty():
		_close_fire(sim, false)
	report.smoke = smoke_rooms
	report.ended = sim.season.ended
	report.ending = sim.season.ending
	report.end_day = sim.day()
	report.minutes = sim.steps
	report.people_left = sim.cast.size()
	report.lines = feed.size()
	report.repeats = _repeats(sim)
	var end_check: String = SeasonSave.fingerprint(sim)
	report.fingerprint = end_check   # equal fingerprints and feeds mean a change played the same Season
	var end_steps: int = sim.steps
	var end_feed := H.plain_feed(sim)
	if str(opt.feed) != "":
		var f := FileAccess.open(opt.feed, FileAccess.WRITE)
		f.store_string("\n".join(PackedStringArray(feed)))
		f.close()
	H.stop(sim)
	if not saved.is_empty():
		report.save = _reload(saved, end_steps, end_check, end_feed)
	if str(opt.out) != "":
		var f := FileAccess.open(opt.out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report, " "))
		f.close()
	print("DONE seed=%d day=%d ended=%s problems=%d" % [opt.seed, report.end_day, report.ended, report.problems.size()])
	quit()


## Load the half-way save, then play on to where the first run stopped: both must agree.
func _reload(data: Dictionary, end_steps: int, end_check: String, end_feed: Array) -> Dictionary:
	var out := {"at_step": int(data.steps), "bytes": JSON.stringify(data).length()}
	var t0 := Time.get_ticks_msec()
	GameSetup.reset()
	MainScript._pending_load = data
	var sim = _start()
	while sim.replaying:
		sim._replay_chunk()
	out.load_ms = Time.get_ticks_msec() - t0
	out.loads_same = SeasonSave.fingerprint(sim) == str(data.check)
	# The journal of a finished run holds nothing after the save except the player's own choices,
	# which this reload cannot make again, so only an untouched Season can be compared to the end.
	if not opt.play and not opt.stir:
		sim.speed_index = 0
		while sim.steps < end_steps and not sim.season.ended:
			sim._sim_step(1.0)
		out.carries_on_same = SeasonSave.fingerprint(sim) == end_check
		var now := H.plain_feed(sim)
		for i in mini(now.size(), end_feed.size()):
			if now[i] != end_feed[i]:
				out.first_difference = {"first_run": end_feed[i], "after_load": now[i]}
				break
	H.stop(sim)
	return out
