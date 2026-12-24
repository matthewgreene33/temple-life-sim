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
		"training_stations_enabled": sim.training_stations_enabled,
		"temple_resilience_enabled": sim.temple_resilience_enabled,
		"fire_buckets_enabled": sim.fire_buckets_enabled,
		"calmer_season_enabled": sim.calmer_season_enabled,
		"player_needs_effects": sim.player_needs_effects,
		"live_confrontations": sim.live_confrontations,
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
		"season_beast_picks": sim.combat.encounter.season_picks.duplicate(true) if sim.combat != null and sim.combat.encounter != null else [],
	}


## A short "where are we" line for menus.
static func label_for(sim) -> String:
	var temple_name: String = str(sim.temple.get("name", "the mountain temple")) if not sim.temple.is_empty() else "the mountain temple"
	return "%s, Day %d, %s" % [temple_name, sim.day(), sim.fmt_time(sim.minute_of_day())]


# Gear checks retain only values, never a live node or object identity.
static func _gear_item(it) -> Array:
	if it==null:
		return []
	var pockets: Array = []
	for p in it.get("pockets",[]):
		pockets.append(_gear_item(p))
	return [it.uid,it.kind,it.name,it.get("garden_water",0),it.get("expires",0),it.get("dirty",false),pockets,_gear_item(it.get("sword"))]


static func _gear_custody(g) -> Array:
	var result := []
	for slots in [g.hands,g.offhands,g.robes]:
		var ids: Array = slots.keys()
		ids.sort()
		result.append(ids.map(func(id): return [id,_gear_item(slots[id])]))
	for id in g.scabbards:
		var sc = g.scabbards[id]
		result.append(["scabbard",id,_gear_item(sc.item),_gear_item(sc.sword)])
	for t in g.ground:
		result.append(["ground",t,g.ground[t].map(func(it):return _gear_item(it))])
	for t in g.containers:
		result.append(["container",t,g.containers[t].items.map(func(it):return _gear_item(it))])
	return result


## What a replay must reproduce: the clock, the random stream, the feed count and everyone's state.
static func fingerprint(sim) -> String:
	var h: Array = [sim.steps, str(sim.rng.state), sim._feed_n]
	for d in sim.cast:
		h.append([d.id, d.tile.x, d.tile.y, d.coins, int(d.mood * 1000.0), int(d.health() * 1000.0)])
	if sim.wardrobe != null:
		h.append([sim.gear.robes,sim.wardrobe.stored,sim.wardrobe.washed,sim.wardrobe.duty])
	if sim.gear != null:
		h.append(_gear_custody(sim.gear))
	if sim.animals != null:
		h.append([str(sim.animals.rng.state),sim.animals.all.map(func(a):
			return [a.kind,a.pet_name,a.owner_id,a.temple,a.tile,a.anchor,a.lessons,a.stay_until,a.leave_at,a.mourning_until,a.seeker,a.playmate_id,a.busy_until])])
	if sim.item_world != null:
		h.append(sim.item_world.to_dict())
	if sim.live_confrontations:
		h.append([sim.word.confrontations, sim.word.cases, sim.law.sentences, sim.law.cases, sim.crime.ground_returns])
	if not sim.law.robe_excursions.is_empty():
		h.append(["robe_excursions", sim.law.robe_excursions])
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
		var talk = sim.conversations
		h.append([talk.active, talk.talks, talk.cooldowns, talk.next_invitation_at, str(talk.rng.state)])
		h.append([talk.deeds.pledges, talk.deeds.bets, talk.ventures.list, talk.deeds.races, talk.deeds.limits])
		h.append([talk.errands.jobs, talk.errands.dinners, talk.hearing.sweet, talk.hearing.caught, talk.hearing.lies, talk.hearing.small])
		h.append([talk.opinions.heard, talk.opinions.swayed, talk.opinions.spread, talk.opinions.jokes, talk.opinions.vows, talk.opinions.good_talks, talk.opinions.nicks, talk.news.events, talk.afterwards.urges])
	if sim.interest_conversations_enabled:
		h.append(sim.cast.map(func(d): return [d.id, d.mind.learned_interests]))
	if sim.social_threads_enabled:
		var threads = sim.conversations.threads
		h.append([threads.recall, threads.returns, threads.plans, threads.serial])
		if not threads.practice_pairs.is_empty():
			h.append(threads.practice_pairs)
		if not sim.conversations.history.entries.is_empty():
			h.append([sim.conversations.history.entries,sim.conversations.history.serial])
		if not sim.conversations.restitution.cases.is_empty():
			h.append(sim.conversations.restitution.cases)
		var meetings = sim.conversations.encounters
		if not meetings.pending.is_empty() or not meetings.settled.is_empty() or not meetings.inspections.is_empty():
			h.append([meetings.pending, meetings.settled, meetings.inspections])
		var intel = sim.conversations.information
		if not intel.agreements.is_empty() or not intel.accounts.is_empty():
			h.append([intel.agreements,intel.accounts,intel.attempts])
		var book = sim.conversations.obligations
		if not book.called_today.is_empty():
			h.append(book.called_today)
		if not book.jobs.is_empty() or not book.debts.is_empty():
			h.append([book.jobs, book.debts, book.serial])
	return "%d:%d:%x" % [sim.steps, sim._feed_n, hash(str(h))]


