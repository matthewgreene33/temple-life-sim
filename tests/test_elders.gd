# Elders: a variable number per temple, inspection rounds, summons and strictness-scaled discipline.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const NewGameScreen := preload("res://scripts/ui/title/new_game_screen.gd")


func test_new_game_player_elder_has_office_authority_and_quarters() -> void:
	GameSetup.reset()
	var character := GameSetup.blank_character()
	character["role"] = "elder"
	character["given_name"] = "Ming"
	character["sister"] = true
	var screen := NewGameScreen.new()
	tree.root.add_child(screen)
	screen.library = [character]
	screen._seed_edit.text = "33"
	screen._eld_fate.button_pressed = false
	screen._eld_slider.value = GameSetup.MAX_ELDERS
	screen._play_as(true, 0)
	screen._begin()
	screen.free()
	GameSetup.from_dict(GameSetup.to_dict())
	var sim = H.start(tree, 33)
	var player = sim.mode.player
	assert_eq(player.given_name, "Ming", "the chosen character starts the Season")
	assert_eq(player.role, "elder", "the player's Elder role survives spawning")
	assert_eq(player.rank_level, 3, "progression assigns Elder rank")
	assert_eq(player.honorific, "Elder", "the office supplies the Elder honorific")
	assert_true(player.sister, "the office preserves the chosen identity")
	assert_true(sim.elders.is_elder(player), "the player is registered with the Elders")
	assert_true(sim.word.is_authority(player), "witnesses can report to the player")
	assert_true(sim.elders.round_state.has(player.id), "the player is included in the inspection schedule")
	assert_eq(player.dorm, "elders_court", "the player sleeps in the Elders' Court")
	assert_true(sim.cast.all(func(d): return d == player or d.bed_tile != player.bed_tile), "the player has a private cell even at maximum Elder count")
	assert_eq(sim.elders.elders.size(), GameSetup.MAX_ELDERS + 1, "the four cells and the Prior's quarters are filled")
	H.stop(sim)


func test_older_elder_selection_preserves_original_save_replay() -> void:
	var character := GameSetup.blank_character()
	character["role"] = "elder"
	GameSetup.from_dict({"characters": [character], "play_as": 0})
	var sim = H.start(tree, 33)
	var player = sim.mode.player
	assert_eq(player.role, "outer", "a legacy Season replays its original player role")
	assert_eq(player.rank_level, 0, "a legacy Season replays its original rank")
	assert_true(not sim.elders.is_elder(player), "the original roster remains intact")
	H.stop(sim)


func test_elder_count_varies_and_is_shown() -> void:
	var counts := {}
	for seed in [11, 22, 33, 44, 55, 66, 77, 88]:
		var sim = H.start(tree, seed)
		var n: int = sim.elders.elders.size()
		counts[n] = true
		assert_between(float(n), 1.0, 4.0, "seed %d: 1 to 4 Elders" % seed)
		assert_eq(sim.cast.size(), 13, "seed %d: cast size unchanged" % seed)
		var inspectors := 0
		for e in sim.elders.elders:
			assert_eq(e.rank_level, 3, "Elders have Elder rank")
			assert_between(sim.elders.strictness(e), 0.0, 1.0, "strictness in range")
			if bool(sim.elders.info[e.id]["inspects"]):
				inspectors += 1
		assert_gte(inspectors, 1, "someone walks inspection rounds")
		assert_true("The Elders" in sim.elders.roster_text(), "temple overview lists them")
		H.stop(sim)
	assert_gte(counts.size(), 2, "the number of Elders differs between temples")


func test_skipped_chore_is_summoned_and_disciplined() -> void:
	var sim = H.start(tree, 33)
	var culprit = null
	for d in sim.cast:
		if d.role == "outer" and d.rank_level == 0 and d.job != "" and not sim.elders.is_elder(d) and d.get("controlled") != true:
			culprit = d
			break
	assert_true(culprit != null, "found someone with a chore")
	H.advance(sim, 1000 - int(sim.minute_of_day()))
	var text := "\n".join(PackedStringArray(H.plain_feed(sim)))
	# Whether a round happens on day 1 depends on the seed's Elders; allow a few days.
	var extra_days := 0
	while not ("inspection round" in text) and extra_days < 3:
		H.advance(sim, 1440)
		extra_days += 1
		text = "\n".join(PackedStringArray(H.plain_feed(sim)))
	assert_true("inspection round" in text, "an Elder walked a round")
	# Force a clear offence and run the judgement directly, for every strictness.
	var elder = sim.elders.elders[0]
	culprit.chores_done = false
	sim.elders.summons.erase(culprit.id)
	sim.elders._issue_summons(elder, culprit, "did not dust", 0)
	var c: Dictionary = sim.elders.summons[culprit.id]
	sim.elders._sentence(elder, culprit, c, true)
	assert_true(bool(c["judged"]), "case judged")
	assert_gte(int(sim.elders.records[culprit.id]["offences"]), 1, "offence recorded")
	assert_true("sentences" in "\n".join(PackedStringArray(H.plain_feed(sim))), "sentence reported in the feed")
	H.stop(sim)


func test_stricter_elders_punish_harder() -> void:
	var sim = H.start(tree, 33)
	var e = sim.elders.elders[0]
	var victim = null
	for d in sim.cast:
		if d.role == "outer" and not sim.elders.is_elder(d) and d.get("controlled") != true:
			victim = d
			break
	var results := []
	for s in [0.05, 0.95]:
		sim.elders.info[e.id]["strictness"] = s
		var before := 0.0
		for k in victim.wounds.keys():
			before += float(victim.wounds[k])
		victim.merit = 10.0
		sim.elders.summons.erase(victim.id)
		sim.elders.records.erase(victim.id)
		sim.elders._issue_summons(e, victim, "left firewood unchopped", 0)
		sim.elders._sentence(e, victim, sim.elders.summons[victim.id], false)
		results.append(10.0 - victim.merit)
	assert_true(results[1] > results[0], "a harsh Elder takes more merit than a lenient one")
	H.stop(sim)
