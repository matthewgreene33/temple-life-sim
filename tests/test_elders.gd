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
	screen.included = {}
	screen.play_as = -1
	screen._seed_edit.text = "33"
	screen._eld_fate.button_pressed = false
	screen._eld_slider.value = GameSetup.MAX_ELDERS
	screen._rebuild_chars()
	await tree.process_frame
	var row: HBoxContainer = screen._chars_box.get_child(0)
	var include: CheckBox = row.get_child(0)
	include.button_pressed = true
	assert_true("new Outer disciple" in screen._player_summary.text, "including an Elder in the cast does not choose them as your player")
	await tree.process_frame
	row = screen._chars_box.get_child(0)
	var choose_player: Button = row.get_child(2)
	choose_player.button_pressed = true
	assert_true("Ming · Elder" in screen._player_summary.text, "the starting role is visible before Begin the Season")
	screen.open_maker(-1, true)
	assert_eq(screen._maker.c["role"], "elder", "the Elder shortcut opens the editor with the role already set")
	screen._close_maker()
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


func _start_as_elder():
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.elders = 2
	var character := GameSetup.blank_character()
	character["role"] = "elder"
	GameSetup.characters = [character]
	GameSetup.play_as = 0
	return H.start(tree, 33)


func test_elder_rota_updates_duties_kitchen_and_board() -> void:
	var sim = _start_as_elder()
	var elder = sim.mode.player
	elder._abort()
	elder.tile = sim.map.BOARD_FRONT
	sim.total_minutes = 405.0
	sim.kitchen.step(1.0)
	var members: Array = sim.progression.rota_members()
	var wood = members.filter(func(d): return d.job == "wood").front()
	var replacement = members.filter(func(d): return d.job == "dust").front()
	var ids: Array = members.map(func(d): return d.id)
	var a: int = ids.find(wood.id)
	var b: int = ids.find(replacement.id)
	ids[a] = replacement.id
	ids[b] = wood.id
	sim.mode.act("post_rota", [ids])
	assert_eq(replacement.job, "wood", "the posted rota changes the worker's actual job")
	assert_eq(sim.kitchen.rota["wood"], replacement.id, "the kitchen uses the posted worker")
	assert_eq(wood.job, "dust", "the former wood carrier takes the swapped duty")
	assert_true(sim.notices.any(func(n): return n["title"] == "Duty rota" and n["by"] == elder.full_title()), "the board records who posted the rota")
	sim.total_minutes = 700.0
	assert_false(sim.progression.post_rota(elder, ids), "chores cannot be reassigned retroactively")
	H.stop(sim)


func test_elder_rota_editor_assigns_the_same_chore_to_multiple_disciples() -> void:
	var sim = _start_as_elder()
	var elder = sim.mode.player
	elder._abort()
	elder.tile = sim.map.BOARD_FRONT
	sim.total_minutes = 405.0
	sim.kitchen.step(1.0)
	var members: Array = sim.progression.rota_members()
	sim.mode._open_rota_editor()
	var dialog: AcceptDialog = sim.mode._elder_dialog
	assert_not_null(dialog, "the Elder can edit the rota at the board")
	if dialog == null:
		H.stop(sim)
		return
	var choices := dialog.find_children("*", "OptionButton", true, false)
	assert_eq(choices.size(), members.size(), "there is an assignment for every eligible disciple")
	if choices.size() != members.size():
		H.stop(sim)
		return
	var options: Array = sim.progression.rota_options().keys()
	var wood := options.find("wood")
	var sweep := options.find("sweep")
	for i in choices.size():
		var choice: OptionButton = choices[i]
		var choice_index := wood if i < 2 else sweep
		choice.select(choice_index)
		choice.item_selected.emit(choice_index)
	dialog.confirmed.emit()
	assert_eq(members[0].job, "wood", "the first disciple keeps wood duty")
	assert_eq(members[1].job, "wood", "the second disciple also gets wood duty")
	assert_true(sim.kitchen.rota["wood"] in [members[0].id, members[1].id], "one of the wood workers covers kitchen supplies")
	var text: String = sim.progression.rota_text()
	assert_true("Chopping firewood: %s, %s" % [members[0].short_name(), members[1].short_name()] in text,
		"both names appear on the same duty line")
	for i in range(2, members.size()):
		assert_eq(members[i].job, "sweep", "all remaining disciples have a valid duty too")

	var invalid: Array = members.map(func(d): return [d.id, "sweep"])
	invalid[-1][1] = "dust:no_such_room"
	assert_false(sim.progression.post_rota_assignments(elder, invalid), "missing rooms are rejected")
	assert_eq(members[0].job, "wood", "bad submissions leave all existing duties in place")
	H.stop(sim)