## Keep the previous valid save and a separate recovery copy made at dawn.
static func write(sim, path: String = PATH, dawn := false) -> Error:
	var data := snapshot(sim)
	var err := write_dict(data, path)
	if err == OK and dawn:
		return _replace_file(JSON.stringify(data), path + ".dawn")
	return err


static func write_dict(data: Dictionary, path: String) -> Error:
	var previous := _inspect(path)
	if not previous.is_empty():
		if previous.get("incompatible", false):
			return ERR_FILE_UNRECOGNIZED
		if previous.has("error"):
			if quarantine(path) == path:
				return ERR_CANT_CREATE
		else:
			var backup := _replace_file(FileAccess.get_file_as_string(path), path + ".prev")
			if backup != OK:
				return backup
	var err := _replace_file(JSON.stringify(data), path)
	if err == OK and FileAccess.file_exists(path + ".ended"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".ended"))
	return err


static func _replace_file(text: String, path: String) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var err := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if err != OK:
		return err
	var tmp := absolute + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	err = f.get_error()
	f.close()
	if err != OK:
		return err
	return DirAccess.rename_absolute(tmp, absolute)


## Continue may recover a missing or unreadable primary save. An explicitly selected
## backup uses read_exact() so the selected file never silently changes.
static func read(path: String = PATH) -> Dictionary:
	var data := read_exact(path)
	if not data.is_empty() and (not data.has("error") or data.get("incompatible", false)):
		return data
	var backup := _recovery_path(path)
	if backup == "":
		return data
	var restored := _inspect(backup)
	restored["recovered_from"] = "the dawn backup" if backup.ends_with(".dawn") else "the previous save"
	return restored


static func read_exact(path: String) -> Dictionary:
	var data := _inspect(path)
	if data.has("error") and not data.get("incompatible", false):
		var bad := quarantine(path)
		if bad != path:
			return {"error": "The saved Season could not be read. It was kept as %s." % bad.get_file()}
	return data


static func exists(path: String = PATH) -> bool:
	return FileAccess.file_exists(path) or _recovery_path(path) != ""


static func peek_label(path: String = PATH) -> String:
	var data := _inspect(path)
	if data.is_empty() or (data.has("error") and not data.get("incompatible", false)):
		var backup := _recovery_path(path)
		if backup != "":
			return str(_inspect(backup).get("label", "a saved Season")) + " (backup)"
	if data.has("error"):
		return "(unreadable or incompatible)"
	return "" if data.is_empty() else str(data.get("label", "a saved Season"))


static func _recovery_path(path: String) -> String:
	if FileAccess.file_exists(path + ".ended"):
		return ""
	var best := ""
	var newest := ""
	for suffix in [".prev", ".dawn"]:
		var candidate: String = path + suffix
		var data := _inspect(candidate)
		if data.is_empty() or data.has("error"):
			continue
		var stamp := str(data.get("saved_at", ""))
		if best == "" or stamp > newest:
			best = candidate
			newest = stamp
	return best


static func _inspect(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value = parse(FileAccess.get_file_as_string(path))
	var error := {"error": "The saved Season could not be read."}
	if not (value is Dictionary):
		return error
	var version = value.get("version", 0)
	if not _integer(version) or version < 0:
		return error
	if version > VERSION:
		return {"error": "That save comes from a newer version of the game.", "incompatible": true}
	var steps = value.get("steps", 0)
	if not _integer(value.get("season_seed")) or not _integer(steps) or steps < 0 or not (value.get("inputs") is Array):
		return error
	var previous_step := 0
	for entry in value["inputs"]:
		if not (entry is Dictionary) or not _integer(entry.get("s")) or entry["s"] < previous_step or entry["s"] > steps:
			return error
		if not (entry.get("c") is String) or str(entry["c"]).is_empty() or not (entry.get("a") is Array):
			return error
		previous_step = int(entry["s"])
	for key in ["world_memory", "knowledge", "game_setup"]:
		if value.has(key) and not (value[key] is Dictionary):
			return error
	var knowledge: Dictionary = value.get("knowledge", {})
	if not (knowledge.get("people", {}) is Dictionary) or not (knowledge.get("visited", {}) is Dictionary):
		return error
	for person in knowledge.get("people", {}).values():
		if not (person is Dictionary):
			return error
	if not (value.get("camera", []) is Array):
		return error
	return value


static func _integer(value) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))


## JSON text -> value, or null. Quiet: JSON.parse_string prints an engine error on bad input.
static func parse(text: String):
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


## The Season is over: its save has nothing left to continue.
static func clear(path: String = PATH) -> void:
	if exists(path):
		# Keep backups selectable from the title screen without auto-continuing an ended Season.
		if _replace_file("Season ended", path + ".ended") != OK:
			return
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Renames an unreadable file to <name>.bad (or <name>.<time>.bad if that is taken) and returns
## the new path. Shared with world_memory.gd: nothing unreadable is ever overwritten.
static func quarantine(path: String) -> String:
	var bad := path + ".bad"
	var suffix := 1
	while FileAccess.file_exists(bad):
		bad = "%s.%d.bad" % [path, suffix]
		suffix += 1
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bad)) != OK:
		return path
	push_warning("Unreadable save %s kept as %s" % [path, bad])
	return bad
