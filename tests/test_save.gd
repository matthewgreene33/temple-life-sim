## Saving and loading a Season: a replayed save must come back exactly as it was left,
## and an unreadable file must be kept (renamed .bad), never overwritten.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const MainScript := preload("res://scripts/main.gd")
const SeasonSave := preload("res://scripts/save/season_save.gd")
const WorldMemory := preload("res://scripts/items/world_memory.gd")
const SEED := 2024
const DIR := "user://test_saves"


## Plays like a person would: real frames of uneven length, walking by right-click orders,
## talking, a broom from the shed, a letter from home nudged in, switching to watch mode and back.
func _play(sim, rng: RandomNumberGenerator, frames: int) -> void:
	var m = sim.mode
	for f in frames:
		if f % 90 == 0:
			var p = m.player
			var choice := rng.randi_range(0, 5)
			if not sim.conversations.active.is_empty():
				# Answer what was said, or leave.
				var answers: Array = sim.conversations.quick_replies()
				if answers.is_empty() or choice == 0:
					m.act("conversation_leave")
				else:
					var a: Dictionary = answers[rng.randi_range(0, answers.size() - 1)]
					m.say_line({"ideas": [a.idea], "tone": a.tone, "volume": 1, "all": false})
			elif choice == 0:
				var t := Vector2i(p.tile.x + rng.randi_range(-6, 6), p.tile.y + rng.randi_range(-6, 6))
				if sim.map.walkable(t):
					m._order({"kind": "walk", "tile": t})
			elif choice == 1:
				var who = sim.cast[rng.randi_range(0, sim.cast.size() - 2)]
				if who != p:
					m._order({"kind": "talk", "who": who})
			elif choice == 2:
				m.act("broom", [rng.randf() < 0.5])
			elif choice == 3:
				m._order({"kind": "walk", "tile": sim.map.BOARD_FRONT})
			elif choice == 4:
				var mark = sim.cast[rng.randi_range(0, sim.cast.size() - 2)]
				if mark != p:
					m._order({"kind": "call", "who": mark, "cmd": ["pickpocket", mark.id]})
			else:
				var owner = sim.cast[rng.randi_range(0, sim.cast.size() - 2)]
				if owner != p:
					m._order({"kind": "call", "tile": owner.bed_tile, "cmd": ["search_chest", owner.id]})
		if f == 700:
			m.act("nudge", ["kin:letter"])
		if f == 1500:
			m.set_watch(true)
		if f == 2300:
			m.set_watch(false)
		var dt := rng.randf_range(0.008, 0.05)
		sim._process(dt)
		m._process(dt)


func test_saved_season_replays_exactly() -> void:
	var a := H.start(tree, SEED)
	assert_not_null(a, "main scene loads")
	if a == null:
		return
	a.set_speed(4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_play(a, rng, 4000)
	H.advance(a, 900)   # and a stretch with nobody touching anything
	assert_false(a.season.ended, "the Season is still running (a replay stops where a Season ends)")
	var data: Dictionary = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(a)))   # through JSON, as on disk
	var feed_a := H.plain_feed(a)
	assert_true(a.mode.inputs.size() > 20, "the journal recorded the player's choices (%d)" % a.mode.inputs.size())
	print("    %d minutes, %d journal entries, %d bytes" % [a.steps, a.mode.inputs.size(), JSON.stringify(data).length()])
	H.stop(a)

	MainScript._pending_load = data
	var b := H.start(tree, 1)   # the seed is taken from the save
	var guard := 0
	while b.replaying and guard < 100000:
		b._replay_chunk()
		guard += 1
	assert_false(b.replaying, "the replay finished")
	if b.season.ended:
		print("    replay: season ended early: ", b.season.ending)
	assert_eq(b.steps, int(data["steps"]), "replayed to the same minute")
	assert_eq(SeasonSave.fingerprint(b), str(data["check"]), "fingerprint matches the save")
	var feed_b := H.plain_feed(b)
	var first_diff := -1
	for i in mini(feed_a.size(), feed_b.size()):
		if feed_a[i] != feed_b[i]:
			first_diff = i
			break
	if first_diff >= 0:
		fail("feeds diverge at line %d:\n          saved:    %s\n          replayed: %s" % [first_diff, feed_a[first_diff], feed_b[first_diff]])
	assert_eq(feed_b.size(), feed_a.size(), "same feed length")
	# And the restored Season carries on recording.
	if b.conversations.is_discipline():
		var replies: Array = b.conversations.quick_replies()
		if replies.is_empty():
			b.mode.act("conversation_leave")
		else:
			b.mode.act("talk_say", [{"ideas": [replies.front().idea], "tone": 0, "volume": 1, "all": false}])
	else:
		b.mode.act("broom", [true])
	assert_eq(b.mode.inputs.size(), int(data["inputs"].size()) + 1, "journal keeps growing after a load")
	H.stop(b)