func test_stance_call_rewards_matching_uninterrupted_hold_once() -> void:
	var sim = H.start(tree, 33)
	var trainee = sim.mode.player
	var elder = sim.elders.elders[0]
	trainee._abort()
	elder._abort()
	trainee.tile = sim.map.training_spots[0]
	elder.tile = sim.map.training_spots[1]
	sim.total_minutes = 850.0
	assert_true(sim.elders.call_drill(elder, "bow"), "an Elder physically in the yard can call a drill")
	assert_true(sim.elders.candidates_for(trainee, 850.0, false).any(func(c): return c["key"] == "elders:join_drill"), "trainee AI can join")
	var before: float = trainee.merit
	sim.mode.act("stance", ["empty"])
	assert_eq(trainee.held_stance, "empty", "the renderer receives the chosen stance")
	trainee._do_activity(30.0)
	assert_eq(trainee.merit, before, "a different stance earns no drill credit")
	sim.mode.act("stance", ["bow"])
	trainee._do_activity(4.0)
	trainee._abort()
	assert_eq(trainee.merit, before, "an interrupted hold earns no drill credit")
	sim.mode.act("stance", ["bow"])
	trainee._do_activity(10.0)
	assert_eq(trainee.merit, before + 1.0, "a complete matching hold earns the drill reward")
	sim.mode.act("stance", ["bow"])
	trainee._do_activity(30.0)
	assert_eq(trainee.merit, before + 1.0, "the same call awards credit only once")
	H.stop(sim)


func test_morning_bell_passes_to_available_elder_and_rings_once() -> void:
	var sim = _start_as_elder()
	var primary = sim.mode.player
	var backup = sim.elders.elders[0]
	primary._abort()
	backup._abort()
	backup.tile = sim.rituals.DRUM_SPOT
	sim.total_minutes = sim.rituals.BELL_BACKUP_TIME
	sim.rituals.ringer = primary
	sim.rituals._cover_morning_bell()
	assert_eq(sim.rituals.ringer, backup, "a reachable NPC Elder takes over from an absent player Elder")
	sim.total_minutes = sim.rituals.BELL_TIME
	sim.rituals._drum_done(backup)
	var result: String = sim.rituals.drum_result
	assert_ne(result, "", "the backup can complete the rite")
	primary.tile = sim.rituals.DRUM_SPOT
	sim.mode.act("drum")
	assert_eq(sim.rituals.drum_result, result, "the same morning bell is only resolved once")
	assert_false(sim.rituals.drum_practice.has(primary.id), "the second Elder gets no credit for a duplicate ring")
	assert_eq(sim.season.state, "living", "the morning rite leaves the Season running")
	H.stop(sim)


