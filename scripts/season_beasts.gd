extends RefCounted
## Each Season's own Great Beasts, freshly rolled from its seed and rendered by the Monster
## Builder's art generators (tools/monster_builder/season_beasts.py), so no two Seasons share a
## fixed set of beasts.
##
## main.gd calls start() when a Season begins (or is loaded): it runs the builder's Python in the
## background, which writes finished beasts one by one to user://season_beasts/<seed>/<id>/.
## beast_encounter.gd takes them in order as they become ready; until one is ready it falls back
## to the game's own generator. A save records which beast each arrival used (the whole spec), so a
## replayed save meets the same beasts whatever has rendered by then.

const D = preload("res://scripts/beast_data.gd")
const Beast = preload("res://scripts/beast.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")

const ROOT := "user://season_beasts"
## Serpents rendered with the new engine that ship with the game (make_starter_serpents.py): the
## first beast of a Season, and any serpent that comes before this Season's own beasts are ready,
## wear one of these instead of the old layered sprite.
const STARTERS := "res://assets/generated/starter_beasts"
## How many beasts to render per Season (a Season sees two to four new ones).
const COUNT := 6
## Seasons whose rendered beasts are kept on disk; older ones are deleted when a Season starts.
const KEEP_SEASONS := 6

static var _pid := -1
static var _started_for := 0


static func dir_for(season_seed: int) -> String:
	return "%s/%d" % [ROOT, season_seed]


## Starts rendering this Season's beasts in the background, unless they are all there already.
## Headless runs (tests, tools) never start it unless forced.
static func start(season_seed: int, force := false) -> bool:
	if season_seed == 0 or _started_for == season_seed:
		return false
	if DisplayServer.get_name() == "headless" and not force:
		return false
	_prune(season_seed)
	if ready_list(season_seed).size() >= COUNT:
		return false
	var cmd := _python_command()
	if cmd.is_empty():
		push_warning("Season beasts: no Monster Builder found, so beasts come from the game's own generator.")
		return false
	DirAccess.make_dir_recursive_absolute(dir_for(season_seed))
	var args: PackedStringArray = cmd.slice(1)
	args.append_array(["--seed", str(season_seed), "--count", str(COUNT),
		"--out", ProjectSettings.globalize_path(dir_for(season_seed))])
	_pid = OS.create_process(cmd[0], args)
	if _pid <= 0:
		push_warning("Season beasts: could not start %s" % cmd[0])
		return false
	_started_for = season_seed
	return true


## [python, script] for the Monster Builder: the one packaged beside the game (Windows build),
## else the repository's copy with a system Python (running from the editor).
static func _python_command() -> PackedStringArray:
	var here := OS.get_executable_path().get_base_dir()
	var packaged_py := here.path_join("MonsterBuilder/python/python.exe")
	var packaged_app := here.path_join("MonsterBuilder/app/season_beasts.py")
	if FileAccess.file_exists(packaged_py) and FileAccess.file_exists(packaged_app):
		return PackedStringArray([packaged_py, packaged_app])
	var script := ProjectSettings.globalize_path("res://tools/monster_builder/season_beasts.py")
	if not OS.has_feature("editor") or not FileAccess.file_exists(script):
		return PackedStringArray()
	for py in (["python", "py"] if OS.get_name() == "Windows" else ["python3", "python"]):
		var out := []
		if OS.execute(py, ["-c", "import numpy, scipy, PIL"], out, true) == 0:
			return PackedStringArray([py, script])
	return PackedStringArray()


## The finished beasts of a Season, in the order they were rolled: [{game spec}].
static func ready_list(season_seed: int) -> Array:
	var out: Array = []
	for i in COUNT:
		var spec := load_spec(season_seed, "season_%d_%d" % [season_seed, i])
		if not spec.is_empty():
			out.append(spec)
	return out


## One finished beast's game spec, with its art path and the fight stats the builder leaves to the
## game (size, aspects, mind) rolled from its own seed. {} if it isn't finished.
static func load_spec(season_seed: int, id: String) -> Dictionary:
	var dir := "%s/%s" % [dir_for(season_seed), id]
	var p := dir + "/monster.json"
	if not FileAccess.file_exists(p) or not FileAccess.file_exists(dir + "/sheet.png"):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (data is Dictionary) or not (data.get("game") is Dictionary):
		return {}
	var g: Dictionary = data["game"]
	g["id"] = id
	g["art"] = dir
	g["season_beast"] = true
	g["seed"] = int(g.get("seed", absi(hash(id)) % 2000000000 + 1))
	_roll_stats(g)
	return g


