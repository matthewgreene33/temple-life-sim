extends "res://tests/lib/test_case.gd"
## The F2 bug report / note window (scripts/ui/bug_note.gd).

const H := preload("res://tests/lib/sim_harness.gd")


func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func test_f2_opens_pauses_and_closes() -> void:
	var sim = H.start(tree, 611)
	var bn = sim.bug_note
	assert_not_null(bn, "the Season has a bug note window")
	sim.set_speed(2)
	assert_false(bn.is_open(), "closed at the start")
	bn._input(_key(KEY_F2))
	assert_true(bn.is_open(), "F2 opens it")
	assert_eq(sim.speed_index, 0, "the Season pauses while you write")
	bn._input(_key(KEY_ESCAPE))
	assert_false(bn.is_open(), "Esc closes it")
	assert_eq(sim.speed_index, 2, "and the Season resumes at its speed")
	H.stop(sim)


func test_saves_a_report_folder_with_context() -> void:
	var sim = H.start(tree, 612)
	H.advance(sim, 600)
	sim.selected = sim.cast[0]
	var bn = sim.bug_note
	var folder: String = bn.save_report("Brother walked through the wall!", "Bug")
	assert_ne(folder, "", "a folder was made")
	assert_true(folder.begins_with("user://bug_reports/"), folder)
	assert_true(folder.contains("brother-walked-through-the-wall"), "named after the note: " + folder)
	for f in ["report.md", "recent_events.txt", "recent_inputs.txt", "people.txt", "selected.txt", "season.json", "simulation_state.json"]:
		assert_true(FileAccess.file_exists(folder.path_join(f)), f + " written")
	var report := FileAccess.get_file_as_string(folder.path_join("report.md"))
	assert_true(report.contains("Brother walked through the wall!"), "the note is in the report")
	assert_true(report.contains("Season seed"), "with the seed")
	assert_true(report.contains("Day "), "and the day")
	var events := FileAccess.get_file_as_string(folder.path_join("recent_events.txt"))
	assert_false(events.contains("[color"), "events are plain text")
	assert_true(events.split("\n").size() > 3, "some events were recorded")
	var people := FileAccess.get_file_as_string(folder.path_join("people.txt"))
	assert_true(people.contains(sim.cast[0].short_name()), "everyone is listed")
	var save = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("season.json")))
	assert_true(save is Dictionary and int(save["season_seed"]) == sim.season_seed, "the save is loadable JSON for this Season")
	var again: String = bn.save_report("Brother walked through the wall!", "Bug")
	assert_ne(again, folder, "a second report in the same second gets its own folder")
	_rm(folder)
	_rm(again)
	H.stop(sim)


func _rm(folder: String) -> void:
	var abs := ProjectSettings.globalize_path(folder)
	for f in DirAccess.get_files_at(abs):
		DirAccess.remove_absolute(abs.path_join(f))
	DirAccess.remove_absolute(abs)


func test_report_freezes_foreground_battle_and_records_actual_state() -> void:
	var sim = H.start(tree,613)
	var bs = sim.battle_sim
	bs.open()
	bs._preset("duel")
	bs.start_fight()
	var bn = sim.bug_note
	var tick: int = bs.battle.tick
	bn.open()
	for i in 4:
		bs._process(0.5)
	assert_eq(bs.battle.tick,tick,"ATB cannot advance behind F2")
	var report: Dictionary = bn.simulation_state()
	assert_true(report.has("gear"))
	assert_true(report.has("keepsakes"))
	assert_eq(report.battle.tick,tick)
	assert_eq(report.battle.fighters.size(),bs.battle.fighters.size())
	assert_eq(report.battle.fighters[0].parts.size(),bs.battle.fighters[0].parts.size())
	assert_eq(bn._plain("[LIE] [b]Claim permission[/b]"),"[LIE] Claim permission")
	bn.close()
	bs._process(0.5)
	assert_true(bs.battle.tick>tick,"the battle resumes after closing the report")
	bs.close()
	H.stop(sim)