func test_elder_meeting_and_lecture_composer_use_scheduled_events() -> void:
	var sim = _start_as_elder()
	var elder = sim.mode.player
	var ordinary = sim.cast.filter(func(d): return d.role == "outer").front()
	var meeting: Dictionary = sim.event_by_id("elder_meeting")
	assert_ne(meeting, {}, "the meeting is on the daily schedule")
	assert_eq(sim.elders.meeting_plan(ordinary), [], "ordinary disciples cannot attend")
	var meeting_steps: Array = sim.elders.meeting_plan(elder)
	elder._abort()
	elder.tile = meeting_steps[0]["walk"]
	sim.total_minutes = meeting["start"]
	sim.mode.act("elder_meeting")
	assert_eq(elder.activity, "elder_meeting", "the player Elder attends in person")
	sim.elders.step(1.0)
	assert_true(sim.elders.meeting_opened, "the timed meeting opens with an Elder present")
	elder._abort()
	elder.tile = sim.map.PRIOR_SPOT
	var start: float = sim.progression.LECTURE["start"]
	sim.total_minutes = start
	var lecture := {"id": "test_player_lecture", "kind": "lecture", "name": "Lecture",
		"start": start, "end": start + 50.0, "room": "buddha_hall", "teacher": sim.elders.elders[0].id,
		"topic": {"title": "Original title", "skill": "stance"}}
	sim.events_today.append(lecture)
	var progress = sim.progression
	var images: Array = progress.lecture_images()
	assert_eq(images.size(), 10, "a lecture offers ten opening images")
	sim.mode._open_lecture_composer(lecture)
	assert_true(sim.mode._elder_dialog != null, "the scheduled lecture opens the composer")
	var dialog: AcceptDialog = sim.mode._elder_dialog
	var form := dialog.get_children().filter(func(node): return node is VBoxContainer).front() as VBoxContainer
	var effect := form.get_children().filter(func(node): return node is OptionButton).front() as OptionButton
	var draft_form := form.get_children().filter(func(node): return node is VBoxContainer).front() as VBoxContainer
	assert_false(draft_form.visible, "only the listener effect is available at first")
	assert_true(dialog.get_ok_button().disabled, "the composer requires an effect and draft")
	var effects: Array = progress.lecture_effects(elder)
	effect.select(effects.find("morale"))
	effect.item_selected.emit(effect.selected)
	assert_true(draft_form.visible, "choosing a listener effect opens the speech options")
	var choices := draft_form.get_children().filter(func(node): return node is OptionButton)
	assert_eq(choices[1].get_item_text(0), "Name something that went well", "the words are drawn from the chosen effect")
	for choice in choices:
		choice.select(1)
		choice.item_selected.emit(1)
	assert_false(dialog.get_ok_button().disabled, "choosing all speech fragments enables delivery")
	var draft: Dictionary = progress.draft_lecture(elder, "morale", images[1], 1, 1)
	var preview := draft_form.get_child(draft_form.get_child_count() - 1) as Label
	assert_true(draft["lines"][2] in preview.text, "the preview shows the actual closing")
	effect.select(effects.find("calm"))
	effect.item_selected.emit(effect.selected)
	assert_true(dialog.get_ok_button().disabled, "changing the effect clears the dependent fragments")
	effect.select(effects.find("morale"))
	effect.item_selected.emit(effect.selected)
	for choice in choices:
		choice.select(1)
		choice.item_selected.emit(1)
	dialog.confirmed.emit()
	dialog.hide()
	assert_eq(lecture["topic"]["effect"], "morale", "the journaled effect controls the outcome")
	assert_eq(lecture["topic"]["title"], draft["topic"]["title"], "the event stores the generated title")
	assert_eq(lecture["teacher"], elder.id, "the player takes the floor")
	assert_eq(lecture["composed"]["lines"], draft["lines"], "the spoken lecture matches the preview")
	assert_eq(lecture["composed"]["said"], 1, "the player says the opening line")
	assert_eq(sim.mode.inputs.back()["a"], [lecture["id"], "morale", images[1], 1, 1], "the journal saves the effect and words separately")
	progress._lecture_speaks(lecture)
	assert_eq(lecture["composed"]["said"], 2, "later lecture ticks deliver the selected points")
	H.stop(sim)


func _lecture_for_test(sim, teacher) -> Dictionary:
	var start: float = sim.progression.LECTURE["start"]
	sim.total_minutes = start
	teacher._abort()
	teacher.tile = sim.map.PRIOR_SPOT
	var lecture := {"id": "test_effect_lecture", "kind": "lecture", "name": "Lecture",
		"start": start, "end": start + 50.0, "room": "buddha_hall", "teacher": teacher.id,
		"topic": {"title": "Original title", "skill": "stance"}}
	sim.events_today.append(lecture)
	return lecture


func test_lecture_morale_changes_attentive_listeners_without_granting_skill() -> void:
	var sim = _start_as_elder()
	var teacher = sim.mode.player
	var lecture := _lecture_for_test(sim, teacher)
	var progress = sim.progression
	var image: int = progress.lecture_images()[0]
	var audience: Array = sim.cast.filter(func(d): return d != teacher and d.role == "outer")
	var listener = audience[0]
	var sleeper = audience[1]
	for d in [listener, sleeper]:
		d._abort()
		d.tile = teacher.tile
		d.goal_key = "attend:" + lecture["id"]
		d.activity = "listen"
		d.traits["diligence"] = 1.0
		d.energy = 0.9
		d.mood = -0.30
	sleeper.asleep = true
	var skills: Dictionary = listener.skills.duplicate()
	assert_true(progress.compose_lecture_effect(teacher, lecture, "morale", image, 1, 1), "an Elder can compose for morale")
	progress._lecture_speaks(lecture)
	progress._lecture_speaks(lecture)
	progress._resolve_lecture(lecture)
	assert_true(listener.mood > -0.30, "the listener's mood improves")
	assert_eq(listener.skills, skills, "a morale lecture grants no skill")
	assert_eq(sleeper.mood, -0.30, "sleepers do not benefit")
	H.stop(sim)