func test_save_reopens_an_unfinished_conversation_with_its_transcript() -> void:
	var sim := H.start(tree, SEED)
	H.advance(sim, 160)
	if not sim.conversations.active.is_empty():
		sim.mode.act("conversation_leave")
	var p = sim.mode.player
	var neighbors: Array = sim.cast.filter(func(d): return sim.conversations.can_approach(p, d))
	assert_true(not neighbors.is_empty(), "another disciple is available to talk")
	if neighbors.is_empty():
		H.stop(sim)
		return
	var other_id := -1
	var end: Vector2i = p.NO_STEP
	var line := func(d: Dictionary) -> Dictionary: return {"ideas": [d], "tone": 1, "volume": 1, "all": false}
	for other in neighbors:      # some are called away after one question: talk to the next
		other_id = other.id
		sim.mode.act("mv", [other.tile.x, other.tile.y, 0, 1, end.x, end.y, true])
		sim.mode.act("talk_to", [other.id])
		for idea in [{"i": "ask", "topic": {"on": "person", "who": other.id, "ask": "likes"}},
				{"i": "ask", "topic": {"on": "person", "who": other.id, "ask": "health"}},
				{"i": "request", "act": {"a": "coin", "n": 1}, "reason": "hungry"}]:
			if not sim.conversations.active.is_empty():
				sim.mode.say_line(line.call(idea))
		if not sim.conversations.active.is_empty():
			break
	assert_false(sim.conversations.active.is_empty(), "somebody stayed to talk")
	if sim.conversations.active.is_empty():
		H.stop(sim)
		return
	assert_true(sim.conversations.active.log.size() >= 6, "they talked")
	var expected: Dictionary = sim.conversations.active.duplicate(true)
	var expected_interests: Array = p.mind.interests_known_about(other_id).duplicate()
	var expected_followups: Dictionary = sim.conversations.threads.recall.duplicate(true)
	assert_true(expected_followups.get(p.id, {}).get(other_id, {}).has("check_in"), "the conversation remembers a topic for later")
	var data: Dictionary = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(sim)))
	H.stop(sim)

	MainScript._pending_load = data
	var restored := H.start(tree, 1)
	while restored.replaying:
		restored._replay_chunk()
	assert_eq(SeasonSave.fingerprint(restored), str(data["check"]), "dialogue and simulation replay exactly")
	var text := func(s: Dictionary) -> Array: return s.log.map(func(r): return [int(r.speaker), r.text, r.get("marks", [])])
	assert_eq(text.call(restored.conversations.active), text.call(expected), "the same transcript is restored")
	assert_eq(JSON.stringify(restored.conversations.active.pending), JSON.stringify(expected.pending), "and what was left hanging")
	assert_eq(restored.mode.player.mind.interests_known_about(other_id), expected_interests, "learned interests survive reload")
	assert_eq(restored.conversations.threads.recall, expected_followups, "follow-up memories survive reload")
	assert_not_null(restored.mode._conversation_panel, "the conversation is visible after loading")
	H.stop(restored)