## This Season's ready-made serpents: [{game spec}], one per bundled starter, each with its own
## seed (so its name and fight stats) derived from the Season's seed. The art is shared by every
## Season; the beast wearing it is not.
static func starters(season_seed: int) -> Array:
	var out: Array = []
	var d := DirAccess.open(STARTERS)
	if d == null:
		return out
	var subs: Array = Array(d.get_directories())
	subs.sort()
	for i in subs.size():
		var dir := "%s/%s" % [STARTERS, subs[i]]
		var p := dir + "/monster.json"
		if not FileAccess.file_exists(p):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(p))
		if not (data is Dictionary) or not (data.get("game") is Dictionary):
			continue
		var g: Dictionary = (data["game"] as Dictionary).duplicate(true)
		g["id"] = "starter_%d_%s" % [season_seed, subs[i]]
		g["art"] = dir
		g["base"] = "serpent"
		g["season_beast"] = true
		g["starter"] = true
		g["seed"] = absi(hash("%d/%s" % [season_seed, subs[i]])) % 2000000000 + 1
		_roll_stats(g)
		out.append(g)
	return out


## New-art clothes for a beast from the game's own generator: the pictures of a ready-made serpent,
## Great Cat or Great Ape, worn under this seed's own name. {} for bodies with no ready-made art.
## Depends only on the seed, so the same seed always looks the same.
static func dressed(seed_value: int, base: String) -> Dictionary:
	var pool: Array = []
	if base == "serpent":
		pool = starters(seed_value)
	elif base in ["cat", "ape"]:
		pool = CustomMonsters.list_bundled().filter(func(m): return str(m.get("base", "")) == base and str(m.get("art", "")) != "")
	if pool.is_empty():
		return {}
	var g: Dictionary = (pool[absi(seed_value) % pool.size()] as Dictionary).duplicate(true)
	g.erase("name")
	g.erase("bundled")
	g["id"] = "dressed_%d" % seed_value
	g["seed"] = seed_value
	return g


## The ready-made serpent for this Season's first beast: small, dull and with one aspect, like the
## old generator's first beast, so players learn the shape. {} if no starter ships.
static func first_beast(season_seed: int) -> Dictionary:
	var all := starters(season_seed)
	if all.is_empty():
		return {}
	var g: Dictionary = all[absi(season_seed) % all.size()]
	g["size"] = D.SIZES.keys()[0]
	g["intelligence"] = "dumb"
	g["aspects"] = (g["aspects"] as Array).slice(0, 1)
	g["first"] = true
	return g


static func _roll_stats(g: Dictionary) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(g["seed"]) ^ 0x5EA5B
	if not D.SIZES.has(str(g.get("size", ""))):
		g["size"] = Beast._weighted(r, D.SIZES, "weight")
	if not g.has("aspects"):
		var pool: Array = D.ASPECTS.keys()
		var picked: Array = []
		for _i in r.randi_range(1, 3):
			var k: String = pool[r.randi_range(0, pool.size() - 1)]
			var rare: float = float(D.ASPECTS[k].get("rare", 1.0))
			if rare < 1.0 and pool.size() > 1 and r.randf() > rare:
				pool.erase(k)
				k = pool[r.randi_range(0, pool.size() - 1)]
			pool.erase(k)
			picked.append(k)
		g["aspects"] = picked
	if not D.INTELLIGENCE.has(str(g.get("intelligence", ""))):
		g["intelligence"] = Beast._weighted_int(r, D.INTELLIGENCE)


## Deletes rendered beasts of older Seasons, keeping the newest few (and this one).
static func _prune(keep_seed: int) -> void:
	var d := DirAccess.open(ROOT)
	if d == null:
		return
	var seasons: Array = []
	for sub in d.get_directories():
		if sub == str(keep_seed):
			continue
		var t := FileAccess.get_modified_time("%s/%s/season_%s_0/monster.json" % [ROOT, sub, sub])
		seasons.append([t, sub])
	seasons.sort_custom(func(a, b): return a[0] > b[0])
	for i in range(KEEP_SEASONS - 1, seasons.size()):
		_remove_tree("%s/%s" % [ROOT, seasons[i][1]])


static func _remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for sub in d.get_directories():
		_remove_tree(path.path_join(sub))
	for f in d.get_files():
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
