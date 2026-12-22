extends RefCounted
## What the world remembers between Seasons, saved to disk (systems-map.md §18).
## Your character never carries over. The world does: the relic pool, the ruins, the
## list of past Seasons, and the "Build on the ruins" setting.
##
##   var mem = WorldMemory.load_from()                 # or WorldMemory.new() for a fresh world
##   var start = mem.begin_season(rng, season_name)    # relics and ruins for the new temple
##   ... play the Season, with an ItemWorld ...
##   mem.end_season(world, temple_name, scorched, graves, statues)
##   mem.save_to()
##
## Other systems can stash their own cross-Season data under `extra[<key>]` (chronicle, pantheon...).

const RelicPool = preload("res://scripts/items/relic_pool.gd")
const Ruins = preload("res://scripts/items/ruins.gd")

const SAVE_PATH := "user://world/world_memory.json"
const VERSION := 1

var seasons_played := 0
var season_names: Array = []
var build_on_ruins := false           # the optional setting; off by default
var relics = RelicPool.new()
var ruins = Ruins.new()
var extra := {}
var recovered_from := ""   # set when the file on disk was unreadable and was kept as .bad


## Starts a Season. Returns {season, relics: [{item, mode, text}], ruins: {...}}.
## Relics left at the old site come back as "dug_up" when the temple is built on the ruins.
func begin_season(rng: RandomNumberGenerator, season_name: String, want_focus: bool = false) -> Dictionary:
	var season := seasons_played + 1
	var plan: Dictionary = ruins.plan_new_season(rng, build_on_ruins)
	var drawn: Array = []
	# Eternal things left at the ruins are found first, if we build there.
	if plan["placement"] == "on":
		for rid in plan["relic_ids"]:
			var i: int = relics._find(str(rid))
			if i == -1 or relics.entries[i]["in_play"] or relics.entries[i]["lost"]:
				continue
			# Temporarily make it the only candidate so draw() handles it the normal way.
			var others: Array = []
			for e in relics.entries:
				if e != relics.entries[i] and not e["in_play"]:
					e["in_play"] = true
					others.append(e)
			var got: Array = relics.draw(rng, season, season_name, 1)
			for e in others:
				e["in_play"] = false
			for g in got:
				g["mode"] = "dug_up"
				g["text"] = "Digging in the old ruins, builders find %s, right where it was left." % g["item"].display_name()
			drawn.append_array(got)
	drawn.append_array(relics.draw(rng, season, season_name, -1, want_focus))
	return {"season": season, "relics": drawn, "ruins": plan}


## Ends a Season: syncs relics that were in play, offers this Season's candidates to the pool,
## and records the ruins. Returns the Items that became Eternal this Season.
## graves / statues: see ruins.gd record_season.
func end_season(world, temple_name: String, scorched: bool = false, graves: Array = [], statues: Array = [],
		notes: Array = []) -> Array:
	relics.sync_back(world)
	var newly: Array = relics.consider(world.eternal_candidates(), world.season, world.season_name)
	# Eternal objects still lying at the temple (not carried off) stay with the ruins.
	var left: Array = []
	for e in relics.entries:
		var it = world.get_item(str(e["item"]["id"]))
		if it == null or it.destroyed:
			continue
		if it.holder == "" or world.holder_person(it) == -1:
			left.append(it.id)
	ruins.record_season(world.season, world.season_name, temple_name, scorched, graves, statues, left, notes)
	seasons_played = maxi(seasons_played, world.season)
	season_names.append(world.season_name)
	return newly


# ---------------------------------------------------------------- disk

func to_dict() -> Dictionary:
	return {"version": VERSION, "seasons_played": seasons_played, "season_names": season_names.duplicate(),
		"build_on_ruins": build_on_ruins, "relics": relics.to_dict(), "ruins": ruins.to_dict(),
		"extra": extra.duplicate(true)}


static func from_dict(d: Dictionary):
	var m = load("res://scripts/items/world_memory.gd").new()
	m.seasons_played = int(d.get("seasons_played", 0))
	m.season_names = Array(d.get("season_names", [])).duplicate()
	m.build_on_ruins = bool(d.get("build_on_ruins", false))
	m.relics = RelicPool.from_dict(d.get("relics", {}))
	m.ruins = Ruins.from_dict(d.get("ruins", {}))
	m.extra = Dictionary(d.get("extra", {})).duplicate(true)
	return m


func save_to(path: String = SAVE_PATH) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var mkdir := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if mkdir != OK:
		return mkdir
	var tmp := absolute + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		return write_error
	# The relative DirAccess rename failed for the real nested user://world
	# directory on a clean headless Season. Use the same absolute replacement
	# as the Season save, without deleting the prior history first.
	return DirAccess.rename_absolute(tmp, absolute)


## Loads the saved world, or returns a fresh one if there is none (or it is unreadable).
static func load_from(path: String = SAVE_PATH):
	var Self = load("res://scripts/items/world_memory.gd")
	if not FileAccess.file_exists(path):
		return Self.new()
	var text := FileAccess.get_file_as_string(path)
	var data = load("res://scripts/save/season_save.gd").parse(text)
	if typeof(data) != TYPE_DICTIONARY:
		# Never overwrite history we can't read: keep the file as .bad, then start fresh.
		var m = Self.new()
		m.recovered_from = load("res://scripts/save/season_save.gd").quarantine(path)
		return m
	return Self.from_dict(data)


## Just the setting, for an options menu.
static func set_build_on_ruins(on: bool, path: String = SAVE_PATH) -> void:
	var m = load_from(path)
	m.build_on_ruins = on
	m.save_to(path)