func test_unreadable_save_is_kept_as_bad() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for f in ["season.json", "season.json.bad", "world.json", "world.json.bad"]:
		if FileAccess.file_exists(DIR + "/" + f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))
	var path := DIR + "/season.json"
	var fa := FileAccess.open(path, FileAccess.WRITE)
	fa.store_string("{ this is not json")
	fa.close()
	var got := SeasonSave.read(path)
	assert_true(got.has("error"), "a corrupt save reports an error")
	assert_false(FileAccess.file_exists(path), "the corrupt file is moved aside")
	assert_true(FileAccess.file_exists(path + ".bad"), "... and kept as .bad")
	assert_eq(FileAccess.get_file_as_string(path + ".bad"), "{ this is not json", "with its contents untouched")

	var wpath := DIR + "/world.json"
	var fw := FileAccess.open(wpath, FileAccess.WRITE)
	fw.store_string("seasons: lots")
	fw.close()
	var mem = WorldMemory.load_from(wpath)
	assert_true(mem.recovered_from != "", "unreadable world memory is noticed")
	assert_true(FileAccess.file_exists(wpath + ".bad"), "unreadable world memory is kept as .bad")
	mem.seasons_played = 3
	assert_eq(mem.save_to(wpath), OK, "a fresh world saves")
	assert_eq(FileAccess.get_file_as_string(wpath + ".bad"), "seasons: lots", "saving did not touch the .bad file")
	assert_eq(WorldMemory.load_from(wpath).seasons_played, 3, "and the new world loads back")


func test_world_memory_carries_across_seasons() -> void:
	var sim := H.start(tree, SEED)
	if sim == null:
		return
	var path := DIR + "/carry.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# End this Season into a world file, then begin the next Season from it.
	var mem = WorldMemory.load_from(path)
	mem.end_season(sim.item_world, "Test Temple")
	assert_eq(mem.save_to(path), OK, "world memory saves")
	var again = WorldMemory.load_from(path)
	assert_eq(again.seasons_played, 1, "one Season remembered")
	assert_eq(again.season_names.size(), 1, "its name remembered")
	var r := RandomNumberGenerator.new()
	var start: Dictionary = again.begin_season(r, "Next")
	assert_eq(int(start["season"]), 2, "the next Season is Season 2")
	H.stop(sim)


func test_obligations_replay_reserved_coin() -> void:
	var sim := H.start(tree, SEED)
	H.advance(sim, 160)
	if not sim.conversations.active.is_empty():
		sim.mode.act("conversation_leave")
	var p = sim.mode.player
	var ask := {"i": "request", "act": {"a": "guard"}, "give": {"a": "coin", "n": 1}, "when": "90"}
	var near: Array = sim.cast.filter(func(d): return sim.conversations.can_approach(p,d) and d.health() > 0.5)
	near.sort_custom(func(a, b): return sim.conversations.answers.willing(a, p, ask.act, ask) > sim.conversations.answers.willing(b, p, ask.act, ask))
	var end: Vector2i = p.NO_STEP
	var before: int = p.coins
	for other in near.slice(0, 4):      # some answer with a question of their own: ask the next
		sim.mode.act("mv", [other.tile.x, other.tile.y, 0, 1, end.x, end.y, true])
		sim.mode.act("talk_to", [other.id])
		sim.mode.say_line({"ideas": [ask], "tone": 0, "volume": 1, "all": false})
		if p.coins < before:
			break
		sim.mode.act("conversation_leave")
	assert_eq(p.coins,before-1)
	var expected: Dictionary = sim.conversations.obligations.jobs.duplicate(true)
	assert_false(expected.is_empty())
	var data: Dictionary = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(sim)))
	H.stop(sim)
	MainScript._pending_load = data
	var restored := H.start(tree, 1)
	while restored.replaying:
		restored._replay_chunk()
	assert_eq(SeasonSave.fingerprint(restored), str(data["check"]))
	assert_eq(restored.mode.player.coins,before-1)
	assert_eq(restored.conversations.obligations.jobs,expected)
	H.stop(restored)