func test_lecture_word_choices_keep_the_selected_skill_and_legacy_inputs_replay() -> void:
	var sim = _start_as_elder()
	var teacher = sim.mode.player
	var lecture := _lecture_for_test(sim, teacher)
	var progress = sim.progression
	var images: Array = progress.lecture_images()
	var first: Dictionary = progress.draft_lecture(teacher, "footwork", images[0], 0, 0)
	var second: Dictionary = progress.draft_lecture(teacher, "footwork", images[1], 1, 1)
	assert_eq(first["topic"]["skill"], second["topic"]["skill"], "word choices keep the selected skill")
	assert_ne(first["lines"], second["lines"], "word choices change the speech")
	assert_true(progress.draft_lecture(teacher, "technique:unknown", images[0], 0, 0).is_empty(), "unknown techniques cannot be taught")
	sim.mode.begin_replay([{"s": sim.steps, "c": "compose_lecture", "a": [lecture["id"], images[0], 2, 1]}])
	sim.mode.apply_inputs_through(sim.steps)
	assert_eq(lecture["topic"]["skill"], "scripture", "older journal input still uses its original point and skill")
	assert_eq(lecture["composed"]["lines"][1], progress.LECTURE_LESSONS[2][1], "older journal input plays its original words")
	sim.mode.end_replay()
	H.stop(sim)

func test_controlled_elder_can_follow_up_a_delivered_report() -> void:
	var sim = _start_as_elder()
	var elder = sim.mode.player
	var members: Array = sim.cast.filter(func(d): return d.role == "outer")
	var culprit = members[0]
	var witness = members[1]
	elder._abort()
	elder.tile = sim.map.BOARD_FRONT
	culprit.tile = elder.tile + Vector2i(1, 0)
	var incident: Dictionary = sim.word._incident(culprit, "property_damage", "damaged a wall", null, {})
	sim.word._open_case(incident, witness, elder)
	var reports: Array = sim.word.reported_cases(elder)
	assert_eq(reports.size(), 1, "the report reaches the player Elder's case list")
	if reports.is_empty():
		H.stop(sim)
		return
	sim.mode.act("report_confrontation", [reports[0]["id"]])
	assert_eq(elder.activity, "court", "the player uses the NPC confrontation action")
	# A charge is now spoken face to face; the accused answers within a few minutes.
	H.advance(sim, 6)
	assert_true(incident["judged"], "the existing ruling logic resolves the report")
	assert_true(sim.word.reported_cases(elder).is_empty(), "the resolved case leaves the list")
	H.stop(sim)


func test_player_inspection_round_runs_the_npc_plan() -> void:
	var sim = _start_as_elder()
	var elder = sim.mode.player
	sim.conversations.next_invitation_at = 1.0e9   # nobody stops the Elder for a chat on the way
	elder._abort()
	sim.total_minutes = float(sim.elders.round_state[elder.id]["start"]) + 1.0
	sim.mode.act("elder_inspect")
	assert_eq(elder.goal_key, "elders:round", "the player starts the existing inspection plan")
	H.advance(sim, 30)
	assert_gte(sim.elders.inspected_today, 1, "the controlled Elder physically reaches and checks a stop")
	sim.mode.act("stop_inspection")
	assert_true(elder.path.is_empty() and elder.plan.is_empty(), "the player can cancel the rest of the round")
	H.stop(sim)


func test_lecture_can_teach_a_known_technique_to_an_attentive_player() -> void:
	var sim = H.start(tree, 33)
	var teacher = sim.elders.elders[0]
	var lecture := _lecture_for_test(sim, teacher)
	var progress = sim.progression
	var cultivation = sim.cultivation
	var id: String = cultivation.by_id.keys()[0]
	if id not in teacher.techniques:
		teacher.techniques.append(id)
	var effect := "technique:" + id
	assert_true(effect in progress.lecture_effects(teacher), "a known technique is offered as an effect")
	var image: int = progress.lecture_images()[0]
	assert_true(progress.compose_lecture_effect(teacher, lecture, effect, image, 1, 0), "the Elder can explain the technique")
	assert_true(cultivation.by_id[id]["name"] in lecture["composed"]["lines"][1], "the chosen words name the technique")
	teacher.goal_key = "attend:" + lecture["id"]
	teacher.activity = "lecture"
	var player = sim.mode.player
	player._abort()
	player.tile = teacher.tile
	player.energy = 0.9
	player.traits["diligence"] = 1.0
	player.techniques.erase(id)
	player.tech_progress.erase(id)
	player.realm = cultivation.by_id[id]["realm"]
	for skill in cultivation.by_id[id]["need"]:
		player.skills[skill] = 1.0
	progress._lecture_speaks(lecture)
	progress._lecture_speaks(lecture)
	progress._resolve_lecture(lecture)
	assert_true(float(player.tech_progress.get(id, 0.0)) > 0.0 or id in player.techniques,
		"a player who meets the requirements makes progress toward the technique")
	H.stop(sim)
