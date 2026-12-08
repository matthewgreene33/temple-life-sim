extends RefCounted
## Saving and loading a Season in progress (one slot, plus autosaves at dawn and on quit).
##
## A Season is generated from its seed and then driven only by the clock and by what the player
## does, so a save is small: the seeds, the world memory the Season began with, how many minutes
## have passed, and the player's input journal (watch/play_mode.gd act()). Loading builds the
## same temple from the seed and replays the journal minute by minute (main.gd _replay_chunk).
## A fingerprint taken at save time checks the replay arrived at the same place.
##
## Bad files are never deleted or overwritten: an unreadable save is renamed to *.bad and kept,
## so nothing is lost if it can be repaired by hand later.

const PATH := "user://saves/season.json"
const VERSION := 1
const GameSetup = preload("res://scripts/game_setup.gd")


static func snapshot(sim) -> Dictionary:
	var mode = sim.mode
	var k = mode.knowledge
	var people := {}
	for id in k.people.keys():
		people[str(id)] = k.people[id].duplicate()
	return {
		"version": VERSION,
		"elder_duties_enabled": sim.elder_duties_enabled,
		"fullplay_rules": sim.fullplay_rules,
		"carried_poison_rules": sim.carried_poison_rules,
		"required_medicine_hall": sim.required_medicine_hall,
		"rescue_transport_enabled": sim.rescue_transport_enabled,
		"drag_rules_enabled": sim.drag_rules_enabled,
		"contested_drag_enabled": sim.contested_drag_enabled,
		"emergency_rescue_enabled": sim.emergency_rescue_enabled,
		"drag_distress_enabled": sim.drag_distress_enabled,
		"escort_meetings_enabled": sim.escort_meetings_enabled,
		"escort_encounters_enabled": sim.escort_encounters_enabled,
		"player_escorts_enabled": sim.player_escorts_enabled,
		"conversations_enabled": sim.conversations_enabled,
		"witness_conversations_enabled": sim.witness_conversations_enabled,
		"interest_conversations_enabled": sim.interest_conversations_enabled,
		"social_threads_enabled": sim.social_threads_enabled,
		"temple_resilience_enabled": sim.temple_resilience_enabled,
		"label": label_for(sim),
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"season_seed": sim.season_seed,
		"world_seed": sim.world_seed,
		"generate_temple": sim.generate_temple,
		"start_watch": sim.began_watch,
		"steps": sim.steps,
		"total_minutes": sim.total_minutes,
		"world_memory": sim.world_memory_start.duplicate(true),
		"inputs": mode.inputs.duplicate(true),
		"knowledge": {"people": people, "visited": k.visited.duplicate()},
		"camera": [sim.camera.position.x, sim.camera.position.y, sim.camera.zoom.x],
		"check": fingerprint(sim),
		"game_setup": GameSetup.to_dict() if GameSetup.active else {},
	}


## A short "where are we" line for menus.
static func label_for(sim) -> String:
	var temple_name: String = str(sim.temple.get("name", "the mountain temple")) if not sim.temple.is_empty() else "the mountain temple"
	return "%s, Day %d, %s" % [temple_name, sim.day(), sim.fmt_time(sim.minute_of_day())]


## What a replay must reproduce: the clock, the random stream, the feed count and everyone's state.
static func fingerprint(sim) -> String:
	var h: Array = [sim.steps, str(sim.rng.state), sim._feed_n]
	for d in sim.cast:
		h.append([d.id, d.tile.x, d.tile.y, d.coins, int(d.mood * 1000.0), int(d.health() * 1000.0)])
	if sim.temple_resilience_enabled:
		h.append(sim.cast.map(func(d): return [d.id, int(d.hunger * 1000.0), int(d.energy * 1000.0), d.clothing]))
		h.append([sim.kitchen.deputies, sim.kitchen.served])
	if sim.escort_meetings_enabled:
		var escorts = sim.elders.escorts
		h.append([str(escorts.rng.state), escorts.request, escorts.journey, escorts.report, escorts.recommended, escorts.client_trust])
		if sim.escort_encounters_enabled:
			h.append([escorts.route_knowledge, escorts.settlements, escorts.beast_pursuits])
		if sim.player_escorts_enabled:
			h.append([sim.mode.player.id, sim.mode.watch, sim.mode.escort_route,
				sim.mode.escort_was_watching, sim.mode.escort_needs_replacement])
	if sim.conversations_enabled:
		h.append([sim.conversations.active, sim.conversations.cooldowns, sim.conversations.next_invitation_at])
	if sim.interest_conversations_enabled:
		h.append(sim.cast.map(func(d): return [d.id, d.mind.learned_interests]))
	if sim.social_threads_enabled:
		var threads = sim.conversations.threads
		h.append([threads.recall, threads.returns, threads.plans, threads.accounts, threads.serial])
	return "%d:%d:%x" % [sim.steps, sim._feed_n, hash(str(h))]


## Writes atomically (temp file, then rename), keeping the previous save as *.prev.
static func write(sim, path: String = PATH) -> Error:
	return write_dict(snapshot(sim), path)


static func write_dict(data: Dictionary, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data))
	f.close()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return ERR_CANT_OPEN
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".prev"):
			dir.remove((path + ".prev").get_file())
		dir.rename(path.get_file(), (path + ".prev").get_file())
	return dir.rename(tmp.get_file(), path.get_file())


## Returns the save, {} if there is none, or {"error": text} if it was unreadable
## (the file is then renamed to .bad, never deleted).
static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = parse(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or not data.has("season_seed") or not data.has("inputs"):
		var bad := quarantine(path)
		return {"error": "The saved Season could not be read. It was kept as %s." % bad.get_file()}
	if int(data.get("version", 0)) > VERSION:
		return {"error": "That save comes from a newer version of the game."}
	return data


static func exists(path: String = PATH) -> bool:
	return FileAccess.file_exists(path)


## Just the label, for menus. "" when there is no readable save.
static func peek_label(path: String = PATH) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var data = parse(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return "(unreadable)"
	return str(data.get("label", "a saved Season"))


## JSON text -> value, or null. Quiet: JSON.parse_string prints an engine error on bad input.
static func parse(text: String):
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


## The Season is over: its save has nothing left to continue.
static func clear(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Renames an unreadable file to <name>.bad (or <name>.<time>.bad if that is taken) and returns
## the new path. Shared with world_memory.gd: nothing unreadable is ever overwritten.
static func quarantine(path: String) -> String:
	var bad := path + ".bad"
	if FileAccess.file_exists(bad):
		bad = "%s.%s.bad" % [path, Time.get_datetime_string_from_system(false, false).replace(":", "-")]
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bad))
	push_warning("Unreadable save %s kept as %s" % [path, bad])
	return bad