func test_physical_custody_and_animal_state_affect_save_check() -> void:
	var sim = H.start(tree,819)
	var d = sim.cast.filter(func(x):return x.role=="outer")[0]
	var f0 := SeasonSave.fingerprint(sim)
	var bucket: Dictionary = sim.gear.make("bucket")
	sim.gear.hands[d.id] = bucket
	assert_ne(SeasonSave.fingerprint(sim),f0,"carried gear affects replay integrity")
	var f1 := SeasonSave.fingerprint(sim)
	bucket["garden_water"] = 3
	assert_ne(SeasonSave.fingerprint(sim),f1,"the water in the bucket affects replay integrity")
	var f2 := SeasonSave.fingerprint(sim)
	var pet = sim.animals.adopt(d,"stray cat","Momo")
	assert_not_null(pet)
	assert_ne(SeasonSave.fingerprint(sim),f2,"the pet affects replay integrity")
	H.stop(sim)


func test_world_memory_nested_save_replaces_without_losing_history() -> void:
	var path := DIR + "/nested world/world_memory.json"
	var mem=WorldMemory.new()
	mem.seasons_played=1
	mem.season_names=["First"]
	assert_eq(mem.save_to(path),OK)
	assert_eq(WorldMemory.load_from(path).season_names,["First"])
	mem.seasons_played=2
	mem.season_names.append("Second")
	assert_eq(mem.save_to(path),OK)
	var loaded=WorldMemory.load_from(path)
	assert_eq(loaded.seasons_played,2)
	assert_eq(loaded.season_names,["First","Second"])
	assert_false(FileAccess.file_exists(path+".tmp"))


func test_outdoor_robe_excursion_replays_from_player_journal() -> void:
	var sim := H.start(tree, 4242)
	var p = sim.mode.player
	assert_eq(p.tile,p.bed_tile)
	sim.set_speed(4)
	sim.mode.act("wardrobe",["wear",-1])
	assert_false(sim.gear.robes.has(p.id))
	sim.mode._order({"kind":"walk","tile":sim.map.BOARD_FRONT})
	# Drive real player frames rather than assigning an outdoor tile.
	for i in 2000:
		sim._process(0.05)
		sim.mode._process(0.05)
		if sim.law.robe_excursions.has(p.id):
			break
	assert_false(sim.map.is_indoor_floor(p.tile),"player physically walked out of the dormitory")
	assert_true(sim.law.robe_excursions.has(p.id),"minute sampling records the outdoor excursion")
	var expected: Dictionary = sim.law.robe_excursions.duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(sim)))
	H.stop(sim)
	MainScript._pending_load = data
	var restored := H.start(tree, 1)
	while restored.replaying:
		restored._replay_chunk()
	assert_eq(restored.law.robe_excursions,expected)
	assert_eq(SeasonSave.fingerprint(restored),str(data.check),"active excursion replays exactly")
	assert_false(restored.gear.robes.has(restored.mode.player.id))
	H.stop(restored)


func test_your_own_technique_replays() -> void:
	const Learning := preload("res://scripts/kungfu/learning.gd")
	var sim := H.start(tree, SEED)
	H.advance(sim, 40)
	var p = sim.mode.player
	var have := Learning.mastered(sim, p)
	var pieces := {}
	for stance in have.stance:
		for strike in have.strike:
			var q := {"stance": stance, "step": have.step[0], "strike": strike, "qi": "none"}
			q.flaw = Learning.flaws_for(q)[0]
			if pieces.is_empty() and Learning.problem(sim, p, q) == "":
				pieces = q
	sim.mode.act("kungfu_make", [pieces, "The Cook Forgives Nobody"])
	H.advance(sim, 65)
	assert_eq(p.kungfu_learned.size(), 1)
	sim.mode.act("kungfu_carry", [[p.kungfu_learned[0].id]])
	var made: Dictionary = p.kungfu_learned[0].duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(sim)))
	H.stop(sim)
	MainScript._pending_load = data
	var restored := H.start(tree, 1)
	while restored.replaying:
		restored._replay_chunk()
	assert_eq(SeasonSave.fingerprint(restored), str(data["check"]))
	assert_eq(restored.mode.player.kungfu_learned, [made])
	assert_eq(restored.mode.player.kungfu_carry, [made.id])
	H.stop(restored)
